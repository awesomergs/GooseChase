# GooseChase · Code map

Where everything lives and what it does. **Read this before searching the codebase.** If you add, rename or delete a file, or change a public type or function, update this file in the same commit.

_Rewritten 2026-11-19 from the actual file tree (not from the hackathon plan); renamed 2026-11-23 from the hackathon codename **Quarry** to **GooseChase** (project, targets, folders and scheme — issue 0.3, done); theme-merged 2026-11-23 (`theme-merge` branch) into one `Brand` design system — `QuarryTheme`/`QuarryMetricView` deleted, glass removed from content, `HuntTabHeader`/`HuntTabBackground`/`HuntTabSceneShape`/`huntThumbnail` renamed (issues 0.4/0.5, done); Phase 1 matching-quality work landed 2026-11-24 (`phase1-matching` branch) — `MatchPolicy`/`MatchPipeline` (shared by the app and a new evaluation harness), per-checkpoint suggested thresholds, Vision classification as a second signal (both off by default), and creator feedback for bad reference photos. See `docs/phase0/ISSUES.md`'s Phase 1 section and `docs/phase1/REVIEW.md`._

## Targets

| Target | Folder | Builds |
|---|---|---|
| `GooseChase` | `GooseChase/` | The iPhone app (iOS 26, Swift 5 mode, default actor isolation = MainActor). Synchronized folder: every file inside is compiled in automatically. |
| `GooseChaseWidgetsExtension` | `GooseChaseWidgets/` | Widget extension that hosts **only** the Live Activity (Lock Screen, Dynamic Island, Apple Watch Smart Stack). |
| `GooseChaseTests` | `GooseChaseTests/` | Swift Testing unit tests, hosted by `GooseChase`. All tests pass. |

