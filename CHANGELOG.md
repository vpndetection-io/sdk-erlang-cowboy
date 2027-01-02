# Changelog

What each release changed for you, newest first. Each line is a commit's summary, linked to its full description and diff. Releases before 2.0.4 are described by their release commits.

## 3.0.14 - 2027-01-02

### Features

- Require vpndetection 4.8.0 for block conditions and crawler checks ([`d66e789`](https://github.com/vpndetection-io/sdk-erlang-cowboy/commit/d66e789a7958b575e9e2017bb2c6529d1b9dd7c1))

## 3.0.13 - 2026-12-29

### Fixes

- Require vpndetection 4.7.2: visitor addresses with a port are checked ([`cbd4d67`](https://github.com/vpndetection-io/sdk-erlang-cowboy/commit/cbd4d67f04f7b1ccc4f9d4fbe5c8e3c754e9a3a5))

## 3.0.12 - 2026-12-28

### Fixes

- Require vpndetection 4.7.1: clients built at once no longer wait on each other ([`da6b4cf`](https://github.com/vpndetection-io/sdk-erlang-cowboy/commit/da6b4cfbb246de2cf4abb1bc916b78eaccb81c6b))

## 3.0.11 - 2026-12-28

### Features

- Require vpndetection 4.7.0: proxy match, five more crawlers, base URL fixes ([`99f00f2`](https://github.com/vpndetection-io/sdk-erlang-cowboy/commit/99f00f2cd9d3d7177faca99c5fd25168f96570e2))

## 3.0.10 - 2026-12-27

### Features

- Middleware: recognize 4 more crawlers ([`9d527ec`](https://github.com/vpndetection-io/sdk-erlang-cowboy/commit/9d527ec82e94144841ed5e700be1f958b58ecb6f))

### Fixes

- Require vpndetection 4.6.1: a wrong base URL is logged, logins stay private ([`37a57cb`](https://github.com/vpndetection-io/sdk-erlang-cowboy/commit/37a57cbfc6eb30e2f2dc76ed0c3d7de603ef8c20))

## 3.0.9 - 2026-12-26

### Features

- Require vpndetection 4.6.0: agent_withheld, and no key in inets errors ([`0316513`](https://github.com/vpndetection-io/sdk-erlang-cowboy/commit/0316513129db7a11e8291b7847c96687034d5a74))
- Middleware: recognize 8 more crawlers ([`18a787e`](https://github.com/vpndetection-io/sdk-erlang-cowboy/commit/18a787e1472c30e59a6e628dde7709b6d1c67b51))

## 3.0.8 - 2026-12-25

### Features

- Require vpndetection 4.5.0: lookup refuses text that is no address ([`8f0fb5f`](https://github.com/vpndetection-io/sdk-erlang-cowboy/commit/8f0fb5fde6dd7d720318896e122d5b085bc6097c))

### Fixes

- Keep a listener working across hot code upgrades ([`bb25f71`](https://github.com/vpndetection-io/sdk-erlang-cowboy/commit/bb25f71e2ed36d239446f6634933234f2f46127d))
- Refuse options that are no map without printing them ([`966940a`](https://github.com/vpndetection-io/sdk-erlang-cowboy/commit/966940a1a1757cc5addd2b9a0b615114e036f483))

## 3.0.7 - 2026-12-24

### Features

- Require vpndetection 4.4.0: failed lookups are logged, the key stays hidden ([`e71260a`](https://github.com/vpndetection-io/sdk-erlang-cowboy/commit/e71260a2f9188c67eb68a3383a6cc7632c1fe465))

### Fixes

- Answer a missing member with internal error, and log which it was ([`1d8085a`](https://github.com/vpndetection-io/sdk-erlang-cowboy/commit/1d8085abcd9f6f758d6767df87a2004befa679f7))

## 3.0.6 - 2026-12-22

### Fixes

- Require vpndetection 4.3.3: a lookup never waits for another visitor's, and any header byte is served ([`99e6bba`](https://github.com/vpndetection-io/sdk-erlang-cowboy/commit/99e6bbaf10bec37c342a7bde8d8f48088bd93d88))
- A chain with no core in the protocol env says so once ([`0f6c9b3`](https://github.com/vpndetection-io/sdk-erlang-cowboy/commit/0f6c9b336c4c4411c0791739eb8f3403f537be8f))

## 3.0.5 - 2026-12-22

### Fixes

- Require vpndetection 4.3.2: a zoned private address stays local, one warning ([`79e82cc`](https://github.com/vpndetection-io/sdk-erlang-cowboy/commit/79e82cc8259c66cbd7c68bcc52e757048079ab07))

## 3.0.4 - 2026-12-18

### Fixes

- Require vpndetection 4.3.1: an unset timeout_ms or retries is the default, a misspelled bound operator warns ([`d30e0fb`](https://github.com/vpndetection-io/sdk-erlang-cowboy/commit/d30e0fb75cb00d0aa9865f0bcce13e1d1c11ba0f))

## 3.0.3 - 2026-12-17

### Features

- Require vpndetection 4.3: refuse a bound with no number for a limit, and an ip_selector that cannot be called ([`608a9fc`](https://github.com/vpndetection-io/sdk-erlang-cowboy/commit/608a9fc2b3920d3b4dd493f5f02fe761616812ef))

### Fixes

- Middleware: refuse a skip or an on_blocked that cannot be called ([`b445b88`](https://github.com/vpndetection-io/sdk-erlang-cowboy/commit/b445b88c78720796205eaf0aca77080060cb7324))

## 3.0.2 - 2026-12-08

### Features

- Require vpndetection 4.2: warn of an option it does not read, naming the nearest one ([`d0ed386`](https://github.com/vpndetection-io/sdk-erlang-cowboy/commit/d0ed3865d629b78a4e0992d19cd2272b2f6c6859))

## 3.0.1 - 2026-12-05

### Features

- Require vpndetection 4.1: ISP Proxy IP, and a spent quota's 429 is logged ([`e9a33f7`](https://github.com/vpndetection-io/sdk-erlang-cowboy/commit/e9a33f761bd10678497252c0079a4bbd0137d2e7))

## 3.0.0 - 2026-11-29

### Breaking changes

- Require vpndetection 4.0: a capped lookup is a failed one, and is_vpn reads absent ([`773af20`](https://github.com/vpndetection-io/sdk-erlang-cowboy/commit/773af20c7fe0acc1bb768a83ad703a5a6e3cd610))

## 2.2.8 - 2026-11-29

### Features

- Require vpndetection 3.23.0: a free key's answer without is_vpn reads ([`66356b7`](https://github.com/vpndetection-io/sdk-erlang-cowboy/commit/66356b73f0ceb237427fb192b8fed0321dd63dcc))

## 2.2.7 - 2026-11-28

### Fixes

- Require vpndetection 3.22.1: a bogon's answer reports no missing member ([`a302dbc`](https://github.com/vpndetection-io/sdk-erlang-cowboy/commit/a302dbc3f9a5d894d0a3752561bb30b9c0cf99d7))

## 2.2.6 - 2026-11-27

### Features

- Require vpndetection 3.22.0: a keyless answer without the AS's type reads ([`055fd28`](https://github.com/vpndetection-io/sdk-erlang-cowboy/commit/055fd28401a1bb52b9d6ed5c84c25f3975237084))

## 2.2.5 - 2026-11-26

### Fixes

- Require vpndetection 3.21.1: a condition on the verdict is no plan gap for a request that sent no agent ([`fa74185`](https://github.com/vpndetection-io/sdk-erlang-cowboy/commit/fa7418581d1031a038aeabe8f1758a8330019782))

## 2.2.4 - 2026-11-26

### Features

- Require vpndetection 3.21.0: allow_bots sends only a crawler's User-Agent, at most four an address ([`4cd3700`](https://github.com/vpndetection-io/sdk-erlang-cowboy/commit/4cd3700a68f59b86d4b208cd39355dd64a471e44))

## 2.2.3 - 2026-11-25

### Fixes

- Require vpndetection 3.20.1: its README and type docs name the Data plan ([`b6991a0`](https://github.com/vpndetection-io/sdk-erlang-cowboy/commit/b6991a0d6e9c2ced222ffb32dee31f618a9fc1de))

## 2.2.2 - 2026-11-24

### Fixes

- Require vpndetection 3.20.0: a condition on a list member matches any element ([`996e744`](https://github.com/vpndetection-io/sdk-erlang-cowboy/commit/996e744f9146591a403260affafdefbe3f7c2bda))

## 2.2.1 - 2026-11-24

### Fixes

- Require vpndetection 3.19.1: an option no request could use is refused when the middleware is built ([`4a9ad09`](https://github.com/vpndetection-io/sdk-erlang-cowboy/commit/4a9ad09e0e3b57becc6ebc615957e0982ff6aa4f))

## 2.2.0 - 2026-11-24

### Features

- Require vpndetection 3.19.0: allow_bots lets a verified crawler through ([`191c82d`](https://github.com/vpndetection-io/sdk-erlang-cowboy/commit/191c82d3d6f051724a9fbf20cbe40a262302efee))

## 2.1.19 - 2026-11-22

### Features

- Require vpndetection 3.18.0: is_bot and the bot detail ([`88b7ec0`](https://github.com/vpndetection-io/sdk-erlang-cowboy/commit/88b7ec0bfa7d0ae98a2b6b5d5b9e4cb41d4ac1f4))

## 2.1.18 - 2026-11-20

### Features

- Require vpndetection 3.17.0: the network, service, company and abuse members ([`1416613`](https://github.com/vpndetection-io/sdk-erlang-cowboy/commit/1416613c936ea65aed4d91ef7f8c0a5c0bf6f271))

## 2.1.17 - 2026-11-19

### Fixes

- Require vpndetection 3.16.1: re-pinned to spec 2026.11.18 ([`e39ee83`](https://github.com/vpndetection-io/sdk-erlang-cowboy/commit/e39ee833bd04b456a2e368bf581e58bda937c2a7))

## 2.1.16 - 2026-11-18

### Fixes

- Require vpndetection 3.16.0: cap_reached past a paid plan's overage cap ([`80aee28`](https://github.com/vpndetection-io/sdk-erlang-cowboy/commit/80aee28e9b636ac67e589ff7fddcb2efe38aa168))

## 2.1.15 - 2026-11-16

### Fixes

- Require vpndetection 3.15.0: the plan's name ([`3b7aaab`](https://github.com/vpndetection-io/sdk-erlang-cowboy/commit/3b7aaab0da96da9f830b0449706ef160ec8f2ba7))

## 2.1.14 - 2026-11-15

### Fixes

- Require vpndetection 3.14.0: is_bogon on every answer, and provider_name beside each provider ([`4c41b59`](https://github.com/vpndetection-io/sdk-erlang-cowboy/commit/4c41b59a8badceb8e6668335585f5c01580403b4))
- Release: fail when hex.pm only stages the publish for approval ([`b2a5352`](https://github.com/vpndetection-io/sdk-erlang-cowboy/commit/b2a53521806981ef1035f6c9b7cc3506ad82b255))

## 2.1.13 - 2026-11-11

### Fixes

- Require vpndetection 3.13.1: the free plan's daily trial, never a trial key ([`8326401`](https://github.com/vpndetection-io/sdk-erlang-cowboy/commit/832640159a98e66753cc2e75e3e3136fc9e2af97))

## 2.1.12 - 2026-11-11

### Features

- Require vpndetection 3.13.0: trial_expired on a trial key's answers ([`8f63020`](https://github.com/vpndetection-io/sdk-erlang-cowboy/commit/8f63020dffcd278742e2cbd6ed4f5084a0307404))

## 2.1.11 - 2026-11-11

### Fixes

- Require vpndetection 3.12.2: the Unlimited tier and its terms ([`5b56fa9`](https://github.com/vpndetection-io/sdk-erlang-cowboy/commit/5b56fa92bb2c707f96be0ace308eef4c5382450f))

## 2.1.10 - 2026-11-11

### Fixes

- Require vpndetection 3.12.1: plainer words on lookups without a key ([`0f48b60`](https://github.com/vpndetection-io/sdk-erlang-cowboy/commit/0f48b602a586f056356f2805246a4509a67e8db5))

## 2.1.9 - 2026-11-11

### Features

- Require vpndetection 3.12.0: a lookup without a key answers more ([`2464b06`](https://github.com/vpndetection-io/sdk-erlang-cowboy/commit/2464b06250904b2889208b7707b07752fc503ae6))

## 2.1.8 - 2026-11-08

### Fixes

- Require vpndetection 3.11.1: new/1 refuses a client concurrency no batch can use ([`2f1e829`](https://github.com/vpndetection-io/sdk-erlang-cowboy/commit/2f1e8296c242640eff0b38a0a19b90d596e3c016))

## 2.1.7 - 2026-11-07

### Features

- Require vpndetection 3.11.0: downloads take the build a webhook names ([`c7c8c54`](https://github.com/vpndetection-io/sdk-erlang-cowboy/commit/c7c8c5448ed747bbbbe482ccf03b72f037b9dbc3))

## 2.1.6 - 2026-10-27

### Fixes

- Require vpndetection 3.10.2: a lowercase date-time is read ([`65f2983`](https://github.com/vpndetection-io/sdk-erlang-cowboy/commit/65f298395eba6f4c88ef1adf3b8b401c7cd0d9cd))

## 2.1.5 - 2026-10-26

### Fixes

- Require vpndetection 3.10.1: re-pinned to the 2026.10.25 spec ([`1748e18`](https://github.com/vpndetection-io/sdk-erlang-cowboy/commit/1748e18857fa159041cf49b87d0bfef9d0aa2102))

## 2.1.4 - 2026-10-24

### Fixes

- Require vpndetection 3.10.0: a stricter answer reader and oauth_register ([`53d9c70`](https://github.com/vpndetection-io/sdk-erlang-cowboy/commit/53d9c70bc471b906b98f8a4e2faa7fe49de2d87c))

## 2.1.3 - 2026-10-20

### Features

- Require vpndetection 3.9.0: lookup results carry location and asn ([`bd6ffa1`](https://github.com/vpndetection-io/sdk-erlang-cowboy/commit/bd6ffa126e9370b4fc397eb8eef6004624903f3d))

## 2.1.2 - 2026-10-19

### Fixes

- Require vpndetection 3.8.1: warn once when the result cache has stopped ([`1d4bb94`](https://github.com/vpndetection-io/sdk-erlang-cowboy/commit/1d4bb94d771dfc781de0e534d0162a4ffebc6936))

## 2.1.1 - 2026-10-19

### Fixes

- Require vpndetection 3.8.0: num_ports and num_proxies in the pubproxy detail ([`8aeb645`](https://github.com/vpndetection-io/sdk-erlang-cowboy/commit/8aeb6450aa8c5e05c9667832bfc9c6902472f030))

## 2.1.0 - 2026-10-18

### Features

- Read the PROXY protocol's source address from a trusted balancer ([`644f838`](https://github.com/vpndetection-io/sdk-erlang-cowboy/commit/644f838ba50299f8f18180c8288957e083998ae8))

### Fixes

- Require vpndetection 3.7.0: the PROXY selector and is_pubproxy ([`319e2aa`](https://github.com/vpndetection-io/sdk-erlang-cowboy/commit/319e2aad45ae2505cc7ea9baa531d2a9d0c6a9b4))

## 2.0.13 - 2026-10-17

### Fixes

- Require vpndetection 3.6.0: a nil key is no key, and the cache ends with its owner ([`67be02a`](https://github.com/vpndetection-io/sdk-erlang-cowboy/commit/67be02a309df94ce2af70272333b0b535f60344a))

## 2.0.12 - 2026-10-16

### Fixes

- Require vpndetection 3.5.3: the spec re-pinned to 2026.10.15 ([`6988621`](https://github.com/vpndetection-io/sdk-erlang-cowboy/commit/69886215aebf8e449749ee5b1e545a3d138171d7))

## 2.0.11 - 2026-10-14

### Fixes

- Require vpndetection 3.5.2: an unset key runs keyless, an unreadable 2xx is retried ([`e847230`](https://github.com/vpndetection-io/sdk-erlang-cowboy/commit/e847230da413bfc4caa5b5862a039ac2b972abc0))

## 2.0.10 - 2026-10-10

### Fixes

- Require vpndetection 3.5.1: the spec re-pinned to 2026.10.09 ([`9b0ba62`](https://github.com/vpndetection-io/sdk-erlang-cowboy/commit/9b0ba624e294ba6321a929dee3a4dc1b663d5bca))

## 2.0.9 - 2026-10-05

### Fixes

- Require vpndetection 3.5.0: a 503 reaches its retries at once on OTP 28.4+ ([`e690eb7`](https://github.com/vpndetection-io/sdk-erlang-cowboy/commit/e690eb7796a35fbf982686e67994f51d8a4c0d8b))

## 2.0.8 - 2026-10-04

### Fixes

- Require vpndetection 3.4.3, re-pinned to spec 2026.10.03 ([`80dd18b`](https://github.com/vpndetection-io/sdk-erlang-cowboy/commit/80dd18b4e517e471453cc4f634941bafddf586da))

## 2.0.7 - 2026-10-01

### Fixes

- Require vpndetection 3.4.2: concurrent requests from one visitor share one lookup ([`e5c67e3`](https://github.com/vpndetection-io/sdk-erlang-cowboy/commit/e5c67e3cb5298a092ab7898fab7af87c649b30a8))

## 2.0.6 - 2026-09-29

### Fixes

- Require vpndetection 3.4.1: IPv4-mapped visitors are looked up, not waved through ([`d6e5dca`](https://github.com/vpndetection-io/sdk-erlang-cowboy/commit/d6e5dca9c2b5079fae0198c927c4606454747ab5))

## 2.0.5 - 2026-09-27

### Features

- Require vpndetection 3.4.0: the metadata map carries client_id_metadata_document_supported ([`2d6db44`](https://github.com/vpndetection-io/sdk-erlang-cowboy/commit/2d6db4430114b93a3782b8637972ed4c495b4e6a))

## 2.0.4 - 2026-09-23

### Fixes

- Raise the vpndetection floor to 3.3.2 ([`205564d`](https://github.com/vpndetection-io/sdk-erlang-cowboy/commit/205564d3d6bdf999538d1bd9734b045557383caf))
