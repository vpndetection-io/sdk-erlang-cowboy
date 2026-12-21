# [<img src="https://s3.vpndetection.io/vpndetection-public/brand/mark.svg" alt="VPNDetection" height="28"/>](https://vpndetection.io/?utm_source=readme&utm_medium=referral&utm_campaign=sdk-erlang-cowboy) VPNDetection Cowboy Middleware

[![Hex.pm](https://img.shields.io/hexpm/v/vpndetection_cowboy.svg)](https://hex.pm/packages/vpndetection_cowboy)
[![HexDocs](https://img.shields.io/badge/hex-docs-blue.svg)](https://hexdocs.pm/vpndetection_cowboy)
[![license](https://img.shields.io/github/license/vpndetection-io/sdk-erlang-cowboy.svg)](LICENSE)

The official [Cowboy](https://github.com/ninenines/cowboy) middleware for the [VPNDetection](https://vpndetection.io/?utm_source=readme&utm_medium=referral&utm_campaign=sdk-erlang-cowboy) API: it checks each visitor's IP for VPN, Tor and proxy use, and can block them with a 403.

It classifies the visitor behind each request as VPN, residential proxy, Tor, hosting, CDN or relay, and puts the answer on the request. Blocking is opt-in.

Elixir's `Plug.Cowboy` runs the same middleware chain, so this works there too through `protocol_options`.

## Getting Started

```erlang
{deps, [{vpndetection_cowboy, "~> 3.0"}]}.
```

In a release, also name both in your `.app.src`, or the release boots without them and the first request fails with `undef`:

```erlang
{applications, [kernel, stdlib, cowboy, vpndetection_cowboy]}
```

Requires OTP 27 or newer, and Cowboy 2.13 or newer.

**Start with a free API key**, no card needed: create one in the [console](https://app.vpndetection.io/?utm_source=readme&utm_medium=referral&utm_campaign=sdk-erlang-cowboy). A free key returns the core fields on its organization's quota, with VPN, Tor and relay detection; past the quota each lookup fails until the quota resets, and the request is let through ([below](#a-spent-quota-is-a-failed-lookup)). A paid plan answers more fields, each plan its own set ([pricing](https://vpndetection.io/pricing?utm_source=readme&utm_medium=referral&utm_campaign=sdk-erlang-cowboy)), adding `is_bot` (whether an automated client such as a search engine's crawler uses the address), the AS's `type`, the hosting, CDN and proxy flags, the provider behind each flag, and `bot`, whose bot it is and whether its operator vouches for the address. A field your plan does not answer is absent from the answer.

Build the core once, at startup, and name this module in the chain:

```erlang
{ok, Core} = vpndetection_cowboy:core(#{api_key => os:getenv("VPNDETECTION_API_KEY")}),
Dispatch = cowboy_router:compile([{'_', [{"/", my_handler, []}]}]),
{ok, _} = cowboy:start_clear(http, [{port, 8080}], #{
    env => #{dispatch => Dispatch, vpndetection => Core},
    middlewares => [cowboy_router, vpndetection_cowboy, cowboy_handler]
}).
```

**After `cowboy_router`**, so a request no route matches gets its 404 from the router without costing a lookup, and a `skip` can read the `bindings` and `path_info` the router set; **before `cowboy_handler`**, so a blocked request never reaches one.

The core owns the HTTP client and the answer cache, so build it once. One per request would mean neither ever helps.

Your handler reads what it found:

```erlang
init(Req, State) ->
    Body = case vpndetection_cowboy:lookup(Req) of
        #{result := #{is_vpn := true}} -> <<"Hello, VPN user">>;
        _ -> <<"Hello">>
    end,
    {ok, cowboy_req:reply(200, #{}, Body, Req), State}.
```

By default nothing is blocked. Every request carries a lookup and your own code decides what to do with it, since whether a VPN visitor is a problem depends on what they're doing.

## Blocking

Set a `block_condition` and a matching request is answered with `403` and never reaches your handlers.

```erlang
vpndetection_cowboy:core(#{api_key => Key, block_condition => #{is_vpn => true}}).
```

A condition is written in the shape of a result, keyed by the same names the API uses, and only the members you name are considered. That lets it reach the evidence, not just the flags:

```erlang
%% one provider
#{is_vpn => true, vpn => #{provider => <<"nordvpn">>}}

%% a numeric threshold
#{resproxy => #{hits => #{gte => 5}}}

%% any of these
#{vpn => #{confidence => [<<"high">>, <<"medium">>]}}

%% an ISP proxy: a proxy server in a datacenter, on address space an internet service provider registers or announces
#{is_ispproxy => true, ispproxy => #{confidence => <<"high">>}}

%% a list is OR
[#{is_tor => true}, #{is_resproxy => true}]
```

Values are matched by equality, strings without regard to case. A list means any-of. A map of `gte`/`gt`/`lte`/`lt` bounds a number and combines into a range; every bound you give must hold. Members set to `false`, `null` or `undefined` are ignored, so a condition states the signals you act on; one that constrains nothing would match every request, and is refused when the core is built rather than silently blocking all your traffic.

Atom and binary keys both work, so a condition can come straight out of `json:decode/1` on your app's config file:

```erlang
{ok, Raw} = file:read_file("policy.json"),
vpndetection_cowboy:core(#{api_key => Key, block_condition => json:decode(Raw)}).
```

**Write strings as binaries.** An Erlang string is a list of codepoints, so `"nordvpn"` and an any-of of those numbers are the same term. A bare string is accepted anyway, but binaries have no such ambiguity and are what `json:decode/1` produces.

Replace the refusal with `on_blocked`, which must reply:

```erlang
on_blocked => fun(Req, _Found) ->
    cowboy_req:reply(403, #{}, <<"VPN not allowed">>, Req)
end
```

## Letting verified crawlers through

Set `allow_bots => true` and the middleware sends each request's own `User-Agent` with its lookup when it names a crawler, and a request whose answer says its agent is `verified` (the agent's operator, such as Google for Googlebot, vouches for the address) is never refused, whatever your `block_condition` matches. The answer is still attached, with its `user_agent` verdict:

```erlang
vpndetection_cowboy:core(#{api_key => Key, allow_bots => true,
                           block_condition => #{is_hosting => true}}).
```

```erlang
case vpndetection_cowboy:lookup(Req) of
    #{result := #{user_agent := #{agent := Agent, verdict := <<"verified">>}}} -> {crawler, Agent};
    _ -> visitor
end
```

Any other agent, or none, is not sent, since its verdict could only be `not_bot`. One address is looked up with at most four crawler agents an hour: past those its lookup sends none, and a request passes as a crawler only where the answer's `bot.verified` is true. A condition can name the verdict, such as `#{user_agent => #{verdict => <<"spoofed">>}}` to refuse a crawler that is not what it claims; it can match only with `allow_bots` on. Not every plan answers the verdict ([pricing](https://vpndetection.io/pricing?utm_source=readme&utm_medium=referral&utm_campaign=sdk-erlang-cowboy)): when an agent was sent and the answer carries no `user_agent`, nothing is let through and the middleware warns once, as `on_missing_field` says. A free key's answer carries no verdict, so it gets no bot pass. Off by default, so the cache holds one answer per address rather than one per agent.

## Where the client address comes from

Get this setting right, or none of the above works.

By default the middleware uses `cowboy_req:peer/1`. **Cowboy has no trusted-proxy setting**, so that is the socket peer and nothing else. If your app sits behind nginx, a load balancer, or a CDN, every visitor arrives wearing your proxy's address, and that is the address that gets checked: VPN visitors pass unnoticed, and if it is a hosting address, a hosting rule blocks everyone. nginx on the same machine is `127.0.0.1` and a load balancer usually has a private address, which the middleware answers locally without a lookup, flagging nobody and logging a warning.

For an edge that writes the address into its own header, name the header:

```erlang
ip_selector => vpndetection_selectors:header(<<"CF-Connecting-IP">>)   % or True-Client-IP
```

That header is read from every connection, whatever your proxy settings, so name it only when your edge is the one way in: let only its published address ranges reach the app, or have your own proxy drop the header from every other connection. Otherwise a visitor who reaches the app directly picks the address that gets looked up.

`vpndetection_selectors:xff(0)` reads the left-most `X-Forwarded-For` entry. The left-most entry is whatever the caller sent, since proxies append to that header, so trust it only when an edge you control overwrites it. If you know how many proxies sit in front, count from the right instead: `xff(1)` is the address your nearest proxy saw.

Behind a balancer that speaks the PROXY protocol (nginx's stream module with `proxy_protocol on`, HAProxy's `send-proxy`), start the listener with `proxy_header => true` and read the source address the header carries. Cowboy reads any connection's header that way, so the selector believes it only from the balancers you list, as addresses or CIDR blocks, and answers the socket peer for anyone else:

```erlang
{ok, _} = cowboy:start_clear(http, [{port, 8080}], #{
    proxy_header => true,
    env => #{dispatch => Dispatch, vpndetection => Core},
    middlewares => [cowboy_router, vpndetection_cowboy, cowboy_handler]
}),
```

and build the core with the selector:

```erlang
ip_selector => vpndetection_selectors:proxy_protocol([<<"10.0.0.0/8">>])
```

A balancer's own health check sends a header with no source, and is checked as the balancer. Cowboy's own guide says to enable `proxy_header` only on a listener that nothing but your balancers can reach.

Anything else, pass your own fun. It receives a view of the request and returns an address:

```erlang
ip_selector => fun(View) -> (maps:get(header, View))(<<"x-real-ip">>) end
```

If the address resolves to a private one, the middleware says so once through `on_warn`, which defaults to `logger:warning/1`. That is expected on localhost and is the signal to fix your configuration anywhere else.

An option the middleware does not read is warned of the same way when the core is built, naming the nearest one (`block_conditon` for `block_condition`, `on_blocekd` for `on_blocked`). It does nothing, and the core still builds.

## When a lookup fails

The request is let through, and the reason is on the lookup's `error` key. Our outage should not become yours, so a network failure, an exhausted quota or a rejected key all fail open.

```erlang
case vpndetection_cowboy:lookup(Req) of
    #{error := #{kind := Kind}} when Kind =/= undefined ->
        logger:warning("vpndetection unavailable: ~p", [Kind]);
    _ ->
        ok
end
```

Set `fail_closed => true` to block instead. Private addresses are answered locally and never fail, so this will not lock you out in development.

### A spent quota is a failed lookup

A key past its organization's quota is refused with a 429, which the `vpndetection` library raises as `quota_exceeded` and never retries: it lasts until the quota resets. A paid key with overage off, or past its overage cap, is refused the same way. The middleware treats that as a failed lookup: the visitor is let through with no answer attached, `error` is `quota_exceeded`, no condition is evaluated, and `fail_closed => true` refuses the request as it does any failed lookup. The middleware logs it at error level, naming `quota_exceeded`, at most once a minute per core, so a site that fails open still hears of it. If an answer ever carries `cap_reached` true, the library raises it as `quota_exceeded` too, and it is logged the same way (its `result` is not carried). Wait for the quota to reset, or raise the quota or overage cap in Billing, to have answers again.

## Cost and latency

Answers are cached per core for an hour, so a returning visitor costs nothing, and private addresses never leave the process. A cache miss is one request to our API, bounded at 2500 ms by default and not retried: on a request path, failing open fast beats holding a visitor while we retry. Both are adjustable, and so is the cache, through a client you build yourself and pass as `client`.

Skip what you do not care about:

```erlang
skip => fun(Req) -> cowboy_req:path(Req) =:= <<"/healthz">> end
```

If you already hold a `vpndetection` client, pass it as `client` and the middleware will share it rather than building a second cache.

Beyond a few million distinct visitors a day, stop calling the API per request: [download the dataset](https://vpndetection.io/?utm_source=readme&utm_medium=referral&utm_campaign=sdk-erlang-cowboy#databases) and look addresses up locally instead.

## Absent is not false

A free key's answer leaves out `is_bot`, the AS's `type`, `is_hosting`, `is_cdn`, the five proxy flags (`is_ispproxy`, with its `ispproxy` detail, among them) and `bot`, and of the detail behind each flag it answers only Tor's and relay's. A member your plan does not include is ABSENT from the result map, which means "not in your plan" rather than "checked, and no", the AS's `type` and `is_vpn` included: a result never reads `false` or an empty binary for either, and a missing `is_vpn` is unknown, never clean. A block condition on a member the answer left out never matches, and the middleware reports it as a missing member, as `on_missing_field` says.

```erlang
maps:get(is_hosting, Result, false)        % when you only want the flag
maps:get(is_hosting, Result, undefined)    % when the difference matters
```

A `block_condition` naming a member your plan does not serve can never match, so the middleware warns once instead of failing silently. Set `on_missing_field => error` to make it an error, which this middleware answers with a `500`. A condition on `is_bot` or `asn.type` against a free key's answer is reported missing, by that path, and never matched.

## Other Libraries

There are official VPNDetection client libraries available for many languages including PHP, Python, Go, Java, Ruby, and many popular frameworks such as Django, Rails, and Laravel. See our GitHub at https://github.com/vpndetection-io for more.

## About VPNDetection

VPN Detection API: Accurate anonymity detection identifying VPNs, residential proxies, hosting servers, Tor nodes, CDNs, relays and more.

[<picture><source media="(prefers-color-scheme: dark)" srcset="https://s3.vpndetection.io/vpndetection-public/brand/logo-dark.svg"><img src="https://s3.vpndetection.io/vpndetection-public/brand/logo.svg" alt="VPNDetection" height="40"/></picture>](https://vpndetection.io/?utm_source=readme&utm_medium=referral&utm_campaign=sdk-erlang-cowboy)

## License

This project is licensed under the [MIT License](LICENSE).
