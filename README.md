# [<img src="https://s3.vpndetection.io/vpndetection-public/brand/mark.svg" alt="VPNDetection" height="28"/>](https://vpndetection.io/?utm_source=readme&utm_medium=referral&utm_campaign=sdk-erlang-cowboy) VPNDetection Cowboy Middleware

[![Hex.pm](https://img.shields.io/hexpm/v/vpndetection_cowboy.svg)](https://hex.pm/packages/vpndetection_cowboy)
[![HexDocs](https://img.shields.io/badge/hex-docs-blue.svg)](https://hexdocs.pm/vpndetection_cowboy)
[![license](https://img.shields.io/github/license/vpndetection-io/sdk-erlang-cowboy.svg)](LICENSE)

Cowboy middleware, for Erlang and for Elixir's Plug.Cowboy, that looks each visitor up for a VPN, Tor or a proxy before your handler runs. It gets its answers from the [VPNDetection](https://vpndetection.io/?utm_source=readme&utm_medium=referral&utm_campaign=sdk-erlang-cowboy) API, puts them on the request, and refuses nobody until you say whom.

## Getting Started

```erlang
%% rebar.config
{deps, [cowboy, {vpndetection_cowboy, "~> 3.0"}]}.

%% your .app.src
{applications, [kernel, stdlib, cowboy, vpndetection_cowboy]}
```

**Don't skip the second line.** It makes no difference in a shell, but a release built without it leaves the middleware out and dies as it starts, with `undef`. You need OTP 27 and Cowboy 2.13, or newer, and an API key in `VPNDETECTION_API_KEY`, which [is free](https://app.vpndetection.io/auth/signup?utm_source=readme&utm_medium=referral&utm_campaign=sdk-erlang-cowboy) and takes no card.

Say you run live auctions, and some sellers bid on their own lots from a second account to push the price up. On a VPN, the two look like strangers. So nobody bids over Tor here, and a bidder on a VPN has to put a card down first. Build the core once, when your application starts:

```erlang
start(_Type, _Args) ->
    {ok, Core} = vpndetection_cowboy:core(#{
        api_key => os:getenv("VPNDETECTION_API_KEY"),
        block_condition => #{is_tor => true}
    }),
    Dispatch = cowboy_router:compile([{'_', [{"/bids", bid_h, []}]}]),
    {ok, _} = cowboy:start_clear(auction, [{port, 8080}], #{
        env => #{dispatch => Dispatch, vpndetection => Core},
        middlewares => [cowboy_router, vpndetection_cowboy, cowboy_handler]
    }),
    auction_sup:start_link().
```

The handler decides about everyone else:

```erlang
-module(bid_h).
-export([init/2, decide/1]).

init(Req0, State) ->
    Body = case decide(vpndetection_cowboy:lookup(Req0)) of
        ask -> <<"{\"next\":\"card\"}">>;
        _ -> <<"{\"bid\":\"placed\"}">>
    end,
    Req = cowboy_req:reply(200, #{<<"content-type">> => <<"application/json">>}, Body, Req0),
    {ok, Req, State}.

decide(#{result := #{is_relay := true}}) -> allow;   % an office, or iCloud Private Relay
decide(#{result := #{is_vpn := true}}) -> ask;
decide(#{result := #{}}) -> allow;
decide(Unchecked) ->
    logger:warning("bid taken unchecked: ~p", [Unchecked]),
    record.
```

The last clause is for the visitor nobody could look up, when `result` is `undefined`. Without it, your bids crash on the day the quota runs out.

The place in the list matters. After `cowboy_router`, a request for a page that doesn't exist gets its 404 and costs no lookup. Before `cowboy_handler`, a refused bid never reaches your code. If you name the middleware and forget the `vpndetection` key in `env`, everyone gets in, with one warning in the log.

## Tell it who the visitor is

Cowboy knows who opened the connection and nothing more, and it has no setting for proxies you trust. That's fine with nothing in front. Behind nginx, every bidder is `127.0.0.1`, which is answered without a lookup and flags nobody. The log says so once: `resolved the client address as 127.0.0.1`. Choose the line for what you have, and add it to the core's options:

```erlang
%% One proxy of yours that adds to X-Forwarded-For, such as nginx. With two, xff(2)
ip_selector => vpndetection_selectors:xff(1)

%% Cloudflare, and no way around it
ip_selector => vpndetection_selectors:header(<<"CF-Connecting-IP">>)

%% A balancer that speaks the PROXY protocol (HAProxy's send-proxy, nginx's proxy_protocol on).
%% Put proxy_header => true beside env and middlewares
ip_selector => vpndetection_selectors:proxy_protocol([<<"10.0.0.0/8">>])
```

nginx adds the visitor to that header only if you tell it to, with `proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;`. `xff(1)` counts from the right, where your own proxy writes. `xff(0)` is the first entry, which is whatever the visitor typed, unless your edge throws the header away and writes it anew. The first two lines believe whoever connects, so nobody but the proxy may reach the port. The third believes only the balancers you list. Anything else can be a fun of your own that takes the request's headers, `fun(View) -> (maps:get(header, View))(<<"x-real-ip">>) end`.

With `xff(1)` in place you can play nginx on your own machine, and bid as somebody on Surfshark in Tokyo:

```bash
curl -H "X-Forwarded-For: 146.70.205.128" http://localhost:8080/bids
```

```json
{"next":"card"}
```

From `171.25.193.25`, a Tor node, the answer is a `403` with `{"error":"access denied"}`. [The visitor's address](https://docs.vpndetection.io/get-started/visitor-address?utm_source=readme&utm_medium=referral&utm_campaign=sdk-erlang-cowboy) has more kinds of proxy.

## Refuse before the handler runs

A `block_condition` is a piece of an answer. This one refuses Tor, and VPNs that show up in Japan or South Korea:

```erlang
block_condition => [
    #{is_tor => true},
    #{is_vpn => true, location => #{country => [<<"JP">>, <<"KR">>]}}
]
```

One map in the list is enough for a refusal, and inside a map everything has to hold. A list of values means any of them, and a number takes `gte`, `gt`, `lte` or `lt`. Write text as binaries, since `"JP"` is a list of two numbers to Erlang. A condition can come from a config file too, since what `json:decode/1` gives you works as it is.

It can't say "unless". A `false` is ignored, so a rule about servers with `is_relay => false` in it still refuses the iPhones behind a relay. Decide that in the handler, as `decide/1` does. A condition with nothing else in it, like `#{is_vpn => false}`, would refuse the whole world, so `core/1` returns an error and your application doesn't start. And when your [plan](https://vpndetection.io/pricing?utm_source=readme&utm_medium=referral&utm_campaign=sdk-erlang-cowboy) doesn't answer a field, nobody ever matches it. You get one warning. With `on_missing_field => error` it's a `500` instead, where the visitor reads `internal error` and your log names the field, so keep that for a test server. [What a condition can say](https://docs.vpndetection.io/get-started/web-apps?utm_source=readme&utm_medium=referral&utm_campaign=sdk-erlang-cowboy#what-a-block-condition-can-say) has more of them.

For words of your own, reply from `on_blocked`:

```erlang
on_blocked => fun(Req, _Found) ->
    cowboy_req:reply(403, #{}, <<"We don't take bids over Tor.">>, Req)
end
```

## Look up bids, and leave pictures alone

A middleware runs for every route of its listener. `skip` picks the requests that need no lookup. Name those, and look up everything else, since the router takes `/bids/` to your bid handler too, and a `skip` that asks whether the path is `/bids` would wave it through:

```erlang
skip => fun(Req) -> lists:member(cowboy_req:path(Req), [<<"/healthz">>, <<"/logo.png">>]) end
```

In a skipped request, `vpndetection_cowboy:lookup/1` is `undefined`.

## Decide once for a WebSocket

The upgrade is a request like any other, so the check runs then, once, however long the socket stays open. The callbacks after it never see the request. Hand them the decision as their state:

```erlang
init(Req, _State) ->
    {cowboy_websocket, Req, bid_h:decide(vpndetection_cowboy:lookup(Req))}.

websocket_handle({text, _Bid}, ask) -> {[{text, <<"card first">>}], ask};
websocket_handle({text, Bid}, Decision) -> {[{text, place(Bid)}], Decision};
websocket_handle(_PingOrBinary, Decision) -> {[], Decision}.

websocket_info(_Message, Decision) -> {[], Decision}.
```

## Use it from Elixir

Plug.Cowboy passes `protocol_options` on to Cowboy. An `env` in there takes the place of its own, routes included, so give the routes back. Without them every request is a `500`:

```elixir
{:ok, core} =
  :vpndetection_cowboy.core(%{
    api_key: System.fetch_env!("VPNDETECTION_API_KEY"),
    block_condition: %{is_tor: true}
  })

routes = [{:_, [{:_, Plug.Cowboy.Handler, {Auction, Auction.init([])}}]}]

children = [
  {Plug.Cowboy,
   scheme: :http,
   plug: Auction,
   options: [
     port: 4000,
     protocol_options: [
       env: %{dispatch: :cowboy_router.compile(routes), vpndetection: core},
       middlewares: [:cowboy_router, :vpndetection_cowboy, :cowboy_handler]
     ]
   ]}
]
```

`Auction` is your plug, and this goes in your application's `start/2`. Inside the plug, the answer is on Cowboy's request:

```elixir
{_adapter, req} = conn.adapter

case :vpndetection_cowboy.lookup(req) do
  %{result: %{is_relay: true}} -> place(conn)
  %{result: %{is_vpn: true}} -> ask_for_card(conn)
  _ -> place(conn)
end
```

A new Phoenix project runs on Bandit, which isn't Cowboy. There, call [the library](https://docs.vpndetection.io/sdks/erlang?utm_source=readme&utm_medium=referral&utm_campaign=sdk-erlang-cowboy) from a plug of your own.

## Refuse servers, and still be found in a search

Say scripts copy your listings, and you want servers kept out. Googlebot runs on servers too, and so do many of the relays that iPhones go through. A condition on `is_hosting` would refuse them all, so write that rule in the handler, with both of them above it:

```erlang
decide(#{result := #{is_relay := true}}) -> allow;
decide(#{result := #{user_agent := #{verdict := <<"verified">>}}}) -> allow;
decide(#{result := #{is_vpn := true}}) -> ask;
decide(#{result := #{is_hosting := true}}) -> refuse;
```

The clauses for everybody else stay underneath. `refuse` is a new decision, so give it a clause wherever one is acted on, or the bid is placed all the same. In `init/2`:

```erlang
init(Req0, State) ->
    {Status, Body} = case decide(vpndetection_cowboy:lookup(Req0)) of
        refuse -> {403, <<"{\"error\":\"access denied\"}">>};
        ask -> {200, <<"{\"next\":\"card\"}">>};
        _ -> {200, <<"{\"bid\":\"placed\"}">>}
    end,
    Req = cowboy_req:reply(Status, #{<<"content-type">> => <<"application/json">>}, Body, Req0),
    {ok, Req, State}.
```

A socket needs `websocket_handle({text, _Bid}, refuse)` above its other clauses in the same way.

The second clause needs `allow_bots => true` in the core's options, and a plan that answers `user_agent`. A request that calls itself a crawler is then looked up along with its `User-Agent`, and the answer says whether the crawler's owner vouches for the address. One address can try four names an hour. After the fourth, or where the crawler's name sits past the header's first 1,024 bytes, the lookup goes without it and is marked `agent_withheld => true`, so a missing verdict there says nothing about your plan.

A crawler that proves itself also gets past your `block_condition`, whatever that says. To refuse the ones who only borrow a name, make the condition `#{user_agent => #{verdict => <<"spoofed">>}}`.

## When no answer comes

The bid goes through. `result` is `undefined`, `error` is a map whose `kind` says why, and no condition is tried, so Tor gets in too. The log hears of it: a used-up quota or a refused key as an error, and a network failure, a server fault or a rate limit as a warning, each once a minute at most. `decide/1` writes a line for every bid it takes unchecked. If your log fills up with `unauthorized`, replace the key, since until then you're checking nobody.

`fail_closed => true` refuses instead, for a listener where that's the lesser harm. It won't lock you out of your own machine, since a private address always gets an answer. [Which moments call for it](https://docs.vpndetection.io/get-started/production?utm_source=readme&utm_medium=referral&utm_campaign=sdk-erlang-cowboy).

## What a visitor waits for

An address is looked up once an hour. The visitor waits for that lookup, 2.5 seconds at most, and there's no second try. The core remembers the last 10,000 addresses in a process of its own, which ends with the process that called `core/1`. Your application's `start/2` is a good place for it, and a remote shell is not. If the log says `the result cache has stopped`, that's what happened. When a busy site's lookups add up, [compare that with a file](https://docs.vpndetection.io/get-started/api-or-database?utm_source=readme&utm_medium=referral&utm_campaign=sdk-erlang-cowboy) of your own.

## Options

| Option | What it does | Default |
| --- | --- | --- |
| `api_key` | the key for the lookups | |
| `client` | a `vpndetection` client you already have, with its cache, its `timeout_ms` and its `retries` | one of its own |
| `ip_selector` | finds the visitor's address | `cowboy_req:peer/1` |
| `block_condition` | refuses whoever matches | nobody |
| `on_blocked` | writes the refusal, and must reply | `403` and a line of JSON |
| `skip` | leaves a request alone | looks at all of them |
| `allow_bots` | lets proven crawlers past the condition | `false` |
| `fail_closed` | refuses when there is no answer | `false` |
| `on_missing_field` | `warn`, `error` or `ignore` a field your plan lacks | `warn` |
| `timeout_ms`, `retries` | how long to wait and how often to try again | `2500`, `0` |
| `on_warn` | where warnings go | `logger:warning/1` |

A client of your own waits 30 seconds and tries twice more, unless you build it with something shorter. Misspell an option and the log suggests the right one, but the core starts without it, so read the log after a change.

## A field that isn't in the answer

Your plan doesn't include it, and that is no judgment of the visitor. `maps:get(is_hosting, Result, not_asked)` tells it apart from a `false`, and [plans and fields](https://docs.vpndetection.io/get-started/plans-and-fields?utm_source=readme&utm_medium=referral&utm_campaign=sdk-erlang-cowboy#a-missing-field-is-not-false) shows which rule needs which plan.

## Other Libraries

There are official VPNDetection client libraries available for many languages including PHP, Python, Go, Java, Ruby, and many popular frameworks such as Django, Rails, and Laravel. See our GitHub at https://github.com/vpndetection-io for more.

## About VPNDetection

VPN Detection API: Accurate anonymity detection identifying VPNs, residential proxies, hosting servers, Tor nodes, CDNs, relays and more.

[<picture><source media="(prefers-color-scheme: dark)" srcset="https://s3.vpndetection.io/vpndetection-public/brand/logo-dark.svg"><img src="https://s3.vpndetection.io/vpndetection-public/brand/logo.svg" alt="VPNDetection" height="40"/></picture>](https://vpndetection.io/?utm_source=readme&utm_medium=referral&utm_campaign=sdk-erlang-cowboy)

## License

This project is licensed under the [MIT License](LICENSE).