`GooseChase/Shared/HuntActivityAttributes.swift` is compiled into **both** targets (membership exception in `project.pbxproj`; don't move it).

## How the main flows connect

```
Create tab ──► HuntEditorView ──► CheckpointEditorView ──► CameraPicker ──► VisionMatcher.makeReferencePrint
                                                                             └─► Checkpoint.referencePrints + thumbnail (SwiftData)

Host tab ──► HostLobbyView ── NearbySession.startHosting(HuntPackage) ── room code + QR (quarry://join?code=XXXX)
                  │                     ▲  MultipeerConnectivity
Join tab ─────────┼── NearbySession.join(code) ── receives .hunt ── importHunt(into:) ── lobby "You're in!"
 (typed code,     │
  QRScannerView,  └─ "Start for everyone" ── NearbySession.startRace(at: now+4s) ── .start(at:) to every player
  Camera-app link,
  Siri JoinGameIntent)
                                   ▼ (host and players, same Date)
ContentView.launch(hunt, startAt) ──► PlayView (3-2-1 countdown) ──► HuntSession.start() ──► LiveActivityManager.start
   PlayView "Snap it" ──► VerifyCameraView ──► CameraCaptureView + CameraSession ──► VisionMatcher.bestDistance → score
   sustained match + verified still ──► HuntSession.clearCurrent() ──► LiveActivityManager.cleared (green state)
   CheckpointClearedView ── "Next clue" or 3 s timer ──► HuntSession.advance() ──► LiveActivityManager.advance / end
   last checkpoint ──► HuntFinishedView ──► ContentView.finish (bestTime, lastPlayedAt, NearbySession.stop)
```

- **Create → Host lobby:** `HostTab` lists your playable hunts (`!isJoined && isPlayable`); "Host this hunt" opens `HostLobbyView`, which flattens the hunt into a `HuntPackage` and starts advertising a 4-character `RoomCode`.
- **Join:** `JoinTab` connects by typed code, the in-app QR scanner, a `quarry://join?code=XXXX` link (iPhone Camera app or Siri), then imports the received package as a joined hunt (`isJoined = true`) and waits in the lobby. If the host drops, "Start now" lets the player play offline.
- **Synced start:** the host sends `.start(at:)` about 4 s in the future; `PlayView` counts down and calls `session.start()` at that instant on every phone. Solo play (`startAt == nil`) starts immediately.
- **Play → Vision clear:** `CameraCaptureView` samples frames at ~5 Hz through `CameraSession.matchScore`, smooths the score, needs ≥ 0.85 (distance ≤ 0.5325) held briefly, then confirms with a still photo via `CameraSession.evaluateExactMatch` (routes through `MatchPipeline`) before calling `onCleared` exactly once. `.object` checkpoints (no reference prints) go through `CameraSession.evaluateObject` instead — any photo clears them unless `MatchPolicy.useClassificationSignal` is on. Both the live score and the still-photo decision read a `MatchPolicy`; `.default` reproduces Phase 0's exact behavior.
- **Live Activity:** `HuntSession` is the only caller of `LiveActivityManager` (start → cleared → advance → end). Tapping the activity opens `quarry://camera`.
- **Finish:** `HuntFinishedView` shows total and split times; `ContentView.finish` saves `bestTime`/`lastPlayedAt` and tears down the nearby connection.
- **Siri / Shortcuts / Action Button:** `CurrentClueIntent` reads `HuntSession.active`; `SnapCheckpointIntent` opens `quarry://camera`; `JoinGameIntent` opens `quarry://join?code=XXXX`.
- **Deep links:** `quarry://join?code=XXXX` → `ContentView.onOpenURL` → `RoomCode.code(from:)` → Join tab auto-joins. `quarry://camera` → `PlayView.onOpenURL` → camera for the current checkpoint (only while a game is open). A `.quarryhunt` file (AirDrop/Messages) → `ContentView.onOpenURL` → `ImportHuntSheet`.
- **Dormant:** the live leaderboard (`Race/`). `RaceSession.begin(...)` is never called, so `isActive` is always false and race UI never shows. See `docs/phase0/DEAD_CODE.md`.

## Files

### Repo root
| File | Purpose |
|---|---|
| `README.md` | Judge/portfolio overview, Apple features, how to run, credits, roadmap. |
| `MAP.md` | This file. |
| `DESIGN.md` | The design system (colors, type, sky/grass scene, goose moods, glass-for-controls rule, components). |
| `PLAN.md`, `SPEC.md` | **Archived** hackathon planning docs (afternoon plan; scope/contracts/rules). Superseded by README/MAP/DESIGN and `docs/phase0/`. |
| `AGENTS.md`, `CLAUDE.md` | Identical instructions for coding agents (read MAP, keep contracts, update MAP). Still point at SPEC.md. |
| `NIGHTLY_SUMMARY.md` | Report from the overnight Phase 0 run. |
| `docs/phase0/` | `DEAD_CODE.md`, `THEME_MERGE_PLAN.md`, `ISSUES.md`: Phase 0 analysis and issue drafts (gitignored). `ci.yml`: the original draft CI workflow, already copied into `.github/workflows/`. |
| `docs/phase1/` | `DATASET.md` (how to collect `EvalData/` photos), `EVAL.md` (generated by `MatchingEvaluationTests`), `REVIEW.md`: Phase 1 matching-quality docs (gitignored). |
| `EvalData/` | Your own labeled photos for the evaluation harness (gitignored, not part of the repo). See `docs/phase1/DATASET.md`. |
| `GooseChaseTests/` | Swift Testing unit tests + `README.md` on running them. Target exists and all tests pass. |
| `.github/workflows/ci.yml` | GitHub Actions: a build job and a unit-test job (picks the first available iPhone simulator at runtime). |
| `IconLayers/` | Source PNG/SVG layers and previews for the Icon Composer icon. |
| `.agents/skills/` | Agent skill packs (SwiftUI, SwiftData, Swift concurrency). Not part of the app. |
| `Claude outputs/` | Scratch output from AI helpers (gitignored). |
| `.gitignore` | Ignores `.DS_Store`, `xcuserdata/`, build output, `.swiftpm/`, `Claude outputs/`, `NIGHTLY_SUMMARY.md`, `docs/phase0/`. |

### `GooseChase/` (app root)
| File | What it does |
|---|---|
| `GooseChaseApp.swift` | `@main`: builds the SwiftData container (`Hunt`, `Checkpoint`), shows `ContentView`, forces light appearance. |
| `ContentView.swift` | App shell: `AppTab` + Join/Host/Create `TabView`, the game launcher (`GameLaunch` → full-screen `PlayView`), `finish` (best time, Nearby teardown), `onOpenURL` for join links and `.quarryhunt` files, stale Live Activity cleanup; private `ImportHuntSheet`. One app-wide tint (`Brand.sky`, set once at the root). `launch` asks for location first for a hunt that needs it and shows a "Location is needed" alert (no skip) if refused |
| `Info.plist` | Extra keys merged into the generated plist: `quarry://` URL scheme, Local Network usage + Bonjour `_quarry-hunt._tcp/_udp`, `.quarryhunt` exported UTType and document type, Siri alternative app names. |
| `Assets.xcassets` | Accent color and the `GooseChase` icon dataset (`d f` goose image). |
| `GooseChase.icon` | Icon Composer layered app icon (light/dark/tinted). |

### `GooseChase/Design/` (one brand system — colors, cards, components)
| File | What it does |
|---|---|
| `Theme.swift` | `Brand` colors (icon colors + semantic roles `canvas`/`surface`/`textPrimary`/`textSecondary`/`success`/`warning`/`skyDeep`), `Brand.Camera` (scrim/text/accent/success for camera overlays), `Metrics` (spacing/radius tokens), `SkyBackground`, `GrassHill`/`GrassShape`, `.gooseProminent()` main-action button. |
| `Card.swift` | `.brandCard(_: CardStyle)` (`.plain`, `.onSky`, `.tinted` — solid content card, Increased-Contrast outline), `.brandField()` (text-field well), `StatusPill` (solid capsule for non-interactive labels). Liquid Glass is for controls only; these are what content uses instead. |
| `MetricTile.swift` | Title + big rounded value + symbol card; used by `HuntEditorView`. |
| `CheckpointProgressBar.swift` | Checkpoint progress: segments for ≤ 12 checkpoints, a bar otherwise; `.onSky` (play screen) and `.onCard` (leaderboard) color styles; one spoken label. |
| `HuntThumbnailView.swift` | A hunt's thumbnail (first checkpoint's photo) or a flag placeholder. |
| `SceneHeader.swift` | Sky + grass header with title, subtitle and running goose at the top of the Join/Host/Create lists. |
| `TabPageBackground.swift` | Pale-sky list background that keeps the status-bar area sky blue. |
| `SceneHeaderShape.swift` | Curved bottom edge for the tab header scene. |
| `GooseView.swift` | Animated goose mascot drawn with `Canvas` + `TimelineView`; `GooseMood` = `.running`, `.waiting`, `.honk`, `.celebrate`; still image with Reduce Motion. |

