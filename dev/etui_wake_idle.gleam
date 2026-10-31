//// An idle app for pty_cleanup_check.py: one wake, then a 60 s poll.

import etui/app
import etui/backend
import etui/backend/erlang
import etui/buffer
import etui/geometry.{type Rect}
import etui/widgets/paragraph
import gleam/int

@external(erlang, "erlang", "self")
fn self() -> pid

@external(erlang, "erlang", "spawn")
fn spawn(f: fn() -> Nil) -> pid

@external(erlang, "timer", "sleep")
fn sleep(ms: Int) -> Nil

pub fn main() {
  let parent = self()
  let _ = spawn(fn() {
    sleep(1000)
    erlang.wake(parent)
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
          _ -> n
        }
      },
      fn(_) { False },
      fn(_) { 60_000 },
    )
  Nil
}
