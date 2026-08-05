# Zorp for macOS

Zorp is a transparent, always-on-top alien desktop companion.

## Live launch data

Zorp uses the supported Launch Library 2 v2.3.0 upcoming-launch endpoint. He
filters its response to the current local day, refreshes every 90 minutes,
checks immediately after a local-day rollover, and saves a local cache under
Application Support. Manual refresh is available from the mission panel and
resets the 90-minute timer.

The public endpoint is rate-limited, so automatic refreshes never poll
continuously. The API's weather GO probability and weather concerns appear
only when the source publishes them; a missing value is never estimated.

## Launch countdown

During the final hour before an active launch, an awake Zorp replaces his
general idle dialogue with rotating launch-control remarks:

- T−60 to T−30: cryogenic fuel top-off, guidance alignment, and weather/range
  polling.
- T−30 to T−10: engineering go/no-go polls, range-safety arming, and the switch
  to onboard power.
- T−10 to T−5: terminal count and automatic-sequencer control.
- T−5 to T−0: sound suppression, engine ignition, computer verification, and
  hold-down release.

These remarks do not change Zorp's sleep rules. If he is already asleep, only
the existing T−10 to T−5 launch window wakes him.

## Daily science transmission

Once per local day, Zorp checks the official NASA Science and NASA-hosted JPL
RSS feeds for a notable planetary-science or astronomy result published within
the previous seven days. Candidate links must remain on a NASA-controlled
domain. General publicity, media invitations, podcasts, webinars, and launch
coverage are excluded.

Zorp selects at most one unseen item, turns the feed description into a short
plain-language sentence, and preserves the original headline, source,
publication date, and article link in the bulletin board. Seen identifiers and
the selected transmission are cached under Application Support. If there is no
strong candidate, Zorp does not invent one.

## Martinsburg stargazing note

Each evening Zorp computes what is visible from Martinsburg, West Virginia
(39.4562, -77.9639) with the vendored MIT-licensed Astronomy Engine. He
prioritizes visible eclipses, major meteor showers, close Moon/planet or
planet/planet pairings, and bright naked-eye planets. Times, directions,
altitudes, illuminated fractions, and angular separations come from the local
ephemeris rather than a prose news feed.

The note is paired with tonight's National Weather Service forecast-grid data:
average cloud cover, precipitation probability, and visibility during the
nighttime window. Astronomy still works if the weather service is unavailable.
The meteor-shower catalog currently follows the International Meteor
Organization's 2026 calendar and should be refreshed annually; planets, the
Moon, and eclipses continue to be computed for other years.

## Moods and sleep

Zorp has contextual moods for an ordinary day, good news, a daily
transmission, a launch later today, a launch within an hour, a launch within
ten minutes, and launch holds or cancellations. His eyes, smile, cheeks,
antenna glow, antenna motion, tilt, and breathing respond to those states.
Quiet mode suppresses the energetic motion.

After 90 seconds without interaction, Zorp settles to sleep, stops floating,
closes his eyes, dims his antennae, and hides his speech bubble. An active
launch wakes him once it enters the T−10 to T−5 minute window, and he remains
awake through T+15 minutes. Quiet Mode always suppresses automatic waking.
Otherwise, the first click wakes him and a later click opens the mission panel.

## Adaptive command center

Clicking an awake Zorp opens the mission command center toward the interior of
the current display. A Zorp near the bottom-right corner expands up and left;
the other corners choose the corresponding inward direction. The window is
clamped to the display's visible frame so it avoids the menu bar and Dock,
supports multiple monitors, and compresses when a display is smaller than the
preferred 410 × 640 size. Closing the command center returns Zorp to his exact
pre-expansion position.

## Where to edit the appearance

- `Sources/Zorp/MissionPanelView.swift` — bulletin board, mission cards,
  transparency, colors, provider badge, and weather display.
- `Sources/Zorp/ZorpCharacterView.swift` — Zorp’s 3D artwork presentation,
  moods, and motion.
- `Sources/Zorp/ZorpRootView.swift` — speech bubble and compact pet layout.
- `Sources/Zorp/PetModel.swift` — live-data orchestration, dialogue, sleep, and
  contextual moods.
- `Sources/Zorp/ScienceTransmissionService.swift` — trusted feeds, relevance
  filtering, summaries, deduplication, and science caching.
- `Sources/Zorp/StargazingService.swift` — ephemeris selection, Martinsburg
  observing notes, NWS weather, and stargazing caching.

Zorp’s animation-ready transparent jelly body is
`assets/Zorp/zorp-jelly-base-v2.png`. Facial features and antennae are drawn
separately in SwiftUI so they can animate independently. The previous complete
character remains at `assets/Zorp/zorp-jelly-v1-cropped.png`.

His “tiny cosmic field scientist” kit is also drawn in SwiftUI: softly pulsing
face-framing constellations with varied star brightness, round glossy eyes, and
a drifting holographic moon. These layers live in `ZorpCharacterView.swift` so
they continue to move, glow, blink, dim, and sleep with the rest of the
character.

The bulletin-board opacity is the `0.48` value inside `panelBackground`.
The speech-bubble opacity is set in `SpeechBubble`.

## Run

```sh
swift run
```

## Build the app

```sh
zsh scripts/build-app.sh
```

The script creates `dist/Zorp.app` and
`Zorp-0.8.5-Martinsburg-macOS.zip` beside this source folder. The app is built
for Apple silicon, ad-hoc signed, and is not notarized.

## Current data status

Company badges use a standard circular presentation. Verified local assets are
included for Blue Origin, Boeing, CASC, NASA, and SpaceX; other providers fall
back to initials in the same circular badge. Provider-to-asset mappings live in
`ProviderLogoCatalog` inside `LaunchDataService.swift`. Weather GO percentages
appear only when Launch Library 2 publishes them and must not be presented as
official launch decisions.

Stargazing calculations use the vendored Astronomy Engine C library; its
license is copied into the app bundle. Forecast conditions come from the
National Weather Service API, while 2026 meteor peaks follow the International
Meteor Organization calendar.

## Need to fix
- The refresh isn't autonomous. Happens only on a manual request (i.e. "refresh live data")
- SpaceX logo incorrect
- China Rocket Co.Ltd. logo needed
- Increase opacity
- Inspect the weather go probability. Data consistently no available from source?
- Zorps falls asleep to quickly
