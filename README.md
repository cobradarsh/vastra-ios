# Vastra

A personal stylist for the iPhone. Take a full-length mirror photo and an elite stylist (Claude) reads the whole
look: the fit, the colours against your skin and the light, your proportions, face and grooming, and says exactly
what to change. Photograph every piece you own into the **Wardrobe** (upper wear, lower wear, footwear,
accessories), and **Ask** for an occasion ("a date at Bier Library, Koramangala"): the stylist looks the venue up
on the web, studies pictures of its interior, checks its hours and the weather and light at that time, then builds
complete looks from your own wardrobe.

SwiftUI, iOS 16.0 and up, no Xcode project (built by `build.sh`). Two builds:

| Build | For | How it is signed |
|---|---|---|
| `Vastra.ipa` | iPhone 14 Pro Max, iOS 16.5, TrollStore (RootHide) | ad hoc, with the entitlements in `App/app.entitlements` |
| `Vastra-stock.ipa` | iPhone 18 Pro Max, iOS 27 (no jailbreak) | built with the iOS 27 SDK, no entitlements: sign it with your certificate (RustSign, Sideloadly) |

Both come from GitHub Actions: **Build IPA (TrollStore)** and **Build IPA for a stock iPhone** (which also photographs
every screen on the newest Pro Max simulator). **Simulator check (oldest iOS)** photographs every screen on the oldest simulator GitHub has (iOS 18.5); iOS 16 itself is checked on the phone.

## The three parts

- **Mirror** – a mirror check: score, what works, tweaks (now / tailor / next time), swaps from your wardrobe, the
  colours that flatter you, how the stylist reads your colouring, build and face shape, and a chat for questions.
  "Check me in this" on a suggested look checks how it came out on you.
- **Wardrobe** – each piece gets a code (U3, L1, F2, A5), a cut-out where iOS can make one (iOS 17 and up; on 16 a
  careful crop), its main colours, and a catalogue entry written by the stylist (kind, fabric, fit, formality,
  warmth, season). You can add your own note to any piece.
- **Ask** – the occasion, an optional activity (dinner, drinks, dancing, bowling, rooftop...), when, and your own
  photos of the place if you have them. Then: venue research with web search, venue pictures, the weather and the
  light, and up to three looks with how to wear each piece, why it works, styling and grooming notes, what to
  avoid there and what is worth buying.

Eight themes, from the eight palettes by @pengsonal: Dusk, Slate, Harbor,
Moss, Velvet, Mocha, Lagoon and Jade (Me › Theme).

## Claude

You add your own Claude API key in **Me** (kept in the keychain). Requests go straight from the phone to
Anthropic's Messages API (raw HTTP; there is no Swift SDK): adaptive thinking with summaries (shown live as the
stylist's notes), structured outputs for every answer, prompt caching, and the web search tool for venue research.
Models: Opus 5.5 (default), Fable 5.2, Sonnet 5.5, Haiku 5.5. Every screen shows a cost estimate before you send.
Rough costs with Opus 5.5 and a 15-piece wardrobe: an occasion about $0.35, a mirror check about $0.17,
cataloguing about $0.01 a piece.

**Server-side refusal fallback is on** (`fallbacks: "default"`, beta `server-side-fallback-2026-07-01`): if
Claude declines a request on safety grounds, Anthropic's server retries it on another Claude model by itself.
Haiku has no fallback. An account that cannot use a feature (fallbacks, summaries, structured outputs, the newer
search tool) gets the request again without it, one part at a time.

## What leaves the phone

- To Anthropic: the photos and text of each request you make, with your key.
- To Bing Images: the venue's name and area (an image search for its interior); the pictures it finds are
  downloaded from their sites.
- To Open-Meteo: the city's name, then its coordinates, for the forecast.

Nothing else: no analytics, no accounts. Your pictures and data stay in the app's own container.

## Building and testing

```bash
bash build.sh                       # build/Vastra.ipa (TrollStore)
VASTRA_FLAVOR=stock bash build.sh   # build/Vastra-stock.ipa
bash tests/run.sh                   # logic tests + the API client against tests/mock_api.py
bash tools/sim_test.sh              # every screen in the simulator, request paths against the stand-ins
python tools/make_icon.py           # redraws the app icon
```

`tests/mock_api.py` stands in for Anthropic (plain and streamed answers, pauses, refusals, a busy server, refused
keys), Bing Images and Open-Meteo, so the tests and the simulator run never send anything real.

Test hooks are off unless `Library/Caches/vs-diag` exists in the app's container; then `vastra://_diag/<command>`
(or lines in `Library/Caches/vs-diag-cmd`) runs them, with results in `Library/Caches/vs-diag.log`. `demo` shows
invented data (drawn in code, never saved); demo requests stay offline unless a stand-in key is set or `live?on=1`
is sent. The log holds counts and kinds only, never your pictures, notes or key. With the hooks on, the log also
notes each move between the foreground and background with the app's memory use, memory warnings and crash
signals. `tools/phone.sh` drives the hooks on the jailbroken phone over SSH; `tools/phone_pass.sh
tools/steps_basic.txt` runs one whole check while the phone is unlocked (demo data on every screen, the keychain,
the iOS 16 picture paths, the real weather and venue-picture lookups) and takes the hooks away afterwards.
