@target(erlang)
import etui/app
@target(erlang)
import etui/backend
@target(erlang)
import etui/backend/erlang
@target(erlang)
import gleeunit/should

@target(erlang)
type Reply {
  Eof
  Failed
}

@target(erlang)
@external(erlang, "etui_fake_console", "with_replies")
fn with_replies(replies: List(Reply), action: fn() -> a) -> a

@target(erlang)
@external(erlang, "etui_fake_console", "with_replies")
fn with_replies_bits(replies: List(BitArray), action: fn() -> a) -> a

@target(erlang)
fn poll_once() {
  erlang.new().poll(erlang.blank_state(), 1000)
}

@target(erlang)
pub fn end_of_input_ends_the_backend_test() {
  with_replies([Eof], poll_once)
  |> should.equal(Error(backend.IOError("terminal input is closed")))
}

@target(erlang)
pub fn a_failed_read_ends_the_backend_test() {
  with_replies([Failed], poll_once)
  |> should.equal(Error(backend.IOError("terminal input is closed")))
}

@target(erlang)
@external(erlang, "erlang", "monotonic_time")
fn monotonic_ms(unit: Unit) -> Int

@target(erlang)
type Unit {
  Millisecond
}

// A lone Escape is a key press after the backend's own short deadline, even
// when the app asks to wait a minute.
@target(erlang)
pub fn a_lone_escape_resolves_without_waiting_the_app_timeout_test() {
  let #(event, elapsed) =
    with_replies_bits([<<27>>], fn() {
      let b = erlang.new()
      let assert Ok(#(first, s1)) = b.poll(erlang.blank_state(), 60_000)
      first |> should.equal(backend.Tick)
      let start = monotonic_ms(Millisecond)
      let assert Ok(#(second, _)) = b.poll(s1, 60_000)
      #(second, monotonic_ms(Millisecond) - start)
    })
  event |> should.equal(backend.KeyPress("esc"))
  { elapsed < 1000 } |> should.equal(True)
}

// A zero-wait poll must keep the first half of a split sequence.
@target(erlang)
pub fn a_zero_wait_poll_keeps_half_a_sequence_test() {
  with_replies_bits([<<27>>], fn() {
    let b = erlang.new()
    let assert Ok(#(_, s1)) = b.poll(erlang.blank_state(), 1000)
    let assert Ok(#(second, _)) = b.poll(s1, 0)
    second |> should.equal(backend.Tick)
  })
}

// A wake sent before the poll starts still ends it at once.
@target(erlang)
pub fn a_wake_ends_the_next_poll_test() {
  let #(event, elapsed) =
    with_replies_bits([], fn() {
      erlang.waker()()
      let start = monotonic_ms(Millisecond)
      let assert Ok(#(event, _)) = erlang.new().poll(erlang.blank_state(), 5000)
      #(event, monotonic_ms(Millisecond) - start)
    })
  event |> should.equal(backend.Tick)
  { elapsed < 1000 } |> should.equal(True)
}

@target(erlang)
@external(erlang, "etui_fake_console", "wake_later")
fn wake_later(wake: fn() -> Nil, ms: Int) -> Nil

// A wake that arrives while the poll is waiting ends it.
@target(erlang)
pub fn a_wake_ends_a_poll_in_progress_test() {
  let #(event, elapsed) =
    with_replies_bits([], fn() {
      wake_later(erlang.waker(), 50)
      let start = monotonic_ms(Millisecond)
      let assert Ok(#(event, _)) = erlang.new().poll(erlang.blank_state(), 5000)
      #(event, monotonic_ms(Millisecond) - start)
    })
  event |> should.equal(backend.Tick)
  { elapsed < 1000 } |> should.equal(True)
}

// Wakes that pile up before a poll are one wake, not one per poll: the
// second poll has to wait out its timeout.
@target(erlang)
pub fn wakes_before_a_poll_count_as_one_test() {
  let elapsed =
    with_replies_bits([], fn() {
      let b = erlang.new()
      let wake = erlang.waker()
      wake()
      wake()
      let assert Ok(#(_, s1)) = b.poll(erlang.blank_state(), 5000)
      let start = monotonic_ms(Millisecond)
      let assert Ok(#(_, _)) = b.poll(s1, 200)
      monotonic_ms(Millisecond) - start
    })
  { elapsed >= 150 } |> should.equal(True)
}

// The real loop over the real poll: an idle app, a 5 s poll, and a helper
// process that wakes it three times. Each wake must run on_event. Init, render
// and cleanup are stubbed so the test does not touch the terminal it runs in.
@target(erlang)
pub fn app_run_reacts_to_wakes_while_idle_test() {
  let #(result, elapsed) =
    with_replies_bits([], fn() {
      wake_later(erlang.waker(), 50)
      wake_later(erlang.waker(), 150)
      wake_later(erlang.waker(), 250)
      let start = monotonic_ms(Millisecond)
      let result =
        app.run(
          backend.Backend(
            ..erlang.new(),
            init: fn() { Ok(erlang.blank_state()) },
            render: fn(state, _ops) { Ok(state) },
            cleanup: fn(_) { Nil },
          ),
          0,
          fn(_) { [] },
          fn(event, ticks) {
            case event {
              backend.Tick -> ticks + 1
              _ -> ticks
            }
          },
          fn(ticks) { ticks >= 3 },
          fn(_) { 5000 },
        )
      #(result, monotonic_ms(Millisecond) - start)
    })
  result |> should.equal(app.Success(3))
  { elapsed < 2000 } |> should.equal(True)
}

@target(erlang)
@external(erlang, "etui_fake_console", "with_size")
fn with_size(cols: Int, rows: Int, action: fn() -> a) -> a

// A wake does not hide a resize that happened while the app was idle.
@target(erlang)
pub fn a_wake_still_reports_a_resize_test() {
  let event =
    with_size(100, 40, fn() {
      with_replies_bits([], fn() {
        erlang.waker()()
        let assert Ok(#(event, _)) =
          erlang.new().poll(erlang.blank_state(), 5000)
        event
      })
    })
  event |> should.equal(backend.Resize(100, 40))
}

// A wake inside the Escape deadline neither drops the Escape nor reports it
// early: it still arrives as a key press once the deadline has passed.
@target(erlang)
pub fn a_wake_inside_the_escape_deadline_keeps_the_escape_test() {
  let #(woken, event) =
    with_replies_bits([<<27>>], fn() {
      let b = erlang.new()
      let assert Ok(#(first, s1)) = b.poll(erlang.blank_state(), 5000)
      first |> should.equal(backend.Tick)
      erlang.waker()()
      let assert Ok(#(woken, s2)) = b.poll(s1, 5000)
      let assert Ok(#(event, _)) = b.poll(s2, 5000)
      #(woken, event)
    })
  woken |> should.equal(backend.Tick)
  event |> should.equal(backend.KeyPress("esc"))
}

// A poll that does not wait leaves a wake for the next poll that does: the app
// loop polls with no timeout to collect a burst, and must not lose a wake.
@target(erlang)
pub fn a_poll_that_does_not_wait_keeps_the_wake_test() {
  let #(first, elapsed) =
    with_replies_bits([], fn() {
      let b = erlang.new()
      erlang.waker()()
      let assert Ok(#(first, s1)) = b.poll(erlang.blank_state(), 0)
      let start = monotonic_ms(Millisecond)
      let assert Ok(#(_, _)) = b.poll(s1, 5000)
      #(first, monotonic_ms(Millisecond) - start)
    })
  first |> should.equal(backend.Tick)
  { elapsed < 1000 } |> should.equal(True)
}
