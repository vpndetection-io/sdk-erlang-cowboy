%% `allow_bots' from a PUBLIC peer, through the middleware callback with the peer set
%% where Cowboy sets it: at most four crawler agents are sent for one address an
%% hour, the fifth arrives bare, and that request passes as a crawler only where the
%% answer's `bot.verified' is true. A request that sent no agent has no `user_agent'
%% verdict to lack, so no plan gap is reported for it. The API stands on a real
%% socket, and the client's cache is off, or a known agent's repeat never reaches it.
-module(vpndetection_cowboy_allow_bots_bound_tests).

-include_lib("eunit/include/eunit.hrl").

-export([init/2]).

agent(N) ->
    <<"Mozilla/5.0 (compatible; Googlebot/2.1; +http://www.google.com/bot.html) n", (integer_to_binary(N))/binary>>.

-define(BROWSER, <<"Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 Chrome/120.0 Safari/537.36">>).

five_agents_from_one_address_send_four_and_the_fifth_passes_only_on_bot_verified_test_() ->
    {setup, fun start_apps/0, fun stop_apps/1, [
        {"bot.verified false: the fifth is refused", fun() ->
            Api = api(#{bot => false, verdicts => true}),
            Core = core(Api, #{block_condition => #{is_vpn => true}}),
            Outcomes = [visit(Core, {66, 249, 66, 1}, agent(N)) || N <- lists:seq(1, 5)],
            ?assertEqual([passed, passed, passed, passed, refused], Outcomes),
            ?assertEqual([agent(1), agent(2), agent(3), agent(4), none], agents(Api)),
            %% A known agent is sent again, whatever the bound.
            ?assertEqual(passed, visit(Core, {66, 249, 66, 1}, agent(1))),
            ?assertEqual(agent(1), lists:last(agents(Api))),
            %% Another address has its own four.
            Other = [visit(Core, {66, 249, 66, 2}, agent(N)) || N <- lists:seq(1, 5)],
            ?assertEqual([passed, passed, passed, passed, refused], Other),
            ?assertEqual([agent(1), agent(2), agent(3), agent(4), none], lists:nthtail(6, agents(Api))),
            close(Core, Api)
        end},
        {"bot.verified true: the fifth passes", fun() ->
            Api = api(#{bot => true, verdicts => true}),
            Core = core(Api, #{block_condition => #{is_vpn => true}}),
            Outcomes = [visit(Core, {66, 249, 66, 1}, agent(N)) || N <- lists:seq(1, 5)],
            ?assertEqual([passed, passed, passed, passed, passed], Outcomes),
            ?assertEqual([agent(1), agent(2), agent(3), agent(4), none], agents(Api)),
            close(Core, Api)
        end}
    ]}.

a_request_that_sent_no_agent_reports_no_user_agent_gap_test_() ->
    {setup, fun start_apps/0, fun stop_apps/1, fun() ->
        %% The answer carries no verdict, as a plan without one answers it.
        Api = api(#{bot => false, verdicts => false}),
        Warnings = collector(),
        Condition = #{user_agent => #{verdict => <<"spoofed">>}},
        Core = core(Api, #{block_condition => Condition, on_missing_field => warn,
                           on_warn => fun(Message) -> Warnings ! {warned, Message} end}),
        Gaps = fun() -> [W || {warned, W} <- seen(Warnings), binary:match(W, <<"user_agent">>) =/= nomatch] end,
        ?assertEqual(passed, visit(Core, {66, 249, 66, 1}, none)),
        ?assertEqual(passed, visit(Core, {66, 249, 66, 1}, ?BROWSER)),
        ?assertEqual([], Gaps()),
        %% A crawler's agent was sent and the answer has no verdict for it: that one is a gap.
        _ = visit(Core, {66, 249, 66, 1}, agent(1)),
        ?assertNotEqual([], Gaps()),
        close(Core, Api)
    end}.

%%% ------------------------------------------------------------------ helpers

%% The core, as the README builds it with `allow_bots', over a client with no cache.
core(Api, Options) ->
    Client = vpndetection:new(#{base_url => base_url(Api), api_key => <<"k">>, cache => false, retries => 0}),
    {ok, Configured} = vpndetection_cowboy:core(maps:merge(#{
        client => Client,
        allow_bots => true,
        on_blocked => fun(Req, _Found) -> Req#{refused => true} end,
        on_warn => fun(_Message) -> ok end
    }, Options)),
    Configured.

visit(Configured, Peer, Agent) ->
    Headers = case Agent of none -> #{}; _ -> #{<<"user-agent">> => Agent} end,
    Req = #{peer => {Peer, 40000}, headers => Headers},
    case vpndetection_cowboy:execute(Req, #{vpndetection => Configured}) of
        {ok, _Enriched, _Env} -> passed;
        {stop, #{refused := true}} -> refused
    end.

close(#{core := Core}, Api) ->
    vpndetection_middleware:close(Core),
    stop(Api).

%% What the API answers: every address a VPN, with a verdict of `verified' for any
%% agent when `verdicts' is true, and `bot.verified' as set for a lookup with none.
api(State) ->
    Asked = collector(),
    Name = {bound_api, make_ref()},
    Dispatch = cowboy_router:compile([{'_', [{"/[...]", ?MODULE, State#{asked => Asked}}]}]),
    {ok, _} = cowboy:start_clear(Name, [{port, 0}], #{env => #{dispatch => Dispatch}}),
    {Name, ranch:get_port(Name), Asked}.

init(Req, #{asked := Asked, bot := Bot, verdicts := Verdicts} = State) ->
    Address = iolist_to_binary(lists:join($/, cowboy_req:path_info(Req))),
    Agent = proplists:get_value(<<"user_agent">>, cowboy_req:parse_qs(Req), none),
    Asked ! {agent, Agent},
    Base = #{<<"ip">> => Address, <<"is_vpn">> => true},
    Answer = case {Agent, Verdicts} of
        {none, _} -> Base#{<<"bot">> => #{<<"verified">> => Bot}};
        {_, true} -> Base#{<<"user_agent">> => #{<<"agent">> => <<"Googlebot">>, <<"kind">> => <<"bot">>,
                                                 <<"verdict">> => <<"verified">>}};
        {_, false} -> Base
    end,
    {ok, cowboy_req:reply(200, #{<<"content-type">> => <<"application/json">>}, json:encode(Answer), Req), State}.

agents({_Name, _Port, Asked}) ->
    [A || {agent, A} <- seen(Asked)].

base_url({_Name, Port, _Asked}) ->
    iolist_to_binary(["http://127.0.0.1:", integer_to_list(Port)]).

stop({Name, _Port, _Asked}) ->
    ok = cowboy:stop_listener(Name).

start_apps() ->
    {ok, Started} = application:ensure_all_started([cowboy, inets, ssl]),
    Started.

stop_apps(_Started) ->
    ok.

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

seen(Pid) ->
    Pid ! {seen, self()},
    receive
        {seen, Messages} -> Messages
    after 5000 -> erlang:error(timeout)
    end.
