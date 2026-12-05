//// An idle app for pty_cleanup_check.py: a wake at 1 s and at 18 s, 200 wakes 5 ms apart from 19 s, a 60 s poll;
//// `q` quits.
//// `gleam run -m etui_wake_idle`, with `--target javascript` for Node.

@target(erlang)
import etui/app
@target(erlang)
import etui/backend
@target(erlang)
import etui/backend/erlang
@target(erlang)
import etui/buffer
@target(erlang)
import etui/geometry.{type Rect}
@target(erlang)
import etui/widgets/paragraph
@target(erlang)
import gleam/int

@target(erlang)
@external(erlang, "erlang", "self")
fn self() -> pid

@target(erlang)
@external(erlang, "erlang", "spawn")
fn spawn(f: fn() -> Nil) -> pid

@target(erlang)
@external(erlang, "timer", "sleep")
fn sleep(ms: Int) -> Nil

@target(erlang)
fn burst(parent: pid, left: Int) -> Nil {
  case left {
    0 -> Nil
    _ -> {
      erlang.wake(parent)
      sleep(5)
      burst(parent, left - 1)
    }
  }
}

@target(erlang)
pub fn main() {
  let parent = self()
  let _ =
    spawn(fn() {
      sleep(1000)
      erlang.wake(parent)
      sleep(17_000)
      erlang.wake(parent)
      sleep(1000)
      burst(parent, 200)
    })
  let _ =
    app.run_buffered(
      erlang.new(),
      0,
      fn(n: Int, screen: Rect) {
        buffer.buffer_new(screen)
        |> paragraph.render(
          screen,
          paragraph.paragraph_new("wakes: " <> int.to_string(n)),
        )
      },
      fn(event, n) {
        case event {
          backend.Tick -> n + 1
          backend.KeyPress("q") -> -1
          _ -> n
        }
      },
      fn(n) { n < 0 },
      fn(_) { 60_000 },
    )
  Nil
}

@target(javascript)
import etui/app
@target(javascript)
import etui/backend
@target(javascript)
import etui/backend/node
@target(javascript)
import etui/buffer
@target(javascript)
import etui/geometry.{type Rect}
@target(javascript)
import etui/widgets/paragraph
@target(javascript)
import gleam/int
@target(javascript)
import gleam/javascript/promise

@target(javascript)
@external(javascript, "./wake_idle_ffi.mjs", "after")
fn after(ms: Int, f: fn() -> Nil) -> Nil

@target(javascript)
@external(javascript, "./wake_idle_ffi.mjs", "burst")
fn burst(times: Int, ms: Int, f: fn() -> Nil) -> Nil

@target(javascript)
pub fn main() -> promise.Promise(Nil) {
  after(1000, node.wake)
  after(18_000, node.wake)
  after(19_000, fn() { burst(200, 5, node.wake) })
  use _ <- promise.map(
    app.run_buffered(
      node.new(),
      0,
      fn(n: Int, screen: Rect) {
        buffer.buffer_new(screen)
        |> paragraph.render(
          screen,
          paragraph.paragraph_new("wakes: " <> int.to_string(n)),
        )
      },
      fn(event, n) {
        case event {
          backend.Tick -> n + 1
          backend.KeyPress("q") -> -1
          _ -> n
        }
      },
      fn(n) { n < 0 },
      fn(_) { 60_000 },
    ),
  )
  Nil
}