### `GooseChase/Hunt/` (create + play)
| File | What it does |
|---|---|
| `CreateTab.swift` | Create tab: your authored hunts (`!isJoined`), New hunt, edit/play solo/share (AirDrop)/delete; defines `HuntRow` (also used by Host). |
| `HuntEditorView.swift` | Edit a hunt: title, metric tiles, ordered checkpoints (add/delete/reorder); deletes an untouched "New Hunt" on exit. Standard / Location hunt-type picker with the outdoors note. Rows show "Needs N reference photos". |
| `CheckpointEditorView.swift` | Edit a checkpoint: clue, up to 3 reference photos → feature prints + classification labels off the main thread, ≤300 px JPEG thumbnail, suggested per-checkpoint threshold; shows (never blocks on) `ReferencePhotoQuality` warnings for the most recent photo. Optional hint field and calm reference-angle nudges. "Pin to my current location" with range stepper and "Only clear within range" toggle. Location section only appears in location hunts, as a "Photo only / Photo + within range" picker 3 to 5 reference photos; each photo has a remove button; the minimum is recomputed on every add and remove, with a calm explanation when it is above 3 |
| `CameraPicker.swift` | `UIImagePickerController` wrapper (camera on device, photo library in Simulator). |
| `HuntSession.swift` | `@Observable` play state: current index, split times, cleared/advance guard with 3 s auto-advance, quit; the only caller of `LiveActivityManager`.; Phase 2: optional per-checkpoint hint — `useHint()` reveals it once and `split(elapsed:hintUsed:)` adds `hintPenalty` (30 s) to that split and the total; `hintsUsed`. |
| `PlayView.swift` | Clue screen on the sky (top bar with End + timer, progress segments, clue card, Snap it), race countdown overlay, camera presentation, `quarry://camera`; module-level `mmss(_:)` and `ordinal(_:)`. Phase 2: glass "Hint" control (confirmation, +30 s) when the checkpoint has a hint. Location card + gated "Snap it" for location-required checkpoints. |
| `CheckpointClearedView.swift` | "Honk! Checkpoint N cleared" screen with thumbnail, split time, Next clue/Finish. |
| `HuntFinishedView.swift` | Finish screen: total time, per-checkpoint splits, photo grid (or leaderboard when racing), Done. Shows hints used and the penalty. Glass "Share results" `ShareLink` of the rendered results card. |
| `ResultsCardView.swift` | Phase 2: `ResultsCardData` (plain values) + `ResultsCardView` (fixed 360×480 sky/grass card: goose, title, total, splits, hints) + `ResultsCardRenderer` (ImageRenderer → UIImage). Plain view so it renders outside a window. |
| `LocationGeofence.swift` | Phase 2: pure geofence rules — haversine distance, `isRequired` (needs `requiresLocation` AND a pinned coordinate), `status` (searching / weak signal / out of range / in range / denied; accuracy > 65 m counts as weak, never as out of range), player-facing messages. |
| `LocationTracker.swift` | Phase 2: `@Observable` When-In-Use helper on `CLLocationUpdate.liveUpdates` + `CLServiceSession`; used by the checkpoint editor (pin here) and PlayView (distance hint, gates "Snap it" only on location-required checkpoints). |
| `LocationPermission.swift` | Phase 2: When-In-Use request helper, `OutdoorBadge` ("Outdoor · location hunt", shown in join lists, lobbies and the Create list) and `LocationHuntNotice` (badge + early permission request + denied message in both lobbies). |
| `HuntPackage+SwiftData.swift` | `HuntPackage(hunt:)` and `importHunt(into:)` (upsert by `shareID`). |

