#!/usr/bin/env python3
"""Exercise intentional wake and input batching regressions in a temporary
checkout.

Run with: python3 dev/check_wake_mutations.py
Same rules as check_unicode_mutations.py: only assertion failures kill a
mutant, and the working tree is never edited.
"""

import sys

from check_unicode_mutations import Mutation, main

ERL = "src/etui_terminal_ffi.erl"
NODE = "src/etui/backend/node_ffi.mjs"
APP = "src/etui/app.gleam"

MUTATIONS = [
    Mutation("ignore wakes on Erlang", ERL,
             "{etui_wake} -> flush_wakes(), {error, read_timeout}",
             "{etui_unknown} -> flush_wakes(), {error, read_timeout}",
             targets=("erlang",)),
    Mutation("deliver every piled-up wake on Erlang", ERL,
             "{etui_wake} -> flush_wakes(), {error, read_timeout}",
             "{etui_wake} -> {error, read_timeout}",
             targets=("erlang",)),
    Mutation("wake the calling process instead of the app", ERL,
             "fun() -> Pid ! {etui_wake}, nil end",
             "fun() -> self() ! {etui_wake}, Pid, nil end",
             targets=("erlang",)),
    Mutation("skip the size check on a blank state's first poll",
             "src/etui/backend/erlang.gleam",
             "last_size_check: monotonic_ms_ffi() - size_poll_idle_ms,",
             "last_size_check: monotonic_ms_ffi(),",
             targets=("erlang",)),
    Mutation("forget a wake sent between polls on Node", NODE,
             "  wakePending = true;\n", "",
             targets=("javascript",)),
    Mutation("leave a poll in progress waiting on Node", NODE,
             "  while (inputResolvers.length > 0) inputResolvers.shift()(null);\n", "",
             targets=("javascript",)),
    Mutation("deliver a pending wake twice on Node", NODE,
             "  if (wakePending) {\n    wakePending = false;\n",
             "  if (wakePending) {\n",
             targets=("javascript",)),
    Mutation("let a wake that ended a poll end the next one too on Node", NODE,
             "  if (inputBuffer.length > 0) return inputBuffer.shift();\n  wakePending = false;\n",
             "  if (inputBuffer.length > 0) return inputBuffer.shift();\n",
             targets=("javascript",)),
    Mutation("let a resize swallow a wake on Node", NODE,
             "  if (resizeQueue.length > 0) return \"\";\n",
             "  if (resizeQueue.length > 0) {\n    wakePending = false;\n    return \"\";\n  }\n",
             targets=("javascript",)),
    Mutation("consume a wake in a poll that may not wait on Erlang", ERL,
             "        {etui_input_closed} -> {error, input_closed}\n    after 0 ->",
             "        {etui_input_closed} -> {error, input_closed};\n"
             "        {etui_wake} -> {error, read_timeout}\n    after 0 ->",
             targets=("erlang",)),
    Mutation("consume a wake in a poll that may not wait on Node", NODE,
             "  if (timeoutMs <= 0) return \"\";\n", "",
             targets=("javascript",)),
    Mutation("draw after every event on Erlang", APP,
             "  case should_quit(state) {\n    True -> #(state, source)",
             "  case True {\n    True -> #(state, source)",
             targets=("erlang",)),
    Mutation("draw after every event on JavaScript", APP,
             "  case should_quit(state) {\n    True -> promise.resolve(#(state, source))",
             "  case True {\n    True -> promise.resolve(#(state, source))",
             targets=("javascript",)),
    Mutation("keep batching after quit on Erlang", APP,
             "  case should_quit(state) {\n    True -> #(state, source)",
             "  case should_quit(state) && False {\n    True -> #(state, source)",
             targets=("erlang",)),
    Mutation("keep batching after quit on JavaScript", APP,
             "  case should_quit(state) {\n    True -> promise.resolve(#(state, source))",
             "  case should_quit(state) && False {\n    True -> promise.resolve(#(state, source))",
             targets=("javascript",)),
]

if __name__ == "__main__":
    sys.exit(main(MUTATIONS))
