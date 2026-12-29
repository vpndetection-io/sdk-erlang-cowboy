%% The adapter against a REAL Cowboy server on a real socket, plus the shared
%% conformance corpus asserted end to end rather than against the core.
%%
%% What is NOT here is the condition matrix, fail-open and the selectors: those
%% are framework-independent and are asserted once for Erlang, in the
%% vpndetection package's own suite. Repeating them per adapter is how two
%% adapters end up disagreeing about which copy is right.
%%
%% A loopback client makes `cowboy_req:peer/1' a bogon, which is answered
%% locally without a request. Anything that needs a served answer therefore has
%% to arrive wearing a public address, through a selector.
-module(vpndetection_cowboy_tests).

-include_lib("eunit/include/eunit.hrl").

%% Cowboy calls init/2 on the handler MODULE, and both the app under test and
%% the stub API are handlers, so one callback serves both and the route's own
%% state says which.
-export([init/2, log/2]).

-define(PUBLIC_IP, <<"45.83.91.1">>).
-define(GOOGLEBOT, <<"Mozilla/5.0 (compatible; Googlebot/2.1; +http://www.google.com/bot.html)">>).
-define(SPOOFED, <<"Mozilla/5.0 (compatible; bingbot/2.0; +http://www.bing.com/bingbot.htm)">>).

%%% ---------------------------------------------------------------- the corpus

corpus_conditions_test_() ->
    {setup, fun start_apps/0, fun stop_apps/1,
     {inparallel,
      [{binary_to_list(Name), fun() -> assert_condition(Case) end}
       || #{<<"name">> := Name} = Case <- corpus(<<"conditions">>)]}}.

assert_condition(#{<<"condition">> := Condition, <<"expect">> := Expect, <<"why">> := Why} = Case) ->
    {Ip, Body} = fixture(Case),
    Api = api(Body),
    Warnings = collector(),
    App = app(#{
        base_url => base_url(Api),
        retries => 0,
        ip_selector => fun(_View) -> Ip end,
        block_condition => Condition,
        on_warn => sink(Warnings)
    }),

    {Status, Seen} = get(App, "/", []),

    Want = case maps:get(<<"blocked">>, Expect) of true -> 403; false -> 200 end,
    ?assertEqual({Want, Why}, {Status, Why}),
    %% The status alone passes every case the condition lets through with the
    %% middleware removed, so the handler must also see the answer it attached.
    case Status of
        403 -> ?assertEqual({#{<<"error">> => <<"access denied">>}, Why}, {Seen, Why});
        200 -> ?assertEqual({attached(Case, Ip), Why}, {maps:with(maps:keys(attached(Case, Ip)), Seen), Why})
    end,
    Missing = maps:get(<<"missing">>, Expect, []),
    Reported = [W || W <- seen(Warnings), binary:match(W, <<"can never match">>) =/= nomatch],
    ?assertEqual({min(length(Missing), 1), Why}, {length(Reported), Why}),
    [?assertNotEqual({M, nomatch}, {M, binary:match(hd(Reported), M)}) || M <- Missing],
    stop(App),
    stop(Api).

%%% ------------------------------------------------- what only Cowboy can show

%% A capped lookup is a failed one: the visitor is let through with no answer
%% attached and the handler sees the quota_exceeded error, `fail_closed' refuses
%% the request, no condition is evaluated, and the failure is logged at error level
%% naming quota_exceeded, once however many visitors are capped. Through 2.2.8 the
%% basics were attached as an answer and nothing was logged.
a_capped_lookup_lets_the_visitor_through_and_fail_closed_refuses_it_test_() ->
    {setup, fun start_apps/0, fun stop_apps/1, fun() ->
        #{<<"body">> := Capped, <<"condition">> := Condition, <<"expect">> := Expect} = corpus(<<"capped">>),
        Api = api(Capped),
        Handler = log_to_self(),
        Open = app(#{base_url => base_url(Api), retries => 0, ip_selector => fun(_) -> ?PUBLIC_IP end,
                     block_condition => Condition}),

        Visits = [get(Open, "/", []) || _ <- lists:seq(1, 4)],

        [begin
             ?assertEqual(maps:get(<<"passes">>, maps:get(<<"failOpen">>, Expect)), Status =:= 200),
             ?assertEqual(maps:get(<<"attached">>, maps:get(<<"failOpen">>, Expect)),
                          maps:get(<<"is_vpn">>, Body) =/= null),
             ?assertEqual(true, maps:get(<<"attached">>, Body)),
             ?assertEqual(<<"quota_exceeded">>, maps:get(<<"error">>, Body))
         end || {Status, Body} <- Visits],
        %% Four capped visitors, one log line, at the level and naming what the corpus says.
        #{<<"level">> := Level, <<"names">> := Names} = maps:get(<<"log">>, Expect),
        [{Logged, Line}] = logged(),
        ?assertEqual(binary_to_atom(Level), Logged),
        ?assertNotEqual(nomatch, binary:match(Line, Names)),

        Closed = app(#{base_url => base_url(Api), retries => 0, ip_selector => fun(_) -> ?PUBLIC_IP end,
                       block_condition => Condition, fail_closed => true}),
        {ClosedStatus, _} = get(Closed, "/", []),
        ?assertEqual(not maps:get(<<"passes">>, maps:get(<<"failClosed">>, Expect)), ClosedStatus =:= 403),
        ?assertEqual(403, ClosedStatus),
        ?assertMatch([{error, _}], logged()),
        logger:remove_handler(Handler),
        stop(Open),
        stop(Closed),
        stop(Api)
    end}.

