# External services and cost analysis

All prices below are the publicly listed ones at the time of writing; they must
be re-checked before committing to a plan. Nothing here is a purchase.

## eTrack GPS
- Required: an existing eTrack account with tracking devices. API access is part
  of the platform account; the API document does not list per-call pricing, and
  no rate limits are published. **Verify limits and API entitlement with the
  provider before relying on polling frequency.**
- Limits that are documented: 500 devices per account, 100 IMEIs per track or
  detail call, 1000 playback records per response, 100 alarm records per
  response, 7-day mileage windows aligned to :00/:30.
- Privacy: the provider already stores the vehicle history; this app reads it.
- Availability dependency: without eTrack reachability the admin device cannot
  refresh tracking. Cached data is shown as stale, never as live.

## Signaling service
- Minimal WebSocket relay, no business data. A small VPS (1 vCPU, 512 MB) is
  enough: roughly USD 4-6/month, or a free tier of a hosted WebSocket service.
- Alternative: run it on the same host as the web admin panel if one exists.

## TURN relay (optional)
- Needed only when both peers are behind symmetric NAT. A self-hosted coturn on
  the same VPS costs only bandwidth; a managed TURN provider typically has a
  free allowance (for example 500 MB/month) and then per-GB pricing.
- Traffic is encrypted end to end; the relay cannot read business data.

## Maps
- OpenStreetMap raster tiles: free but with a usage policy that forbids heavy
  or bulk use; attribution required. A small fleet is normally acceptable.
- MapTiler / Mapbox: free tiers in the 100k tile/month range, then paid.
- Google Maps: requires billing and its terms restrict caching and offline use,
  which conflicts with an offline-first product.
- Recommendation: OSM tiles through a provider abstraction, cached locally, with
  a paid key ready if usage grows.

## Store and signing
- Google Play: one-time USD 25 developer fee.
- Apple Developer Program: USD 99/year, required for TestFlight and the App
  Store. iOS distribution is impossible without it.

## Hosting
- No server-side business database, so no database hosting cost. If a web admin
  panel is added later it needs its own host; that is out of scope for this app.

## Total for a single-fleet deployment
Roughly USD 5-10/month for signaling and TURN, plus the store fees, plus the
existing eTrack subscription.
