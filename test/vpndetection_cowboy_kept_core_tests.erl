%% A core is built once and kept in the listener's env, so a release upgrade loads new
%% versions of the modules under it. A fun made in a module dies with the second such
%% load unless it names an exported function, and each request then raised `badfun'.
-module(vpndetection_cowboy_kept_core_tests).

-include_lib("eunit/include/eunit.hrl").

-export([init/2]).

-define(VPN_IP, "45.83.91.1").

a_listener_kept_across_two_hot_loads_still_judges_requests_test_() ->
    {timeout, 60, fun() ->
        {ok, _} = application:ensure_all_started(cowboy),
        {ok, _} = application:ensure_all_started(inets),
        Client = vpndetection:new(#{http => fun vpn/1, cache => false}),
        {ok, Core} = vpndetection_cowboy:core(#{client => Client, block_condition => #{is_vpn => true},
                                                ip_selector => vpndetection_selectors:header("x-real-ip")}),
        Dispatch = cowboy_router:compile([{'_', [{"/", ?MODULE, []}]}]),
        {ok, _} = cowboy:start_clear(?MODULE, [{port, 0}], #{
            env => #{dispatch => Dispatch, vpndetection => Core},
            middlewares => [cowboy_router, vpndetection_cowboy, cowboy_handler]
        }),
        Loaded = [vpndetection_upgrade:load_changed(Module)
                  || Module <- [vpndetection, vpndetection_middleware, vpndetection_selectors,
                                vpndetection_cowboy]]
            ++ [vpndetection_upgrade:load_unchanged(vpndetection_selector_funs)
                || code:which(vpndetection_selector_funs) =/= non_existing],
        try
            Url = "http://127.0.0.1:" ++ integer_to_list(ranch:get_port(?MODULE)) ++ "/",
            ?assertEqual({403, <<"{\"error\":\"access denied\"}">>}, get(Url, [{"x-real-ip", ?VPN_IP}])),
            %% The socket peer is loopback, which is answered locally and passes.
            ?assertEqual({200, <<"hello">>}, get(Url, []))
        after
            [vpndetection_upgrade:restore(Original) || Original <- Loaded],
            ok = cowboy:stop_listener(?MODULE)
        end
    end}.

init(Req, State) ->
    {ok, cowboy_req:reply(200, #{}, <<"hello">>, Req), State}.

vpn(_Request) ->
    {ok, #{status => 200, headers => [], body => <<"{\"ip\":\"" ?VPN_IP "\",\"is_vpn\":true}">>}}.

get(Url, Headers) ->
    {ok, {{_, Status, _}, _, Body}} = httpc:request(get, {Url, Headers}, [], [{body_format, binary}]),
    {Status, Body}.