%% A key past its quota is refused with a 429 quota_exceeded, with no Retry-After and no
%% answer, and the visitor is treated as a capped one is: let through with nothing attached
%% and the handler seeing the error, refused under `fail_closed', and logged once however
%% many visitors there are. Through 3.0.0 only a capped answer, which no API sends now,
%% was logged, so a site whose key ran out saw nothing.
a_spent_quota_lets_the_visitor_through_and_fail_closed_refuses_it_test_() ->
    {setup, fun start_apps/0, fun stop_apps/1, fun() ->
        #{<<"status">> := Status, <<"headers">> := Headers, <<"body">> := Body, <<"condition">> := Condition,
          <<"expect">> := Expect} = corpus(<<"quotaSpent">>),
        ?assertEqual(429, Status),
        ?assertEqual(#{}, Headers),
        Api = api(Body, Status),
        Handler = log_to_self(),
        Open = app(#{base_url => base_url(Api), retries => 0, ip_selector => fun(_) -> ?PUBLIC_IP end,
                     block_condition => Condition}),

        Visits = [get(Open, "/", []) || _ <- lists:seq(1, 4)],

        [begin
             ?assertEqual(maps:get(<<"passes">>, maps:get(<<"failOpen">>, Expect)), VisitStatus =:= 200),
             ?assertEqual(maps:get(<<"attached">>, maps:get(<<"failOpen">>, Expect)),
                          maps:get(<<"is_vpn">>, Visit) =/= null),
             ?assertEqual(true, maps:get(<<"attached">>, Visit)),
             ?assertEqual(<<"quota_exceeded">>, maps:get(<<"error">>, Visit))
         end || {VisitStatus, Visit} <- Visits],
        %% Four visitors, one log line, at the level and naming what the corpus says.
        #{<<"level">> := Level, <<"names">> := Names} = maps:get(<<"log">>, Expect),
        [{Logged, Line}] = logged(),
        ?assertEqual(binary_to_atom(Level), Logged),
        ?assertNotEqual(nomatch, binary:match(Line, Names)),

        Closed = app(#{base_url => base_url(Api), retries => 0, ip_selector => fun(_) -> ?PUBLIC_IP end,
                       block_condition => Condition, fail_closed => true}),
        {ClosedStatus, _} = get(Closed, "/", []),
        ?assertEqual(not maps:get(<<"passes">>, maps:get(<<"failClosed">>, Expect)), ClosedStatus =:= 403),
        ?assertEqual(403, ClosedStatus),
        ?assertMatch([{error, _}], logged()),
        logger:remove_handler(Handler),
        stop(Open),
        stop(Closed),
        stop(Api)
    end}.

%% A failure that is no spent quota never writes the quota's line: a server error and a
%% refused key fail open as before, each with one line of its own.
a_failure_that_is_no_spent_quota_writes_no_quota_line_test_() ->
    {setup, fun start_apps/0, fun stop_apps/1, fun() ->
        Handler = log_to_self(),
        [begin
             Api = api(#{<<"error">> => <<"quota_exceeded">>}, Status),
             App = app(#{base_url => base_url(Api), retries => 0, ip_selector => fun(_) -> ?PUBLIC_IP end,
                         block_condition => #{is_vpn => true}}),
             Visits = [get(App, "/", []) || _ <- lists:seq(1, 3)],
             [?assertEqual({200, Kind}, {VisitStatus, maps:get(<<"error">>, Visit)})
              || {VisitStatus, Visit} <- Visits],
             stop(App),
             stop(Api)
         end || {Status, Kind} <- [{500, <<"server_error">>}, {401, <<"unauthorized">>}]],
        Lines = logged(),
        ?assertMatch([{warning, _}, {error, _}], Lines),
        ?assertEqual([], [Line || {_, Line} <- Lines, binary:match(Line, <<"quota">>) =/= nomatch]),
        logger:remove_handler(Handler)
    end}.

log_to_self() ->
    Id = list_to_atom("vpndetection_capped_" ++ integer_to_list(erlang:unique_integer([positive]))),
    ok = logger:add_handler(Id, ?MODULE, #{level => all, config => #{pid => self()}}),
    Id.

%% The logger handler: each event goes to the test process.
log(#{level := Level, msg := Msg}, #{config := #{pid := Pid}}) ->
    Line = case Msg of
        {string, Text} -> iolist_to_binary(Text);
        {Format, Args} when is_list(Format) -> iolist_to_binary(io_lib:format(Format, Args));
        {report, Report} -> iolist_to_binary(io_lib:format("~p", [Report]))
    end,
    Pid ! {logged, Level, Line},
    ok.

logged() ->
    receive
        {logged, Level, Line} -> [{Level, Line} | logged()]
    after 200 ->
        []
    end.

enriches_the_request_and_leaves_the_decision_to_the_handler_test_() ->
    {setup, fun start_apps/0, fun stop_apps/1, fun() ->
        Api = api(#{<<"is_vpn">> => true}),
        App = app(#{base_url => base_url(Api), ip_selector => fun(_) -> ?PUBLIC_IP end}),

        {200, Body} = get(App, "/", []),

        ?assertEqual(true, maps:get(<<"attached">>, Body)),
        ?assertEqual(true, maps:get(<<"is_vpn">>, Body)),
        ?assertEqual(?PUBLIC_IP, maps:get(<<"ip">>, Body)),
        ?assertEqual([?PUBLIC_IP], asked(Api)),
        stop(App),
        stop(Api)
    end}.

a_blocked_request_never_reaches_the_handler_test_() ->
    {setup, fun start_apps/0, fun stop_apps/1, fun() ->
        Api = api(#{<<"is_vpn">> => true}),
        App = app(#{base_url => base_url(Api), ip_selector => fun(_) -> ?PUBLIC_IP end,
                    block_condition => #{is_vpn => true}}),

        {Status, Body} = get(App, "/", []),

        ?assertEqual(403, Status),
        ?assertEqual(#{<<"error">> => <<"access denied">>}, Body),
        ?assertEqual(error, maps:find(<<"attached">>, Body)),
        stop(App),
        stop(Api)
    end}.

on_blocked_replaces_the_refusal_test_() ->
    {setup, fun start_apps/0, fun stop_apps/1, fun() ->
        Api = api(#{<<"is_vpn">> => true, <<"vpn">> => #{<<"provider">> => <<"nordvpn">>}}),
        App = app(#{
            base_url => base_url(Api),
            ip_selector => fun(_) -> ?PUBLIC_IP end,
            block_condition => #{is_vpn => true},
            on_blocked => fun(Req, Found) ->
                Provider = maps:get(provider, maps:get(vpn, maps:get(result, Found))),
                cowboy_req:reply(451, #{<<"content-type">> => <<"text/plain">>}, Provider, Req)
            end
        }),

        ?assertEqual({451, <<"nordvpn">>}, raw(App, "/", [])),
        stop(App),
        stop(Api)
    end}.

skip_leaves_the_request_untouched_test_() ->
    {setup, fun start_apps/0, fun stop_apps/1, fun() ->
        Api = api(#{<<"is_vpn">> => true}),
        App = app(#{
            base_url => base_url(Api),
            ip_selector => fun(_) -> ?PUBLIC_IP end,
            block_condition => #{is_vpn => true},
            skip => fun(Req) -> cowboy_req:path(Req) =:= <<"/healthz">> end
        }),

        {200, Body} = get(App, "/healthz", []),

        ?assertEqual(false, maps:get(<<"attached">>, Body)),
        ?assertEqual([], asked(Api)),
        stop(App),
        stop(Api)
    end}.

a_failing_lookup_lets_the_visitor_through_test_() ->
    {setup, fun start_apps/0, fun stop_apps/1, fun() ->
        Api = api(#{<<"error">> => <<"boom">>}, 500),
        App = app(#{base_url => base_url(Api), retries => 0,
                    ip_selector => fun(_) -> ?PUBLIC_IP end,
                    block_condition => #{is_vpn => true}}),

        {200, Body} = get(App, "/", []),

        ?assertEqual(<<"server_error">>, maps:get(<<"error">>, Body)),
        stop(App),
        stop(Api)
    end}.

%% The test that matters. Every other assertion here would pass whether or not
%% the selector is right, because a direct connection has nothing to confuse.
a_forged_x_forwarded_for_is_ignored_by_default_test_() ->
    {setup, fun start_apps/0, fun stop_apps/1, fun() ->
        Api = api(#{<<"is_vpn">> => true}),
        App = app(#{base_url => base_url(Api)}),

        {200, Body} = get(App, "/", [{"X-Forwarded-For", binary_to_list(?PUBLIC_IP)}]),

        ?assertEqual(<<"127.0.0.1">>, maps:get(<<"ip">>, Body)),
        ?assertEqual(true, maps:get(<<"is_bogon">>, Body)),
        ?assertEqual([], asked(Api)),
        stop(App),

        Trusting = app(#{base_url => base_url(Api),
                         ip_selector => vpndetection_selectors:xff(0)}),
        {200, Forwarded} = get(Trusting, "/", [{"X-Forwarded-For", binary_to_list(?PUBLIC_IP)}]),
        ?assertEqual(?PUBLIC_IP, maps:get(<<"ip">>, Forwarded)),
        ?assertEqual([?PUBLIC_IP], asked(Api)),
        stop(Trusting),
        stop(Api)
    end}.

a_header_selector_reads_the_edge_that_writes_it_test_() ->
    {setup, fun start_apps/0, fun stop_apps/1, fun() ->
        Api = api(#{<<"is_vpn">> => true}),
        App = app(#{base_url => base_url(Api),
                    ip_selector => vpndetection_selectors:header(<<"CF-Connecting-IP">>)}),

        get(App, "/", [{"CF-Connecting-IP", "45.83.91.9"}]),

        ?assertEqual([<<"45.83.91.9">>], asked(Api)),
        stop(App),
        stop(Api)
    end}.

%% A proxy may write the visitor's address with its port, 45.83.91.1:51234. The visitor is
%% looked up without it, so a condition still refuses them.
an_address_a_proxy_wrote_with_its_port_is_refused_test_() ->
    {setup, fun start_apps/0, fun stop_apps/1, fun() ->
        Api = api(#{<<"is_vpn">> => true}),
        App = app(#{base_url => base_url(Api), retries => 0, block_condition => #{is_vpn => true},
                    ip_selector => vpndetection_selectors:header(<<"X-Real-IP">>)}),

        {Status, _} = get(App, "/", [{"X-Real-IP", "45.83.91.1:51234"}]),

        ?assertEqual({403, [?PUBLIC_IP]}, {Status, asked(Api)}),
        stop(App),
        stop(Api)
    end}.

%% A visitor who writes the header the selector trusts can name a new private
%% address on every request: one warning for them all, and a zoned one is private
%% too, so nothing is asked about it.
private_addresses_in_a_header_warn_once_and_a_zoned_one_sends_nothing_test_() ->
    {setup, fun start_apps/0, fun stop_apps/1, fun() ->
        Api = api(#{<<"is_vpn">> => true}),
        Warnings = collector(),
        App = app(#{base_url => base_url(Api), retries => 0, on_warn => sink(Warnings),
                    ip_selector => vpndetection_selectors:header(<<"X-Real-IP">>)}),

        [begin
             {200, Body} = get(App, "/", [{"X-Real-IP", Ip}]),
             ?assertEqual({Ip, list_to_binary(Ip), true},
                          {Ip, maps:get(<<"ip">>, Body), maps:get(<<"is_bogon">>, Body)})
         end || Ip <- ["10.0.0.1", "192.168.1.1", "::1%lo", "::ffff:10.0.0.1%eth0"]],

        ?assertEqual([], asked(Api)),
        ?assertMatch([_], seen(Warnings)),
        stop(App),
        stop(Api)
    end}.

%% The text after a `%' is whatever the visitor wrote, so no part of it is named.
corpus_the_private_address_warning_names_no_part_of_a_zone_test_() ->
    {setup, fun start_apps/0, fun stop_apps/1, fun() ->
        #{<<"zoned">> := #{<<"ip">> := Zoned, <<"names">> := Named}} = corpus(<<"bogonWarning">>),
        Self = self(),
        {ok, Configured} = vpndetection_cowboy:core(#{api_key => <<"k">>,
                                                      on_warn => fun(W) -> Self ! {warned, W} end,
                                                      ip_selector => vpndetection_selectors:header(<<"x-real-ip">>)}),
        Req = #{peer => {{45, 83, 91, 1}, 40000}, headers => #{<<"x-real-ip">> => Zoned}},
        {ok, _, _} = vpndetection_cowboy:execute(Req, #{vpndetection => Configured}),
        [Warning] = warnings(),
        ?assertNotEqual(nomatch, binary:match(Warning, <<"as ", Named/binary, ", which is not a public">>)),
        ?assertEqual(nomatch, binary:match(Warning, <<"forged">>)),
        ?assertEqual(nomatch, binary:match(Warning, <<27>>)),
        vpndetection_middleware:close(maps:get(core, Configured))
    end}.

