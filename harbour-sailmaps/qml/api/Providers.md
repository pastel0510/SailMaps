# The provider contract

Every online (or local-server) service SailMaps uses sits behind a module in
`qml/api/` that returns one normalised shape, so adding a provider is a new
module plus a line in `Providers.js` and **zero UI change** — the same rule
NzbSail uses for download clients (`api/Client.md` there).

`test/qml/tst_providers.qml` runs the same conformance checks over every
module registered in `Providers.js`, against `test/mock_server.py`, which
serves recorded-shape responses for each upstream API.

## Geocoder modules

```js
search(cfg, query, opts, onOk, onErr)   -> handle with cancel()
reverse(cfg, lat, lon, opts, onOk, onErr) -> handle with cancel()
```

* `cfg`: `{ baseUrl }` (from `Providers.js`, overridable in Settings).
  Backend also puts the CoMaps engine in `cfg.engine` (null in builds
  without it); only `CoMaps.js` uses it. An entry with `requires: "comaps"`
  is offered only when the build has the engine (`Providers.ids()`).
* `opts`: `{ near: {lat, lon}, limit, lang }`. `near` biases results to the
  map centre; it never filters.
* `onOk(places)` — `search` gives an array, `reverse` one place or `null`.

A **place**:

| field | type | notes |
| --- | --- | --- |
| `id` | string | `"osm:N123"` / `"osm:W…"` / `"osm:R…"` when the source is OSM, else provider-scoped |
| `name` | string | what the result list shows big; never empty (falls back to street + number, then the first address part) |
| `label` | string | the second line: street, city, country — without repeating `name` |
| `lat`, `lon` | number | WGS84 degrees |
| `bounds` | `{south, west, north, east}` or `null` | for zooming to a city or country |
| `category` | string | `"<osm key>/<osm value>"`, e.g. `"amenity/cafe"`, or `""` |
| `address` | object | `street, housenumber, postcode, city, state, country, countrycode` (any may be absent) |
| `source` | string | provider id |

## Router modules

```js
route(cfg, waypoints, opts, onOk, onErr) -> handle with cancel()
```

* `waypoints`: `[{lat, lon, heading?}]`, at least two. A `heading` on the
  first one (from the GPS during a reroute) stops the router from sending the
  user on a U-turn.
* `opts`: `{ profile: "car" | "bicycle" | "foot", lang, units, avoid: {tolls, highways, ferries} }`.
  A router that cannot honour an option ignores it.
* `onOk(route)`; `onErr({status, message})` where `message` is the router's
  own explanation when it gave one ("No path could be found for input").

A **route**:

| field | type | notes |
| --- | --- | --- |
| `points` | `[{lat, lon}]` | the whole geometry, all legs joined, no duplicate joints |
| `length` | number | metres |
| `duration` | number | seconds |
| `bounds` | bounds | for "show whole route" |
| `profile` | string | as requested |
| `maneuvers` | array | see below; first is `depart`, last is `arrive` |
| `source` | string | provider id |

A **maneuver**:

| field | type | notes |
| --- | --- | --- |
| `type` | string | one of `MANEUVER_TYPES` in `Providers.js` (drives the arrow icon) |
| `index` | int | vertex in `points` where it happens; non-decreasing |
| `along` | number | metres from the route start (filled by `Providers.finishRoute`) |
| `instruction` | string | display text, in the requested language when the router can |
| `verbalAlert` | string | optional: the early spoken form ("Turn right onto Main Street") |
| `verbalPre` | string | optional: the spoken form at the maneuver |
| `street` | string | the road being turned onto, may be `""` |
| `exit` | int | roundabout exit number, else 0 |
| `length` | number | metres until the next maneuver |
| `duration` | number | seconds until the next maneuver |

`Providers.finishRoute()` fills `cum`, `along`, `bounds`, and checks the
invariants (indices in range and ordered, first/last types). A module that
returns a route violating them fails the conformance test, not the user.