### `GooseChase/Nearby/` (joining + hosting)
| File | What it does |
|---|---|
| `NearbySession.swift` | MultipeerConnectivity host/join by room code, hunt transfer, synced `.start(at:)`, retries/reconnects, forwards race messages to `RaceSession`; `MultipeerBridge` delegate. |
| `JoinView.swift` | `JoinTab`: name, Scan QR / room code entry, connection status, lobby with offline "Start now" fallback, "Your games" (joined hunts, best times). |
| `HostTab.swift` | Host tab: ready-to-host and needs-work hunts; opens `HostLobbyView`. |
| `HostLobbyView.swift` | Host lobby: QR + big room code, joined players, Start solo / Start for everyone. |
| `QRCodeView.swift` | Renders a crisp QR for a URL (Core Image). |
| `QRScannerView.swift` | VisionKit `DataScannerViewController` QR scanner; accepts `quarry://join?code=` or a bare 4-character code. |

### `GooseChase/Vision/` (camera + matching)
| File | What it does |
|---|---|
| `VisionMatcher.swift` | Feature prints: `makeReferencePrint(from:)`, `bestDistance(from:to:)` (whole frame, center crop, salient-object crop), `score(forDistance:strong:weak:)` (0.45 → 1, 1.0 → 0); `classify(_:topK:)` (Vision classification labels); `suggestedClearThreshold(forReferencePrints:/forPairwiseDistances:)` (a per-checkpoint threshold heuristic from the references' own spread). `pairwiseDistanceMatrix(forReferencePrints:)`, `pairwiseDistances(forReferencePrints:)` |
| `MatchPolicy.swift` | Config struct for every matching knob (`strong`/`weak`/`clearThreshold`, `usePerCheckpointThresholds`, `useClassificationSignal`). `.default` reproduces Phase 0's exact behavior; every new signal is off until the evaluation harness shows it helps.; Phase 2 adds `labelBoost`, `labelBoostFloor` and `consistencyThreshold` |
| `MatchPipeline.swift` | `evaluateExactMatch`/`evaluateObject`: the one place that decides "does this photo clear this checkpoint," given a `MatchPolicy`. `CameraSession` and `GooseChaseTests/MatchingEvaluationTests` both call it. |
| `ReferencePhotoQuality.swift` | Advisory-only checks on a newly added reference photo (blur, too dark/bright, tiny/no clear subject, near-duplicate) — Core Image + Vision, never blocks saving. |
| `ReferenceAngleAdvice.swift` | Phase 2: pure thresholds that turn the reference photos' pairwise feature-print distances into one calm nudge in the checkpoint editor (add an in-between angle / try a different side). Never blocks. Cap is now 5 photos (up to two in-between angles) |
| `ReferencePhotoRules.swift` | Phase 2: 3...5 reference photos and the adaptive minimum. Pure rules: leave-one-out best distances, failing photos at `MatchPolicy.consistencyThreshold` (0.70, separate from the 0.85 clear threshold), and a stateless `minimum(photoCount:anyFailing:)` (3, or photos + 1 up to 5) so the minimum can fall as well as rise; `recomputedMinimum(forReferencePrints:)` decodes prints via Vision. |
| `CameraSession.swift` | AVFoundation session on a serial queue, latest frame, still capture; `matchScore` (live/smoothed score only, never classifies), `evaluateExactMatch`/`evaluateObject` (still-photo decisions via `MatchPipeline`; with classification on, label overlap only adds `MatchPolicy.labelBoost` to a score already >= `labelBoostFloor`, never blocks, classification only ever runs here — never in the live polling loop). |
| `CameraCaptureView.swift` | Full-screen camera: preview, match ring, auto/manual verified capture, permission/retry states; also used for plain reference capture. Takes a `VerificationMode` (`.exactMatch(referencePrints:referenceLabels:)` or `.object(targetLabel:)`) and a `MatchPolicy`. |
| `VerifyCameraView.swift` | Thin wrapper: builds `CameraCaptureView`'s `VerificationMode` from a checkpoint's `kind`, and resolves the effective `MatchPolicy` (swaps in `checkpoint.suggestedClearThreshold` when per-checkpoint thresholds are on) → `onCleared`. |

### `GooseChase/Intents/`
| File | What it does |
|---|---|
| `GooseChaseIntents.swift` | `CurrentClueIntent`, `SnapCheckpointIntent`, `JoinGameIntent`, `GooseChaseShortcuts` phrases; `HuntSession.active` weak reference. |

### `GooseChase/LiveActivity/`
| File | What it does |
|---|---|
| `LiveActivityManager.swift` | Starts/updates/ends the hunt Live Activity (local updates only, works with a free team); `endAllStale()`. |

### `GooseChase/Race/` (dormant live leaderboard)
| File | What it does |
|---|---|
| `RaceSession.swift` | `@Observable` standings: merge/sort `PlayerProgress`, host broadcasts leaderboard, players send progress. **Dormant** — `begin` is never called, so every race branch elsewhere is dead at runtime; parked for Phase 2, not removed. |
| `LeaderboardView.swift` | Leaderboard list with rank badges and progress segments (QuarryTheme colors). |

### `GooseChase/Shared/` (wire formats and models; change carefully)
| File | What it does |
|---|---|
| `Models.swift` | SwiftData `Hunt` (title, shareID, hostName, isJoined, bestTime, checkpoints, `isPlayable`) and `Checkpoint` (clue, kind, referencePrints, thumbnail, targetLabel, optional location, `isReady`; Phase 1: `suggestedClearThreshold: Double?`, `referenceLabels: [String]`); `CheckpointKind`. Phase 2: `HuntMode` (standard/location) and `Hunt.modeRaw` (optional, nil = standard); `Checkpoint.isLocationGated` (location hunt + photo + within range + pinned spot) is the only thing play checks `Checkpoint.minReferencePhotos` (default 3, raised to 4/5 by the consistency check) and `effectiveMinimumPhotos`; `isReady` for exactMatch needs that many prints (hunts received from others need 1) |
| `HuntPackage.swift` | Codable/Transferable `HuntPackage` (formatVersion 4) + `CheckpointPackage`, `UTType.quarryHunt` (`com.quarryapp.hunt`), `load(from:)`. `suggestedClearThreshold`/`referenceLabels` are Optional on the wire so older packages still decode.; `CheckpointPackage.hint` is optional so older packages decode. `HuntPackage.mode` optional (formatVersion 5) `CheckpointPackage.minReferencePhotos` optional |
| `RaceMessages.swift` | `PlayerProgress`, `NearbyMessage` (hello/hunt/start/progress/leaderboard), `RoomCode` (make, joinURL, code(from:)), `PlayerIdentity` (UserDefaults id + name). |
| `HuntActivityAttributes.swift` | Live Activity attributes + `ContentState`; preview samples. **In both targets.** |

### `GooseChaseWidgets/` (widget extension)
| File | What it does |
|---|---|
| `GooseChaseWidgetsBundle.swift` | `@main` bundle containing only `HuntLiveActivity`. |
| `QuarryWidgetsLiveActivity.swift` | `HuntLiveActivity`: Lock Screen, Dynamic Island (expanded/compact/minimal), Watch Smart Stack (`.supplementalActivityFamilies([.small])`), `widgetURL quarry://camera`; `HuntProgress`, `ProgressRing`, `ElapsedTimer`, `LockScreenHuntView`; previews. |
| `ActivityGoose.swift` | Static goose drawing for the activity (mirrors Brand colors by hand). |
| `ActivityMascot.swift` | Goose with a push transition between states (respects Reduce Motion / luminance). |
| `ActivityGrass.swift` | Grass shape under the goose. |
| `Info.plist`, `Assets.xcassets` | Extension point config, widget colors. |

## Project settings (`GooseChase.xcodeproj`)
- Deployment target iOS 26.0; `SWIFT_VERSION = 5.0`; app target uses `SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor` and approachable concurrency.
- Generated Info.plist keys: `NSCameraUsageDescription`, `NSLocationWhenInUseUsageDescription` (location is not built yet), `NSSupportsLiveActivities`, display name GooseChase; merged with `GooseChase/Info.plist`.
- Bundle IDs `rgs.Quarry` and `rgs.Quarry.QuarryWidgets` — kept as-is through the rename on purpose.
- Scheme `GooseChase` (and widget scheme `GooseChaseWidgetsExtension`) shared at `GooseChase.xcodeproj/xcshareddata/xcschemes/`.
