//
//  PlayView.swift  ·  OWNER: Person B (hunt flow)
//  The play experience: clue screen → camera → cleared screen → next clue → finished.
//  Extracted from ContentView. Keeps the quarry://camera deep link.
//
//  Race additions:
//    • startAt: Date? — when non-nil, shows a 3-2-1 countdown overlay and calls
//      session.start() only when the clock reaches that date (for synced race starts).
//      Nil = solo; caller already called session.start() before presenting this view.
//    • list.number leaderboard button in the top bar (shown when a race is active).
//    • "You're Nth" rank pill under the progress bar (shown when racing).
//
//  The cleared and finished screens live in CheckpointClearedView.swift and
//  HuntFinishedView.swift; they reuse the module-level mmss / ordinal helpers below.
//

import SwiftUI
import SwiftData

// Lets ContentView present a HuntSession with .fullScreenCover(item:).
extension HuntSession: Identifiable {}

struct PlayView: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @Bindable var session: HuntSession
    /// Synced start time for a race. Nil for solo play (session.start() was already
    /// called by the presenter). When non-nil, a 3-2-1 countdown is shown and
    /// session.start() is called at this time.
    var startAt: Date? = nil
    let onClose: () -> Void

    @State private var cameraCheckpoint: Checkpoint?
    @State private var showLeaderboard = false
    @State private var confirmingHint = false
    /// Phase 2 step 5: live location, only running on a checkpoint that requires it.
    @State private var tracker = LocationTracker()
    /// Current countdown number (3, 2, 1). Nil when not counting down.
    @State private var countdown: Int? = nil

    var body: some View {
        Group {
            if session.isFinished {
                HuntFinishedView(session: session, onDone: onClose)
            } else if session.isAwaitingAdvance {
                CheckpointClearedView(session: session)
            } else {
                playScreen
            }
        }
        .background(Brand.canvas)
        .sensoryFeedback(.success, trigger: session.lastClearedNumber)
        .fullScreenCover(item: $cameraCheckpoint) { cp in
            VerifyCameraView(checkpoint: cp) {
                // Close the camera instantly (no slide-away animation) so the
                // "Next clue" button on the cleared screen responds right away.
                var transaction = Transaction()
                transaction.disablesAnimations = true
                withTransaction(transaction) { cameraCheckpoint = nil }
                session.clearCurrent()
            }
        }
        // Tapping the Live Activity / Dynamic Island opens quarry://camera.
        .onOpenURL { url in
            if url.host == "camera" { openCamera() }
        }
        .sheet(isPresented: $showLeaderboard) {
            NavigationStack { LeaderboardView() }
        }
        // 3-2-1 countdown overlay for synced race starts.
        .overlay {
            if let n = countdown {
                RaceCountdownView(count: n)
            }
        }
        .task { await runCountdown() }
        .task(id: session.currentIndex) { updateTracking() }
        .onDisappear { tracker.stop() }
        .fontDesign(.rounded)
    }

    // MARK: Countdown

    /// Runs the 3-2-1 countdown when startAt is set, then calls session.start().
    /// For solo play (startAt == nil) this exits immediately — the caller already started.
    private func runCountdown() async {
        guard let startAt else { return }

        // If the start time has already passed (e.g. slight delay presenting the view),
        // just start immediately.
        guard startAt > .now else {
            session.start()
            return
        }

        // Tick down each second, showing the ceiling integer distance.
        var secondsLeft = max(1, Int(startAt.timeIntervalSinceNow.rounded(.up)))
        countdown = secondsLeft
        while secondsLeft > 1 {
            try? await Task.sleep(for: .seconds(1))
            secondsLeft -= 1
            countdown = secondsLeft
        }

        // Sleep any residual sub-second time before the exact start.
        let residual = startAt.timeIntervalSinceNow
        if residual > 0 {
            try? await Task.sleep(for: .seconds(residual))
        }

        countdown = nil
        session.start()
    }

    // MARK: Clue screen

    private var playScreen: some View {
        VStack(spacing: 18) {
            topBar
            progressBar
            rankPill
            StatusPill { Text("Checkpoint \(session.progressText)") }
            clueCard
            hintSection
            locationSection
            Spacer()
            HStack {
                GooseView(mood: .waiting)
                    .frame(height: 96)
                Spacer()
            }
            Button {
                openCamera()
            } label: {
                Label("Snap it", systemImage: "camera.fill")
                    .font(.headline)
                    .frame(maxWidth: .infinity, minHeight: 32)
                    .foregroundStyle(Brand.ink)
            }
            .gooseProminent()
            .disabled(!canOpenCamera)
        }
        .padding(24)
        .foregroundStyle(.white)
        .background(SkyBackground(grassHeight: 150))
    }

    private var topBar: some View {
        GlassEffectContainer {
            HStack {
                Button {
                    session.quit()
                    onClose()
                } label: {
                    Image(systemName: "xmark")
                        .font(.headline)
                        .frame(width: 22, height: 22)
                }
                .buttonStyle(.glass)
                .buttonBorderShape(.circle)
                .accessibilityLabel("End hunt")

                Spacer()

                StatusPill { Text(session.startDate, style: .timer) }

                if RaceSession.shared.isActive {
                    Button {
                        showLeaderboard = true
                    } label: {
                        Image(systemName: "list.number")
                            .font(.headline)
                    }
                    .buttonStyle(.glass)
                    .padding(.leading, 8)
                    .accessibilityLabel("Leaderboard")
                }
            }
        }
    }

    private var progressBar: some View {
        CheckpointProgressBar(cleared: session.currentIndex, total: session.checkpoints.count, style: .onSky)
    }

    /// Rank pill shown below the progress bar during a race.
    @ViewBuilder
    private var rankPill: some View {
        if RaceSession.shared.isActive, let rank = RaceSession.shared.myRank {
            Text("You're \(ordinal(rank))")
                .font(.caption.weight(.semibold))
                .foregroundStyle(Brand.ink)
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(Brand.orange, in: Capsule())
                .animation(.spring(duration: 0.3), value: rank)
        }
    }

    // MARK: Location checkpoints (Phase 2 step 5)

    /// The current checkpoint, only when it must be cleared in range (needs a pinned spot too).
    private var locationGated: Checkpoint? {
        guard let cp = session.current,
              LocationGeofence.isRequired(requiresLocation: cp.requiresLocation, hasCoordinate: cp.coordinate != nil)
        else { return nil }
        return cp
    }

    private var canOpenCamera: Bool {
        guard let cp = locationGated else { return true }
        return tracker.status(for: cp).allowsClearing
    }

    private func openCamera() {
        guard canOpenCamera else { return }
        cameraCheckpoint = session.current
    }

    private func updateTracking() {
        if locationGated != nil { tracker.start() } else { tracker.stop() }
    }

    @ViewBuilder
    private var locationSection: some View {
        if let cp = locationGated {
            let status = tracker.status(for: cp)
            Label(LocationGeofence.message(for: status),
                  systemImage: status.allowsClearing ? "location.fill" : "location")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Brand.textPrimary)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                .brandCard(.onSky)
                .accessibilityElement(children: .combine)
        }
    }

    /// Phase 2 step 3: optional hint. Revealing costs +30 s, so it needs a confirmation.
    @ViewBuilder
    private var hintSection: some View {
        if let hint = session.current?.trimmedHint {
            if session.isCurrentHintRevealed {
                VStack(spacing: 6) {
                    Label("Hint (+\(Int(HuntSession.hintPenalty)) s)", systemImage: "lightbulb.fill")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Brand.textSecondary)
                    Text(hint)
                        .font(.body)
                        .foregroundStyle(Brand.textPrimary)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
                .brandCard(.onSky)
            } else {
                Button {
                    confirmingHint = true
                } label: {
                    Label("Hint", systemImage: "lightbulb")
                        .font(.subheadline.weight(.semibold))
                        .padding(.horizontal, 6)
                }
                .buttonStyle(.glass)
                .accessibilityHint("Reveals a hint and adds \(Int(HuntSession.hintPenalty)) seconds to your time")
                .confirmationDialog("Reveal the hint?", isPresented: $confirmingHint, titleVisibility: .visible) {
                    Button("Reveal hint (+\(Int(HuntSession.hintPenalty)) s)") { session.useHint() }
                    Button("Keep guessing", role: .cancel) {}
                } message: {
                    Text("It adds \(Int(HuntSession.hintPenalty)) seconds to your time for this checkpoint.")
                }
            }
        }
    }

    private var clueCard: some View {
        VStack(spacing: 8) {
            Text("Clue")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Brand.textSecondary)
            Text(session.current?.clue ?? "")
                .font(.title2.weight(.bold))
                .foregroundStyle(Brand.textPrimary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .brandCard(.onSky)
    }
}

