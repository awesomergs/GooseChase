//
//  HuntFinishedView.swift  ·  OWNER: Person B (hunt flow)
//  The finish screen: total time, per-checkpoint split times, and either the live
//  leaderboard (when racing) or a thumbnail grid of the cleared checkpoints.
//  Presented by PlayView when session.isFinished.
//

import SwiftUI

struct HuntFinishedView: View {
    let session: HuntSession
    let onDone: () -> Void

    @State private var cardImage: UIImage?

    private let columns = [GridItem(.adaptive(minimum: 90), spacing: 12)]

    var body: some View {
        VStack(spacing: 16) {
            GooseView(mood: .celebrate)
                .frame(height: 120)
            Text("Hunt complete!")
                .font(.largeTitle.bold())
            Text(mmss(session.totalTime))
                .font(.system(size: 56, weight: .heavy, design: .rounded).monospacedDigit())
                .contentTransition(.numericText())

            if session.hintsUsed > 0 {
                Label("\(session.hintsUsed) \(session.hintsUsed == 1 ? "hint" : "hints") used (+\(mmss(session.hintPenaltyTotal)))",
                      systemImage: "lightbulb.fill")
                    .font(.subheadline.weight(.semibold))
            }

            ScrollView {
                splitTimes
                    .brandCard(.onSky)

                if RaceSession.shared.isActive {
                    LeaderboardView()
                        .frame(minHeight: 240)
                        .padding(.top, 8)
                } else {
                    LazyVGrid(columns: columns, spacing: 12) {
                        ForEach(session.checkpoints) { cp in
                            thumbnail(for: cp.thumbnail)
                        }
                    }
                    .padding(.top, 12)
                }
            }
            .scrollIndicators(.hidden)

            if let cardImage {
                ShareLink(
                    item: Image(uiImage: cardImage),
                    preview: SharePreview("\(session.hunt.title) results", image: Image(uiImage: cardImage))
                ) {
                    Label("Share results", systemImage: "square.and.arrow.up")
                        .font(.subheadline.weight(.semibold))
                        .padding(.horizontal, 6)
                }
                .buttonStyle(.glass)
            }

            Button {
                onDone()
            } label: {
                Text("Done")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
            }
            .gooseProminent()
        }
        .padding(24)
        .foregroundStyle(.white)
        .background(SkyBackground(grassHeight: 100))
        .fontDesign(.rounded)
        .task { cardImage = ResultsCardRenderer.image(for: ResultsCardData(session: session)) }
    }

    /// A row per checkpoint with the time spent on it.
    private var splitTimes: some View {
        VStack(spacing: 8) {
            ForEach(Array(session.checkpoints.enumerated()), id: \.element.id) { index, _ in
                HStack {
                    Label("Checkpoint \(index + 1)", systemImage: "checkmark.circle.fill")
                        .symbolRenderingMode(.palette)
                        .foregroundStyle(Brand.textPrimary, Brand.success)
                    Spacer()
                    if session.usedHint(at: index) {
                        Image(systemName: "lightbulb.fill")
                            .foregroundStyle(Brand.textSecondary)
                            .accessibilityLabel("Hint used")
                    }
                    if session.splits.indices.contains(index) {
                        Text(mmss(session.splits[index]))
                            .monospacedDigit()
                            .foregroundStyle(Brand.textPrimary)
                    }
                }
                .font(.subheadline)
            }
        }
    }

    @ViewBuilder
    private func thumbnail(for data: Data?) -> some View {
        if let data, let image = UIImage(data: data) {
            Image(uiImage: image)
                .resizable()
                .scaledToFill()
                .frame(width: 90, height: 90)
                .clipShape(RoundedRectangle(cornerRadius: 16))
                .overlay(RoundedRectangle(cornerRadius: 16).stroke(.white, lineWidth: 3))
        } else {
            Image(systemName: "photo")
                .foregroundStyle(.white)
                .frame(width: 90, height: 90)
                .background(Brand.skyDeep, in: RoundedRectangle(cornerRadius: 16))
        }
    }
}

#Preview {
    let hunt = Hunt(title: "Birthday Hunt")
    hunt.checkpoints = [
        Checkpoint(order: 0, clue: "Find the red balloon by the door", kind: .exactMatch),
        Checkpoint(order: 1, clue: "Look where the cake is hiding", kind: .exactMatch),
    ]
    let session = HuntSession(hunt: hunt)
    session.start()
    session.clearCurrent()
    session.advance()
    session.clearCurrent()
    session.advance()
    return HuntFinishedView(session: session) {}
}
