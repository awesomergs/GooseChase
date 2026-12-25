# GooseChaseTests

Unit tests for the pure logic in the app, written with **Swift Testing** (`import Testing`, `@testable import GooseChase`). They need no camera, SwiftData container, MultipeerConnectivity or ActivityKit request, so they run in the Simulator in a few seconds.

**Status:** the `GooseChaseTests` target exists and is wired into the `GooseChase` scheme's Test action. All tests pass, 0 known issues.

| File | Covers |
|---|---|
| `RoomCodeTests.swift` | `RoomCode.make()`, alphabet, `joinURL(_:)`, `code(from:)` with valid, lowercase, wrong-scheme/host and malformed links |
| `VisionMatcherScoreTests.swift` | `VisionMatcher.score(forDistance:)`: bounds, monotonicity, strong/weak cut-offs, the 0.85 clear threshold (distance 0.5325), custom thresholds, NaN |
| `HuntPackageTests.swift` (also Phase 2 hint tests: package round-trip, old packages, session split/total math) | `HuntPackage` JSON round-trip, `load(from:)`, `UTType.quarryHunt`; `NearbyMessage` round-trip for every case |
| `HelperTests.swift` | `mmss(_:)`, `ordinal(_:)`, `CheckpointKind` raw values, Live Activity `ContentState` round-trip and 4 KB budget |
| `CheckpointModelTests.swift` | `Checkpoint.isReady`, `kind`, `coordinate`, defaults (model objects without a container) |
| `RaceSessionTests.swift` | `RaceSession.sorted(_:)`, `LeaderboardRow.format` (delete if you remove `GooseChase/Race/`) |
| `AppContractTests.swift` | `quarry://` scheme and Bonjour service in Info.plist, `NearbySession.serviceType`, `PlayerIdentity.id` (needs a hosted target) |
| `ThemeContrastTests.swift` | WCAG contrast ratios (4.5:1 body / 3:1 large) for every `Brand` text/background pair used on cards, pills and the main button; documents the deliberate white-on-sky exception |
| `CameraVerificationTests.swift` | `VerifyCameraView`/`CameraCaptureView`'s `VerificationMode`: object checkpoints are never blocked (the Phase 1 bug fix), exactMatch blocking is unchanged |
| `MatchPipelineTests.swift` | `MatchPolicy.default` reproduces Phase 0's hardcoded constants exactly; `MatchPipeline.evaluateExactMatch`/`evaluateObject`'s pure/no-image-needed cases |
| `SuggestedThresholdTests.swift` | `VisionMatcher.suggestedClearThreshold` (pure, distances in); `VerifyCameraView`'s per-checkpoint policy resolution |
| `ReferencePhotoQualityTests.swift` | `ReferencePhotoQuality`'s pure warning thresholds, plus its Core Image measurements (brightness, edge strength) against synthetic images — no CoreML needed, unlike feature prints/classification |
| `ReferenceAngleAdviceTests.swift` | `ReferenceAngleAdvice` thresholds (in-between vs near-duplicate nudges, edges, photo cap) |
| `ResultsCardTests.swift` | `ResultsCardRenderer` draws the card via ImageRenderer (size, many splits); also writes sample PNGs to `docs/phase2/review/` |
| `LocationGeofenceTests.swift` | Pure geofence rules: haversine, required-only-with-pin, range edges, weak signal vs out of range, denied, radius clamp, messages |
| `ReferencePhotoRulesTests.swift` | 3...5 photo limits, leave-one-out distances, failing photos, stateless 3/4/5 minimum (rises and falls on add/remove), separate consistency cutoff, explanation text |
| `MatchingEvaluationTests.swift` | The Phase 1 evaluation harness itself: skips cleanly with no `EvalData/`, runs end-to-end on a synthetic mini-dataset, detects when this environment can't run Vision/CoreML at all and degrades gracefully instead of failing (see its `visionIsAvailable` doc comment) |

## Run from Xcode

1. Open `GooseChase.xcodeproj`.
2. Pick any iPhone Simulator as the run destination.
3. Press **⌘U**.

## Run from Terminal

```sh
xcodebuild test \
  -project GooseChase.xcodeproj -scheme GooseChase \
  -destination 'platform=iOS Simulator,name=iPhone 17' \
  CODE_SIGNING_ALLOWED=NO
```

Change the simulator name to one you have (`xcrun simctl list devices available`). CI doesn't hard-code a name — it picks the first available iPhone simulator on the runner at the time (see `.github/workflows/ci.yml`).

If `CheckpointModelTests` crashes on your SDK (creating `@Model` objects without a container), delete that file or wrap it in an in-memory `ModelContainer`.

## Adding tests

- Keep tests pure: pass values in, check values out. Anything that needs the camera, a real `ModelContainer`, nearby networking or a running Live Activity belongs in a UI test or a manual checklist.
- Mark suites `@MainActor`: the app target uses MainActor as its default isolation, so most app types are main-actor isolated.
- Name files `<Thing>Tests.swift`; one `@Suite` per type.