%% A visitor writes any byte in a header. One that is no UTF-8, in a crawler's agent
%% or in an entry of its own before the proxy's, failed its request with a 500.
a_header_that_is_not_utf8_is_served_test_() ->
    {setup, fun start_apps/0, fun stop_apps/1, fun() ->
        Api = api(#{<<"is_vpn">> => false}),
        App = app(#{base_url => base_url(Api), retries => 0, allow_bots => true,
                    ip_selector => vpndetection_selectors:xff(1)}),
        [begin
             {Status, Body} = lines_get(App, Lines),
             ?assertEqual({Lines, 200, <<"66.249.66.1">>, null},
                          {Lines, Status, maps:get(<<"ip">>, Body), maps:get(<<"error">>, Body)})
         end || Lines <- [[<<"X-Forwarded-For: 66.249.66.1">>, <<"User-Agent: Googlebot ", 255>>],
                          [<<"X-Forwarded-For: ", 255, ", 66.249.66.1">>]]],
        stop(App),
        stop(Api)
    end}.

%% Behind a balancer speaking the PROXY protocol, every visitor arrives from the
%% balancer, and the header it writes first on the connection names the visitor.
%% Only a trusted peer's header is read: from anywhere else it is a forgery.
the_proxy_protocol_source_is_read_from_a_trusted_balancer_test_() ->
    {setup, fun start_apps/0, fun stop_apps/1, fun() ->
        Api = api(#{<<"is_vpn">> => true}),
        Options = #{base_url => base_url(Api)},
        Trusting = proxied_app(Options#{ip_selector => vpndetection_selectors:proxy_protocol([<<"127.0.0.0/8">>])}),
        [begin
             {200, Body} = proxied_get(Trusting, proxy_header(Version, {45, 83, 91, 1})),
             ?assertEqual({Version, ?PUBLIC_IP}, {Version, maps:get(<<"ip">>, Body)}),
             ?assertEqual(true, maps:get(<<"is_vpn">>, Body))
         end || Version <- [1, 2]],
        ?assertEqual([?PUBLIC_IP], asked(Api)),
        %% A balancer's health check carries no source, so the peer answers.
        {200, Local} = proxied_get(Trusting, ranch_proxy_header:header(#{version => 2, command => local})),
        ?assertEqual(<<"127.0.0.1">>, maps:get(<<"ip">>, Local)),
        stop(Trusting),

        Elsewhere = proxied_app(Options#{ip_selector => vpndetection_selectors:proxy_protocol([<<"10.9.9.9">>])}),
        {200, Forged} = proxied_get(Elsewhere, proxy_header(1, {45, 83, 91, 2})),
        ?assertEqual(<<"127.0.0.1">>, maps:get(<<"ip">>, Forged)),
        ?assertEqual(true, maps:get(<<"is_bogon">>, Forged)),
        ?assertEqual([?PUBLIC_IP], asked(Api)),
        stop(Elsewhere),

        %% Without the selector the header changes nothing: the default is the peer.
        Default = proxied_app(Options),
        {200, Peer} = proxied_get(Default, proxy_header(2, {45, 83, 91, 3})),
        ?assertEqual(<<"127.0.0.1">>, maps:get(<<"ip">>, Peer)),
        ?assertEqual([?PUBLIC_IP], asked(Api)),
        stop(Default),
        stop(Api)
    end}.

%% A header sent on two lines is one list (RFC 9110 section 5.3): the visitor's own line first and
%% the proxy's second must reach the selector as both, so depth 1 picks the PROXY's entry. Cowboy
%% joins the lines itself, with a comma and a space, as it reads the request (cowboy_http), so the
%% selector's view of the header is already the one list. Sent by hand, since httpc folds
%% duplicates into one line itself.
a_repeated_x_forwarded_for_is_one_list_test_() ->
    {setup, fun start_apps/0, fun stop_apps/1, fun() ->
        Api = api(#{<<"is_vpn">> => true}),
        Lines = ["X-Forwarded-For: 66.66.66.66", "X-Forwarded-For: 45.83.91.1"],

        Depth1 = app(#{base_url => base_url(Api), ip_selector => vpndetection_selectors:xff(1)}),
        {200, Proxy} = lines_get(Depth1, Lines),
        ?assertEqual(?PUBLIC_IP, maps:get(<<"ip">>, Proxy)),
        ?assertEqual([?PUBLIC_IP], asked(Api)),
        stop(Depth1),

        %% In the order they arrived: the left-most entry is the first line's.
        Depth0 = app(#{base_url => base_url(Api), ip_selector => vpndetection_selectors:xff(0)}),
        {200, Visitor} = lines_get(Depth0, Lines),
        ?assertEqual(<<"66.66.66.66">>, maps:get(<<"ip">>, Visitor)),
        stop(Depth0),

        %% The same chain on one line is the same answer.
        One = app(#{base_url => base_url(Api), ip_selector => vpndetection_selectors:xff(1)}),
        {200, Single} = lines_get(One, ["X-Forwarded-For: 66.66.66.66, 45.83.91.1"]),
        ?assertEqual(?PUBLIC_IP, maps:get(<<"ip">>, Single)),
        stop(One),
        stop(Api)
    end}.

depth_counts_trusted_hops_from_the_right_test_() ->
    {setup, fun start_apps/0, fun stop_apps/1, fun() ->
        Api = api(#{<<"is_vpn">> => true}),
        App = app(#{base_url => base_url(Api), ip_selector => vpndetection_selectors:xff(1)}),

        get(App, "/", [{"X-Forwarded-For", "45.83.91.1, 70.41.3.18, 150.172.238.178"}]),

        ?assertEqual([<<"150.172.238.178">>], asked(Api)),
        stop(App),
        stop(Api)
    end}.

%% Cowboy's peer is the socket peer with no trusted-proxy setting at all, so on
%% loopback the answer is computed locally and can never block. Local
%% development must not lock you out of your own app.
a_private_client_address_is_answered_locally_and_never_blocks_test_() ->
    {setup, fun start_apps/0, fun stop_apps/1, fun() ->
        Api = api(#{<<"is_vpn">> => true}),
        App = app(#{base_url => base_url(Api), block_condition => #{is_vpn => true}}),

        {Status, Body} = get(App, "/", []),

        ?assertEqual(200, Status),
        ?assertEqual(true, maps:get(<<"is_bogon">>, Body)),
        ?assertEqual([], asked(Api)),
        stop(App),
        stop(Api)
    end}.

a_condition_that_constrains_nothing_is_refused_when_the_core_is_built_test() ->
    ?assertMatch({error, {constrains_nothing, _, _}},
                 vpndetection_cowboy:core(#{block_condition => #{is_vpn => false}})).

%% Built with the key and nothing else. `os:getenv/1' answers `false' for an unset
%% variable, which made the core raise function_clause until vpndetection 3.5.2;
%% now it runs with no key and says so once.
the_readme_setup_builds_with_the_variable_set_or_unset_test() ->
    Previous = os:getenv("VPNDETECTION_API_KEY"),
    try
        os:putenv("VPNDETECTION_API_KEY", "sekrit"),
        {ok, #{core := Keyed}} = vpndetection_cowboy:core(#{api_key => os:getenv("VPNDETECTION_API_KEY")}),
        ?assertEqual(<<"sekrit">>, (maps:get(api_key, maps:get(client, Keyed)))()),
        vpndetection_middleware:close(Keyed),

        os:unsetenv("VPNDETECTION_API_KEY"),
        Self = self(),
        {ok, #{core := Keyless}} = vpndetection_cowboy:core(#{api_key => os:getenv("VPNDETECTION_API_KEY"),
                                                              on_warn => fun(M) -> Self ! {warned, M} end}),
        ?assertEqual(undefined, maps:get(api_key, maps:get(client, Keyless))),
        ?assertMatch([_], warnings()),
        vpndetection_middleware:close(Keyless)
    after
        case Previous of
            false -> os:unsetenv("VPNDETECTION_API_KEY");
            Value -> os:putenv("VPNDETECTION_API_KEY", Value)
        end
    end.

warnings() ->
    receive {warned, Message} -> [Message | warnings()] after 0 -> [] end.

%% The same setup again, from a PUBLIC peer with a forged X-Forwarded-For, the
%% lookup answered by the stub: a core that dropped the key, or read the header by
%% default, would pass the test above. Cowboy's peer is the socket's, which a
%% client on this machine cannot make public, so the request goes to the
%% middleware callback with the peer set where Cowboy sets it.
the_readme_key_reaches_the_api_for_a_public_peer_test_() ->
    {setup, fun start_apps/0, fun stop_apps/1, fun() ->
        Previous = os:getenv("VPNDETECTION_API_KEY"),
        try
            [begin
                 Api = api(#{<<"is_vpn">> => false}),
                 case Key of
                     false -> os:unsetenv("VPNDETECTION_API_KEY");
                     _ -> os:putenv("VPNDETECTION_API_KEY", Key)
                 end,
                 {ok, Configured} = vpndetection_cowboy:core(#{
                     api_key => os:getenv("VPNDETECTION_API_KEY"),
                     base_url => base_url(Api),
                     on_warn => fun(_) -> ok end
                 }),
                 Req = #{peer => {{45, 83, 91, 1}, 40000},
                         headers => #{<<"x-forwarded-for">> => <<"1.1.1.1">>}},
                 {ok, Enriched, _Env} =
                     vpndetection_cowboy:execute(Req, #{vpndetection => Configured}),
                 Found = vpndetection_cowboy:lookup(Enriched),
                 ?assertEqual(?PUBLIC_IP, maps:get(ip, Found)),
                 ?assertEqual(false, maps:get(is_vpn, maps:get(result, Found))),
                 ?assertEqual([?PUBLIC_IP], asked(Api)),
                 ?assertEqual({Key, [Sent]}, {Key, authorizations(Api)}),
                 vpndetection_middleware:close(maps:get(core, Configured)),
                 stop(Api)
             end || {Key, Sent} <- [{"sekrit", <<"Bearer sekrit">>}, {false, undefined}]]
        after
            case Previous of
                false -> os:unsetenv("VPNDETECTION_API_KEY");
                Value -> os:putenv("VPNDETECTION_API_KEY", Value)
            end
        end
    end}.

%% `allow_bots' as the README sets it up, from a PUBLIC peer: the request's own
%% User-Agent reaches the API, a crawler its operator vouches for passes the
%% condition it otherwise meets with its answer attached, a spoofed one and a
%% request with no User-Agent are refused, and off sends no agent. The request
%% is built here, so it carries no User-Agent a test client would add.
allow_bots_lets_a_verified_crawler_through_for_a_public_peer_test_() ->
    {setup, fun start_apps/0, fun stop_apps/1, fun() ->
        Api = verdict_api(),
        Run = fun(Options, Headers) ->
            {ok, Configured} = vpndetection_cowboy:core(Options#{
                api_key => <<"k">>,
                base_url => base_url(Api),
                block_condition => #{is_vpn => true},
                on_blocked => fun(Req, _Found) -> Req#{refused => true} end,
                on_warn => fun(_) -> ok end
            }),
            Req = #{peer => {{66, 249, 66, 1}, 40000}, headers => Headers},
            Outcome = vpndetection_cowboy:execute(Req, #{vpndetection => Configured}),
            vpndetection_middleware:close(maps:get(core, Configured)),
            Outcome
        end,

        {ok, Passed, _Env} = Run(#{allow_bots => true}, #{<<"user-agent">> => ?GOOGLEBOT}),
        ?assertMatch(#{blocked := false, ip := <<"66.249.66.1">>,
                       result := #{is_vpn := true, user_agent := #{verdict := <<"verified">>}}},
                     vpndetection_cowboy:lookup(Passed)),
        {stop, Spoofed} = Run(#{allow_bots => true}, #{<<"user-agent">> => ?SPOOFED}),
        ?assertMatch(#{refused := true}, Spoofed),
        {stop, Absent} = Run(#{allow_bots => true}, #{}),
        ?assertMatch(#{refused := true}, Absent),
        {stop, Off} = Run(#{}, #{<<"user-agent">> => ?GOOGLEBOT}),
        ?assertMatch(#{refused := true}, Off),
        ?assertEqual([?GOOGLEBOT, ?SPOOFED, none, none], [A || {agent, A} <- seen(asked_by(Api))]),
        stop(Api)
    end}.

%% Past its four crawler names an address is looked up without one, and the handler is told, so a
%% missing verdict isn't read as the plan's doing.
the_handler_is_told_when_a_crawlers_agent_was_withheld_test_() ->
    {setup, fun start_apps/0, fun stop_apps/1, fun() ->
        Api = verdict_api(),
        {ok, Configured} = vpndetection_cowboy:core(#{api_key => <<"k">>, base_url => base_url(Api),
                                                      allow_bots => true, on_warn => fun(_) -> ok end}),
        Withheld = [begin
                        Agent = <<"Mozilla/5.0 (compatible; Examplebot/", (integer_to_binary(N))/binary, ".0)">>,
                        Req = #{peer => {{66, 249, 66, 1}, 40000}, headers => #{<<"user-agent">> => Agent}},
                        {ok, Passed, _Env} = vpndetection_cowboy:execute(Req, #{vpndetection => Configured}),
                        maps:get(agent_withheld, vpndetection_cowboy:lookup(Passed), absent)
                    end || N <- lists:seq(1, 5)],
        ?assertEqual([absent, absent, absent, absent, true], Withheld),
        vpndetection_middleware:close(maps:get(core, Configured)),
        stop(Api)
    end}.

%% A bogon peer, local development with no proxy, sending a crawler's agent under a
%% condition on the verdict, built as the README builds `allow_bots': answered
%% locally with no verdict, which is no plan gap, so `on_missing_field' set to
%% `error' answers it 200 rather than 500 and `warn' logs nothing of the plan, and
%% nothing reaches the API. The public peer's test is the one above this.
a_bogon_peer_with_a_crawler_agent_is_no_plan_gap_test_() ->
    {setup, fun start_apps/0, fun stop_apps/1, fun() ->
        Forged = #{user_agent => #{verdict => <<"spoofed">>}},
        Gaps = fun(Warnings) -> [W || W <- seen(Warnings),
                                      binary:match(W, [<<"does not include">>, <<"user_agent">>]) =/= nomatch] end,
        [begin
             Api = api(#{<<"is_vpn">> => true}),
             Warnings = collector(),
             Options = #{api_key => <<"k">>, base_url => base_url(Api), allow_bots => true,
                         block_condition => Forged, on_missing_field => Action, on_warn => sink(Warnings)},
             %% On a real socket, where a client on this machine is always loopback.
             App = app(Options),
             {Status, Raw} = raw(App, "/", [{"User-Agent", binary_to_list(?GOOGLEBOT)}]),
             ?assertEqual({Action, 200, <<>>}, {Action, Status, case Status of 200 -> <<>>; _ -> Raw end}),
             Body = json:decode(Raw),
             ?assertEqual({Action, true}, {Action, maps:get(<<"is_bogon">>, Body)}),
             ?assertEqual({Action, null}, {Action, maps:get(<<"error">>, Body)}),
             stop(App),
             %% And at the middleware callback with each peer set where Cowboy sets it.
             {ok, Configured} = vpndetection_cowboy:core(Options),
             [begin
                  Req = #{peer => {Peer, 40000}, headers => #{<<"user-agent">> => ?GOOGLEBOT}},
                  {ok, Enriched, _Env} = vpndetection_cowboy:execute(Req, #{vpndetection => Configured}),
                  ?assertMatch(#{blocked := false, error := undefined, result := #{is_bogon := true}},
                               vpndetection_cowboy:lookup(Enriched))
              end || Peer <- [{127, 0, 0, 1}, {10, 0, 0, 1}, {0, 0, 0, 0, 0, 0, 0, 1}]],
             vpndetection_middleware:close(maps:get(core, Configured)),
             ?assertEqual({Action, []}, {Action, Gaps(Warnings)}),
             ?assertEqual({Action, []}, {Action, asked(Api)}),
             stop(Api)
         end || Action <- [error, warn]]
    end}.

%% Named in the chain but never configured: every request would otherwise crash
%% on a missing env key, which is the opposite of the fail-open this middleware
%% promises everywhere else.
an_unconfigured_middleware_lets_the_request_through_test_() ->
    {setup, fun start_apps/0, fun stop_apps/1, fun() ->
        App = listen(#{dispatch => dispatch()}),
        {200, Body} = get(App, "/", []),
        ?assertEqual(false, maps:get(<<"attached">>, Body)),
        stop(App)
    end}.

%%% -------------------------------------------- failed lookups, keys and agents

%% A lookup that fails is told by its kind, once a minute, at the level the corpus names,
%% with no word of the answer or the request. The peer is public and the request goes to
%% the middleware callback, as the README's setup meets a visitor.
corpus_a_failed_lookup_is_logged_by_its_kind_test_() ->
    #{<<"cases">> := Cases, <<"condition">> := Condition, <<"expect">> := Expect} = corpus(<<"failedLookups">>),
    {setup, fun start_apps/0, fun stop_apps/1,
     [{lists:flatten(io_lib:format("~s, ~s", [Name, Side])),
       fun() -> assert_failure_logged(Case, Condition, Side, maps:get(Side, Expect)) end}
      || #{<<"name">> := Name} = Case <- Cases, Side <- [<<"failOpen">>, <<"failClosed">>]]}.

assert_failure_logged(#{<<"status">> := Status, <<"headers">> := Headers, <<"body">> := Body, <<"log">> := Log},
                      Condition, Side, #{<<"passes">> := Passes}) ->
    Api = api(Body, Status, Headers),
    Handler = log_to_self(),
    _ = logged(),
    {ok, Configured} = vpndetection_cowboy:core(#{
        api_key => <<"k">>, base_url => base_url(Api), block_condition => Condition,
        fail_closed => Side =:= <<"failClosed">>,
        on_blocked => fun(Req, _Found) -> Req#{refused => true} end}),
    Req = #{peer => {{45, 83, 91, 1}, 40000}, headers => #{}},
    Outcomes = [vpndetection_cowboy:execute(Req, #{vpndetection => Configured}) || _ <- lists:seq(1, 3)],
    case Passes of
        true ->
            [?assertMatch({ok, _, _}, Outcome) || Outcome <- Outcomes],
            [?assertMatch(#{result := undefined}, vpndetection_cowboy:lookup(Sent))
             || {ok, Sent, _} <- Outcomes];
        false ->
            [?assertMatch({stop, #{refused := true}}, Outcome) || Outcome <- Outcomes]
    end,
    case Log of
        null ->
            ?assertEqual([], logged());
        #{<<"level">> := Level, <<"names">> := Kind} ->
            [{Logged, Line}] = logged(),
            ?assertEqual(case Level of <<"warn">> -> warning; _ -> binary_to_atom(Level) end, Logged),
            ?assertNotEqual(nomatch, binary:match(Line, Kind)),
            [?assertEqual({Text, nomatch}, {Text, binary:match(Line, Text)})
             || Text <- [?PUBLIC_IP | maps:values(Body)]]
    end,
    logger:remove_handler(Handler),
    vpndetection_middleware:close(maps:get(core, Configured)),
    stop(Api).

%% No key, or a blank one, is said once when the core is built, and the core still looks
%% a public visitor up.
corpus_a_core_built_with_no_key_warns_once_test_() ->
    #{<<"keys">> := Keys, <<"warnings">> := Want, <<"names">> := Names} = corpus(<<"noKey">>),
    {setup, fun start_apps/0, fun stop_apps/1,
     [{lists:flatten(io_lib:format("~0p", [Options])), fun() ->
         Api = api(#{<<"is_vpn">> => true}),
         Self = self(),
         {ok, Configured} = vpndetection_cowboy:core(Options#{
             base_url => base_url(Api), on_warn => fun(W) -> Self ! {warned, W} end}),
         Req = #{peer => {{45, 83, 91, 1}, 40000}, headers => #{}},
         {ok, Sent, _} = vpndetection_cowboy:execute(Req, #{vpndetection => Configured}),
         ?assertMatch(#{result := #{is_vpn := true}}, vpndetection_cowboy:lookup(Sent)),
         Lines = warnings(),
         ?assertEqual(Want, length(Lines)),
         [?assertNotEqual({Said, nomatch}, {Said, binary:match(Line, Said)})
          || Line <- Lines,
             Said <- [Names, <<"api_key">>, <<"https://app.vpndetection.io">>, <<"may never match">>]],
         vpndetection_middleware:close(maps:get(core, Configured)),
         stop(Api)
      end} || Options <- [#{} | [#{api_key => Key} || Key <- Keys]]]}.

%% A long agent is sent cut to what the API reads, so a refused visitor stays refused.
corpus_a_long_agent_is_cut_and_still_refused_test_() ->
    #{<<"ip">> := Ip, <<"condition">> := Condition, <<"agents">> := Agents,
      <<"expect">> := #{<<"blocked">> := true, <<"requests">> := Requests}} = corpus(<<"longAgent">>),
    {ok, Peer} = inet:parse_strict_address(binary_to_list(Ip)),
    {setup, fun start_apps/0, fun stop_apps/1,
     [{lists:flatten(io_lib:format("~b bytes", [SentBytes])), fun() ->
         Agent = iolist_to_binary([Prefix, lists:duplicate(Times, Repeat)]),
         Api = verdict_api(),
         {ok, Configured} = vpndetection_cowboy:core(#{
             api_key => <<"k">>, base_url => base_url(Api), allow_bots => true, block_condition => Condition,
             on_blocked => fun(Req, _Found) -> Req#{refused => true} end, on_warn => fun(_) -> ok end}),
         Req = #{peer => {Peer, 40000}, headers => #{<<"user-agent">> => Agent}},
         ?assertMatch({stop, #{refused := true}},
                      vpndetection_cowboy:execute(Req, #{vpndetection => Configured})),
         Seen = [Value || {agent, Value} <- seen(asked_by(Api))],
         ?assertEqual(Requests, length(Seen)),
         ?assertEqual([binary:part(Agent, 0, SentBytes)], Seen),
         vpndetection_middleware:close(maps:get(core, Configured)),
         stop(Api)
      end} || #{<<"prefix">> := Prefix, <<"repeat">> := Repeat, <<"times">> := Times,
                <<"sentBytes">> := SentBytes} <- Agents]}.

%% Under `on_missing_field => error' the visitor is told nothing of what the site blocks
%% on, and the log is, once however many requests fail.
a_missing_member_answers_an_internal_error_and_tells_the_log_test_() ->
    {setup, fun start_apps/0, fun stop_apps/1, fun() ->
        Api = api(#{<<"is_vpn">> => false}),
        Handler = log_to_self(),
        _ = logged(),
        App = app(#{api_key => <<"k">>, base_url => base_url(Api), on_missing_field => error,
                    block_condition => #{is_resproxy => true}, ip_selector => fun(_) -> ?PUBLIC_IP end}),
        [?assertEqual({500, <<"{\"error\":\"internal error\"}">>}, raw(App, "/", [])) || _ <- [1, 2, 3]],
        [{error, Line}] = logged(),
        ?assertNotEqual(nomatch, binary:match(Line, <<"block_condition names is_resproxy">>)),
        logger:remove_handler(Handler),
        stop(App),
        stop(Api)
    end}.

%%% ------------------------------------------------------------------- the app

%% A handler that reports back what the middleware attached.
init(Req, {verdicts, Asked} = State) ->
    Address = iolist_to_binary(lists:join($/, cowboy_req:path_info(Req))),
    Agent = proplists:get_value(<<"user_agent">>, cowboy_req:parse_qs(Req), none),
    Asked ! {agent, Agent},
    Verdict = case Agent of
        none -> #{};
        ?GOOGLEBOT -> #{<<"user_agent">> => #{<<"agent">> => <<"Googlebot">>, <<"kind">> => <<"bot">>,
                                              <<"verdict">> => <<"verified">>}};
        _ -> #{<<"user_agent">> => #{<<"agent">> => <<"Bingbot">>, <<"kind">> => <<"bot">>,
                                     <<"verdict">> => <<"spoofed">>}}
    end,
    Answer = json:encode(Verdict#{<<"ip">> => Address, <<"is_vpn">> => true}),
    {ok, cowboy_req:reply(200, #{<<"content-type">> => <<"application/json">>}, Answer, Req), State};
init(Req, {api, Body, Status, Headers, Asked} = State) ->
    Address = iolist_to_binary(lists:join($/, cowboy_req:path_info(Req))),
    Asked ! {asked, Address},
    Asked ! {authorization, cowboy_req:header(<<"authorization">>, Req, undefined)},
    Answer = json:encode(Body#{<<"ip">> => Address}),
    {ok,
        cowboy_req:reply(Status, Headers#{<<"content-type">> => <<"application/json">>}, Answer, Req),
        State};
init(Req, State) ->
    Found = vpndetection_cowboy:lookup(Req),
    Body = json:encode(#{
        <<"attached">> => Found =/= undefined,
        <<"ip">> => at(Found, ip),
        <<"is_vpn">> => flag(Found, is_vpn),
        <<"is_bogon">> => flag(Found, is_bogon),
        <<"error">> => error_kind(Found)
    }),
    {ok, cowboy_req:reply(200, #{<<"content-type">> => <<"application/json">>}, Body, Req), State}.

at(undefined, _Key) -> null;
at(Found, Key) -> null_for_undefined(maps:get(Key, Found, undefined)).

flag(undefined, _Key) -> null;
flag(#{result := undefined}, _Key) -> null;
flag(#{result := Result}, Key) -> null_for_undefined(maps:get(Key, Result, undefined)).

error_kind(undefined) -> null;
error_kind(#{error := undefined}) -> null;
error_kind(#{error := Error}) -> atom_to_binary(maps:get(kind, Error), utf8).

null_for_undefined(undefined) -> null;
null_for_undefined(Value) -> Value.

%% A key is set, so that the warning of none is no part of what a test reads.
app(Options) ->
    {ok, Core} = vpndetection_cowboy:core(maps:merge(#{api_key => <<"k">>}, Options)),
    listen(#{dispatch => dispatch(), vpndetection => Core}).

dispatch() ->
    cowboy_router:compile([{'_', [{"/[...]", ?MODULE, []}]}]).

listen(Env) ->
    Name = {app, make_ref()},
    {ok, _} = cowboy:start_clear(Name, [{port, 0}], #{
        env => Env,
        middlewares => [cowboy_router, vpndetection_cowboy, cowboy_handler]
    }),
    {Name, ranch:get_port(Name)}.

proxied_app(Options) ->
    {ok, Core} = vpndetection_cowboy:core(maps:merge(#{api_key => <<"k">>}, Options)),
    Name = {app, make_ref()},
    {ok, _} = cowboy:start_clear(Name, [{port, 0}], #{
        proxy_header => true,
        env => #{dispatch => dispatch(), vpndetection => Core},
        middlewares => [cowboy_router, vpndetection_cowboy, cowboy_handler]
    }),
    {Name, ranch:get_port(Name)}.

proxy_header(Version, Source) ->
    ranch_proxy_header:header(#{
        version => Version, command => proxy,
        transport_family => ipv4, transport_protocol => stream,
        src_address => Source, src_port => 40000,
        dest_address => {127, 0, 0, 1}, dest_port => 80
    }).

%% httpc cannot write a PROXY header, so the request goes out by hand.
proxied_get({_Name, Port}, Header) ->
    {ok, Socket} = gen_tcp:connect("127.0.0.1", Port, [binary, {active, false}]),
    ok = gen_tcp:send(Socket, [Header, <<"GET / HTTP/1.1\r\nhost: localhost\r\nconnection: close\r\n\r\n">>]),
    Reply = read_all(Socket, <<>>),
    [<<"HTTP/1.1 ", Code:3/binary, _/binary>> = _Head, Body] = binary:split(Reply, <<"\r\n\r\n">>),
    {binary_to_integer(Code), json:decode(Body)}.

%% A GET with exactly these header lines, each its own line, which httpc never sends.
lines_get({_Name, Port}, Lines) ->
    {ok, Socket} = gen_tcp:connect("127.0.0.1", Port, [binary, {active, false}]),
    ok = gen_tcp:send(Socket, ["GET / HTTP/1.1\r\nhost: localhost\r\n",
                               [[Line, "\r\n"] || Line <- Lines],
                               "connection: close\r\n\r\n"]),
    Reply = read_all(Socket, <<>>),
    [<<"HTTP/1.1 ", Code:3/binary, _/binary>> = _Head, Body] = binary:split(Reply, <<"\r\n\r\n">>),
    {binary_to_integer(Code), json:decode(Body)}.

read_all(Socket, Acc) ->
    case gen_tcp:recv(Socket, 0, 5000) of
        {ok, Data} -> read_all(Socket, <<Acc/binary, Data/binary>>);
        {error, closed} -> Acc
    end.

%%% ------------------------------------------------------------- the stub API

%% A stand-in API, served by Cowboy on a random port, that answers every lookup
%% from one body and records what it was asked about - so "never touched the
%% network" is asserted rather than assumed.
api(Body) ->
    api(Body, 200).

api(Body, Status) ->
    api(Body, Status, #{}).

api(Body, Status, Headers) ->
    Asked = collector(),
    Name = {api, make_ref()},
    Dispatch = cowboy_router:compile([
        {'_', [{"/[...]", ?MODULE, {api, maps:without([<<"ip">>], Body), Status, Headers, Asked}}]}
    ]),
    {ok, _} = cowboy:start_clear(Name, [{port, 0}], #{env => #{dispatch => Dispatch}}),
    {Name, ranch:get_port(Name), Asked}.

%% Answers every address as a VPN, with the verdict for the agent it was sent:
%% `verified' for Googlebot's, `spoofed' for any other, none when none came.
verdict_api() ->
    Asked = collector(),
    Name = {api, make_ref()},
    Dispatch = cowboy_router:compile([{'_', [{"/[...]", ?MODULE, {verdicts, Asked}}]}]),
    {ok, _} = cowboy:start_clear(Name, [{port, 0}], #{env => #{dispatch => Dispatch}}),
    {Name, ranch:get_port(Name), Asked}.

asked_by({_Name, _Port, Collector}) ->
    Collector.

base_url({_Name, Port, _Asked}) ->
    iolist_to_binary(["http://127.0.0.1:", integer_to_list(Port)]).

asked({_Name, _Port, Collector}) ->
    [A || {asked, A} <- seen(Collector)].

authorizations({_Name, _Port, Collector}) ->
    [A || {authorization, A} <- seen(Collector)].

stop({Name, _Port}) -> ok = cowboy:stop_listener(Name);
stop({Name, _Port, _Asked}) -> ok = cowboy:stop_listener(Name).

%%% ------------------------------------------------------------------ helpers

start_apps() ->
    {ok, Started} = application:ensure_all_started([cowboy, inets, ssl]),
    Started.

stop_apps(_Started) ->
    ok.

get(App, Path, Headers) ->
    {Status, Body} = raw(App, Path, Headers),
    {Status, json:decode(Body)}.

raw({_Name, Port}, Path, Headers) ->
    Url = "http://127.0.0.1:" ++ integer_to_list(Port) ++ Path,
    {ok, {{_, Status, _}, _, Body}} =
        httpc:request(get, {Url, Headers}, [], [{body_format, binary}]),
    {Status, Body}.

%% eunit runs each test in its own process, so a plain collector process is
%% enough and needs no cleanup beyond the test's own lifetime.
collector() ->
    spawn(fun() -> collect([]) end).

collect(Seen) ->
    receive
        {seen, From} ->
            From ! {seen, Seen},
            collect(Seen);
        Message ->
            collect(Seen ++ [Message])
    end.

sink(Pid) ->
    fun(Message) -> Pid ! Message end.

seen(Pid) ->
    Pid ! {seen, self()},
    receive
        {seen, Messages} -> Messages
    after 5000 -> erlang:error(timeout)
    end.

%% What the handler echoes of the answer a corpus case let through. An answer
%% without `is_vpn' has none in the result, which the handler echoes as null: the
%% handler still gets the answer, never an error.
attached(#{<<"bogon">> := _}, Ip) ->
    #{<<"attached">> => true, <<"ip">> => Ip, <<"is_bogon">> => true, <<"is_vpn">> => false,
      <<"error">> => null};
attached(#{<<"body">> := Body}, Ip) ->
    #{<<"attached">> => true, <<"ip">> => Ip, <<"is_vpn">> => maps:get(<<"is_vpn">>, Body, null),
      <<"error">> => null}.

fixture(#{<<"bogon">> := Ip}) ->
    %% Answered locally, so the stub is never asked and the synthesized shape is
    %% what gets pinned rather than a fixture's idea of it.
    {Ip, #{}};
fixture(#{<<"body">> := Body}) ->
    {maps:get(<<"ip">>, Body), Body}.

corpus(Section) ->
    {ok, Raw} = file:read_file(testdata_path()),
    maps:get(Section, maps:get(<<"middleware">>, json:decode(Raw))).

%% rebar3 runs from the project root, but a bare eunit run from anywhere else
%% would not, so fall back to walking up from the built application.
testdata_path() ->
    case filelib:is_regular("testdata/testdata.json") of
        true ->
            "testdata/testdata.json";
        false ->
            filename:join([code:lib_dir(vpndetection_cowboy), "..", "..", "..", "..",
                           "testdata", "testdata.json"])
    end.
