@target(javascript)
import etui/backend
@target(javascript)
import etui/backend/node
@target(javascript)
import gleam/javascript/promise
@target(javascript)
import gleeunit/should

@target(javascript)
@external(javascript, "./node_wake_test_ffi.mjs", "after")
fn after(ms: Int, f: fn() -> Nil) -> Nil

@target(javascript)
@external(javascript, "./node_wake_test_ffi.mjs", "nowMs")
fn now_ms() -> Int

// A wake sent before the poll starts still ends it at once.
@target(javascript)
pub fn a_wake_ends_the_next_poll_test() {
  node.wake()
  let start = now_ms()
  use polled <- promise.map(node.new().poll(node.blank_state(), 5000))
  let assert Ok(#(event, _)) = polled
  event |> should.equal(backend.Tick)
  { now_ms() - start < 1000 } |> should.equal(True)
}

// A wake that arrives while the poll is waiting ends it.
@target(javascript)
pub fn a_wake_ends_a_poll_in_progress_test() {
  after(50, node.wake)
  let start = now_ms()
  use polled <- promise.map(node.new().poll(node.blank_state(), 5000))
  let assert Ok(#(event, _)) = polled
  event |> should.equal(backend.Tick)
  { now_ms() - start < 1000 } |> should.equal(True)
}

// Wakes that pile up before a poll are one wake: the second poll waits.
@target(javascript)
pub fn wakes_before_a_poll_count_as_one_test() {
  node.wake()
  node.wake()
  let b = node.new()
  use first <- promise.await(b.poll(node.blank_state(), 5000))
  let assert Ok(#(_, state)) = first
  let start = now_ms()
  use _ <- promise.map(b.poll(state, 200))
  { now_ms() - start >= 150 } |> should.equal(True)
}

// A wake that ends a poll in progress is used up: the next poll waits.
@target(javascript)
pub fn a_wake_during_a_poll_ends_only_that_poll_test() {
  after(50, node.wake)
  let b = node.new()
  use first <- promise.await(b.poll(node.blank_state(), 5000))
  let assert Ok(#(_, state)) = first
  let start = now_ms()
  use _ <- promise.map(b.poll(state, 200))
  { now_ms() - start >= 150 } |> should.equal(True)
}

// A poll that does not wait leaves a wake for the next poll that does.
@target(javascript)
pub fn a_poll_that_does_not_wait_keeps_the_wake_test() {
  node.wake()
  let b = node.new()
  use first <- promise.await(b.poll(node.blank_state(), 0))
  let assert Ok(#(event, state)) = first
  event |> should.equal(backend.Tick)
  let start = now_ms()
  use _ <- promise.map(b.poll(state, 5000))
  { now_ms() - start < 1000 } |> should.equal(True)
}

@target(javascript)
@external(javascript, "./node_wake_test_ffi.mjs", "resize")
fn resize(cols: Int, rows: Int) -> Nil

// A wake does not hide a resize, and the resize does not eat the wake: the
// resize comes first, the next poll ends at once.
@target(javascript)
pub fn a_wake_and_a_resize_are_both_delivered_test() {
  resize(100, 40)
  node.wake()
  let b = node.new()
  use first <- promise.await(b.poll(node.blank_state(), 5000))
  let assert Ok(#(event, state)) = first
  event |> should.equal(backend.Resize(100, 40))
  let start = now_ms()
  use second <- promise.map(b.poll(state, 5000))
  let assert Ok(#(event, _)) = second
  event |> should.equal(backend.Tick)
  { now_ms() - start < 1000 } |> should.equal(True)
}
