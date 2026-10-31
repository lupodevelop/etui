-module(etui_fake_console).
-export([with_replies/2, with_size/3, wake_later/2]).

%% Run Action with a fake terminal as the I/O group leader.
%%
%% Successive reads get the given replies: a binary of typed bytes, `eof`, or
%% `failed` for an I/O error. After the last one the terminal stays silent, so
%% a reader that kept asking would block rather than spin, and a regression
%% cannot loop or flood a mailbox.  The terminal is 80 columns by 24 rows,
%% the size a blank backend state starts with.
with_replies(Replies, Action) ->
    with_replies_(Replies, Action).

%% Run Action with a terminal of the given size.
with_size(Cols, Rows, Action) ->
    put(etui_fake_size, {Cols, Rows}),
    try Action() after erase(etui_fake_size) end.

with_replies_(Replies, Action) ->
    Previous = group_leader(),
    Size = case get(etui_fake_size) of undefined -> {80, 24}; S -> S end,
    Console = spawn(fun() -> serve(Size, Replies) end),
    true = group_leader(Console, self()),
    try
        Action()
    after
        true = group_leader(Previous, self()),
        stop_reader(),
        exit(Console, kill)
    end.

serve(Size, Replies) ->
    receive
        {io_request, From, Tag, {get_chars, _, _, _}} ->
            case Replies of
                [Reply | More] ->
                    From ! {io_reply, Tag, as_chars(Reply)},
                    serve(Size, More);
                [] ->
                    serve(Size, [])
            end;
        {io_request, From, Tag, {get_geometry, columns}} ->
            From ! {io_reply, Tag, element(1, Size)},
            serve(Size, Replies);
        {io_request, From, Tag, {get_geometry, rows}} ->
            From ! {io_reply, Tag, element(2, Size)},
            serve(Size, Replies);
        {io_request, From, Tag, _Other} ->
            From ! {io_reply, Tag, {error, enotsup}},
            serve(Size, Replies)
    end.

as_chars(Bin) when is_binary(Bin) -> binary_to_list(Bin);
as_chars(failed) -> {error, terminated};
as_chars(Other) -> Other.

stop_reader() ->
    case whereis(etui_kbd_reader) of
        undefined -> ok;
        Reader ->
            Monitor = monitor(process, Reader),
            exit(Reader, kill),
            receive {'DOWN', Monitor, process, Reader, _} -> ok end
    end.

%% Wake the backend polling in Pid after Ms milliseconds.
wake_later(Pid, Ms) ->
    spawn(fun() -> timer:sleep(Ms), etui_terminal_ffi:wake(Pid) end),
    nil.
