# Vastra

A personal stylist for the iPhone. Take a full-length mirror photo and an elite stylist (Claude) reads the whole
look: the fit, the colours against your skin and the light, your proportions, face and grooming, and says exactly
what to change. Photograph every piece you own into the **Wardrobe** (upper wear, lower wear, footwear,
accessories), and **Ask** for an occasion ("a date at Bier Library, Koramangala"): the stylist looks the venue up
on the web, studies pictures of its interior, checks its hours and the weather and light at that time, then builds
complete looks from your own wardrobe.

SwiftUI, no Xcode project (built by `build.sh`). Two builds of the same code:

| Build | For | How it is signed |
|---|---|---|
| `Vastra.ipa` | iPhone 14 Pro Max, iOS 16.5, TrollStore (RootHide); runs on iOS 16.0 and later | ad hoc, with the entitlements in `App/app.entitlements` |
| `Vastra-stock.ipa` | iPhone 18 Pro Max, iOS 27.0 and later (no jailbreak) | built with the iOS 27 SDK, no entitlements: sign it with your certificate (RustSign, Sideloadly) |

The iPhone 18 build adds what is under `#if IOS27`:

- A request carries on after you leave the app or lock the phone, with a bar and a stop button on the Lock Screen and
  in the Dynamic Island (`App/Background.swift`; before iOS 26 an app gets about half a minute).
- Liquid Glass for the controls that float over a page, a tab bar that shrinks while you scroll, and pieces and checks
  that grow out of the picture you tapped. Cards are solid colour instead of blur, which costs less battery.

On any phone with 8 GB of memory or more, mirror photos are read at up to 24 megapixels, so the face is cut from the
camera's own pixels, and wardrobe photos are prepared four at a time.

Both come from GitHub Actions: **Build IPA (TrollStore)** and **Build IPA for a stock iPhone**, which also photographs
every screen on the newest Pro Max simulator. **Simulator check (oldest iOS)** photographs every screen on the oldest
simulator GitHub has (iOS 18.5); iOS 16 itself is checked on the phone.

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
Anthropic's Messages API (raw HTTP; there is no Swift SDK): adaptive thinking, shown live while the stylist works
(short titles from the 5.6 models, beta `thinking-display-titles-2026-12-01`; summaries from the others), structured
outputs for every answer, prompt caching, and the web search tool for venue research.
Models: Opus 5.6 (default), Fable 5.2, Sonnet 5.6, Haiku 5.5, and the earlier Opus 5.5 and Sonnet 5.5. Every screen
shows a cost estimate before you send. Rough costs with Opus and a 15-piece wardrobe: an occasion about $0.35, a
mirror check about $0.17, cataloguing about $0.01 a piece.

**Server-side refusal fallback is on** (`fallbacks: "default"`, beta `server-side-fallback-2026-07-01`): if
Claude declines a request on safety grounds, Anthropic's server retries it on another Claude model by itself.
Haiku has no fallback. An account that cannot use a feature (fallbacks, titles, summaries, structured outputs, the
newer search tool) gets the request again without it, one part at a time. An answer that does not fit its format
(`schema_enforcement_failed`) is thrown away and asked for once more; both are counted in the cost.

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
VASTRA_SIM=newest VASTRA_PART=ask bash tools/sim_test.sh   # the iPhone 18 code on the newest iOS, one part of four
python tools/make_icon.py           # redraws the app icon
```

`tests/mock_api.py` stands in for Anthropic (plain and streamed answers, pauses, refusals, a busy server, refused
keys), Bing Images and Open-Meteo, so the tests and the simulator run never send anything real.

Test hooks are off unless `Library/Caches/vs-diag` exists in the app's container; then `vastra://_diag/<command>`
(or lines in `Library/Caches/vs-diag-cmd`) runs them, with results in `Library/Caches/vs-diag.log`. `demo` shows
invented data (drawn in code, never saved); demo requests stay offline unless a stand-in key is set or `live?on=1`
is sent. The log holds counts and kinds only, never your pictures, notes or key. With the hooks on, the log also
notes each move between the foreground and background with the app's memory use, memory warnings and crash
signals. On a phone without a jailbreak, where that folder is out of reach, a developer launch turns the hooks on
for one run: `pymobiledevice3 developer dvt launch com.cobradarsh.vastra --stream --env VASTRA_DIAG=1
--env "VASTRA_DIAG_STEPS=demo?tab=mirror|wait?s=2|open?kind=check"`. `tools/phone.sh` drives the hooks on the jailbroken phone over SSH; `tools/phone_pass.sh
tools/steps_basic.txt` runs one whole check while the phone is unlocked (demo data on every screen, the keychain,
the iOS 16 picture paths, the real weather and venue-picture lookups) and takes the hooks away afterwards.

`tools/iphone18.py` does the same over USB on a phone without a jailbreak. It needs pymobiledevice3, Developer Mode and
a copy signed for development. `python tools/iphone18.py tools/steps_iphone18_screens.txt` photographs the main screens
with demo data; `tools/steps_iphone18_away.txt` leaves the app for 50 seconds and checks that iOS lets the work carry on.
