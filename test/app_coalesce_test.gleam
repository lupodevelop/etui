//// The app loops apply every event that is already waiting before they draw.
//// A scripted backend hands out events, a `Gap` stands for "nothing waiting
//// right now". Once the script runs out the backend reports, once, how many
//// frames it was asked to write, and then has nothing more to say.

import etui/app
import etui/backend.{type InputEvent, KeyPress}
import etui/buffer
import etui/geometry
import etui/widgets/paragraph
import gleam/int
import gleam/list
import gleam/string
import gleeunit/should

@target(javascript)
import gleam/javascript/promise

type Step {
  Ready(InputEvent)
  Gap
  Report
}

type Script {
  Script(writes: Int, steps: List(Step))
}

fn script(steps: List(Step)) -> Script {
  Script(writes: 0, steps: list.append(steps, [Report]))
}

fn write(s: Script, _ops) -> Result(Script, backend.Error) {
  Ok(Script(..s, writes: s.writes + 1))
}

fn next(
  s: Script,
  _timeout: Int,
) -> Result(#(InputEvent, Script), backend.Error) {
  case s.steps {
    [Ready(event), ..rest] -> Ok(#(event, Script(..s, steps: rest)))
    [Gap, ..rest] -> Ok(#(backend.Tick, Script(..s, steps: rest)))
    [Report, ..rest] ->
      Ok(#(
        KeyPress("writes " <> int.to_string(s.writes)),
        Script(..s, steps: rest),
      ))
    [] -> Ok(#(backend.Tick, s))
  }
}

fn size(s: Script) {
  Ok(#(backend.TerminalSize(width: 20, height: 2), s))
}

// The model is the keys seen so far, newest first.
fn on_key(event: InputEvent, keys: List(String)) -> List(String) {
  case event {
    KeyPress(key) -> [key, ..keys]
    _ -> keys
  }
}

fn done(keys: List(String)) -> Bool {
  case keys {
    [key, ..] -> key == "q" || string.starts_with(key, "writes ")
    [] -> False
  }
}

fn view(keys: List(String)) -> String {
  keys |> list.reverse |> string.join("")
}

fn view_buffer(keys: List(String), screen: geometry.Rect) -> buffer.Buffer {
  buffer.buffer_new(screen)
  |> paragraph.render(screen, paragraph.paragraph_new(view(keys)))
}

fn keys(result: app.AppResult(List(String))) -> List(String) {
  let assert app.Success(keys) = result
  list.reverse(keys)
}

const burst = [
  Ready(KeyPress("a")),
  Ready(KeyPress("b")),
  Ready(KeyPress("c")),
  Gap,
  Ready(KeyPress("d")),
]

const quit_mid_burst = [
  Ready(KeyPress("a")),
  Ready(KeyPress("q")),
  Ready(KeyPress("b")),
]

@target(erlang)
fn fake(steps: List(Step)) -> backend.Backend(Script) {
  backend.Backend(
    init: fn() { Ok(script(steps)) },
    render: write,
    poll: next,
    next_size: size,
    cleanup: fn(_) { Nil },
  )
}

// One write before the burst, one after a, b and c. The Gap ends the batch,
// so the final report arrives during the batch that starts with d.
@target(erlang)
pub fn run_draws_once_per_burst_test() {
  app.run(
    fake(burst),
    [],
    fn(k) { [backend.Write(view(k))] },
    on_key,
    done,
    fn(_) { 16 },
  )
  |> keys
  |> should.equal(["a", "b", "c", "d", "writes 2"])
}

// The opening write, the first frame, and one frame after a, b and c.
@target(erlang)
pub fn run_buffered_draws_once_per_burst_test() {
  app.run_buffered(fake(burst), [], view_buffer, on_key, done, fn(_) { 16 })
  |> keys
  |> should.equal(["a", "b", "c", "d", "writes 3"])
}

@target(erlang)
pub fn events_after_quit_are_left_alone_test() {
  app.run(
    fake(quit_mid_burst),
    [],
    fn(k) { [backend.Write(view(k))] },
    on_key,
    done,
    fn(_) { 16 },
  )
  |> keys
  |> should.equal(["a", "q"])
}

@target(javascript)
fn fake(steps: List(Step)) -> backend.AsyncBackend(Script) {
  backend.AsyncBackend(
    init: fn() { Ok(script(steps)) },
    render: write,
    poll: fn(s, timeout) { promise.resolve(next(s, timeout)) },
    next_size: size,
    cleanup: fn(_) { Nil },
  )
}

@target(javascript)
pub fn run_draws_once_per_burst_test() {
  use result <- promise.map(
    app.run(
      fake(burst),
      [],
      fn(k) { [backend.Write(view(k))] },
      on_key,
      done,
      fn(_) { 16 },
    ),
  )
  keys(result) |> should.equal(["a", "b", "c", "d", "writes 2"])
}

@target(javascript)
pub fn run_buffered_draws_once_per_burst_test() {
  use result <- promise.map(
    app.run_buffered(fake(burst), [], view_buffer, on_key, done, fn(_) { 16 }),
  )
  keys(result) |> should.equal(["a", "b", "c", "d", "writes 3"])
}

@target(javascript)
pub fn events_after_quit_are_left_alone_test() {
  use result <- promise.map(
    app.run(
      fake(quit_mid_burst),
      [],
      fn(k) { [backend.Write(view(k))] },
      on_key,
      done,
      fn(_) { 16 },
    ),
  )
  keys(result) |> should.equal(["a", "q"])
}