// MARK: - Race countdown overlay

private struct RaceCountdownView: View {
    let count: Int

    var body: some View {
        ZStack {
            SkyBackground(grassHeight: 120)
            VStack(spacing: 12) {
                Text("\(count)")
                    .font(.system(size: 130, weight: .black, design: .rounded))
                    .foregroundStyle(.white)
                    .contentTransition(.numericText(countsDown: true))
                    .animation(.spring(duration: 0.35), value: count)
                Text("Get ready!")
                    .font(.title2.weight(.bold))
                    .foregroundStyle(.white)
                GooseView(mood: .running)
                    .frame(height: 110)
                    .padding(.top, 24)
            }
        }
        .sensoryFeedback(.impact(weight: .medium), trigger: count)
    }
}

// MARK: - Helpers
// Shared by PlayView, CheckpointClearedView and HuntFinishedView.

/// Formats a duration as m:ss.
func mmss(_ interval: TimeInterval) -> String {
    let total = Int(interval.rounded())
    return String(format: "%d:%02d", total / 60, total % 60)
}

/// Returns "1st", "2nd", "3rd", "4th", etc.
func ordinal(_ n: Int) -> String {
    let suffix: String
    if (11...13).contains(n % 100) {
        suffix = "th"
    } else {
        switch n % 10 {
        case 1: suffix = "st"
        case 2: suffix = "nd"
        case 3: suffix = "rd"
        default: suffix = "th"
        }
    }
    return "\(n)\(suffix)"
}

#Preview {
    let hunt = Hunt(title: "Birthday Hunt")
    hunt.checkpoints = [
        Checkpoint(order: 0, clue: "Find the red balloon by the door", kind: .exactMatch),
        Checkpoint(order: 1, clue: "Look where the cake is hiding", kind: .exactMatch),
        Checkpoint(order: 2, clue: "The last gift is under the table", kind: .exactMatch),
    ]
    return PlayView(session: HuntSession(hunt: hunt)) {}
}
