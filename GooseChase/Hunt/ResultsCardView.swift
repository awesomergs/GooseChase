//
//  ResultsCardView.swift  ·  Phase 2 step 4: the shareable results card.
//  A plain, fixed-size view built only from `ResultsCardData` (no session, SwiftData, camera or
//  environment needed), so ImageRenderer can draw it outside a window. HuntFinishedView renders it
//  to a UIImage and shares it with ShareLink. Glass is not used: this is content, not a control.
//

import SwiftUI

/// Everything the card shows, as plain values.
struct ResultsCardData: Equatable {
    var huntTitle: String
    var totalTime: TimeInterval
    var splits: [TimeInterval]
    /// 0-based checkpoint indices that used their hint.
    var hintedIndices: Set<Int>
    var hintPenalty: TimeInterval

    var hintsUsed: Int { hintedIndices.count }

    @MainActor
    init(session: HuntSession) {
        self.huntTitle = session.hunt.title
        self.totalTime = session.totalTime
        self.splits = session.splits
        self.hintedIndices = session.hintedIndices
        self.hintPenalty = session.hintPenaltyTotal
    }

    init(huntTitle: String, totalTime: TimeInterval, splits: [TimeInterval],
         hintedIndices: Set<Int> = [], hintPenalty: TimeInterval = 0) {
        self.huntTitle = huntTitle
        self.totalTime = totalTime
        self.splits = splits
        self.hintedIndices = hintedIndices
        self.hintPenalty = hintPenalty
    }
}

struct ResultsCardView: View {
    static let size = CGSize(width: 360, height: 480)
    /// More rows than this are summarized ("+ N more") so the card keeps its fixed size.
    static let maxSplitRows = 6

    let data: ResultsCardData

    var body: some View {
        ZStack(alignment: .bottom) {
            LinearGradient(colors: [Brand.sky, Brand.skyLight], startPoint: .top, endPoint: .bottom)
            GrassHill().frame(height: 90)

            VStack(spacing: 10) {
                Text("GooseChase")
                    .font(.system(.footnote, design: .rounded).weight(.heavy))
                    .tracking(1.5)
                    .foregroundStyle(.white)
                    .padding(.top, 4)

                // Plain Canvas (no TimelineView) so a still goose draws under ImageRenderer.
                Canvas { context, size in
                    let s = min(size.width / 120, size.height / 100)
                    var c = context
                    c.translateBy(x: (size.width - 120 * s) / 2, y: (size.height - 100 * s) / 2)
                    c.scaleBy(x: s, y: s)
                    GooseDrawing(mood: .celebrate, t: 0).draw(c)
                }
                .frame(width: 120, height: 84)

                VStack(spacing: 6) {
                    Text(data.huntTitle.isEmpty ? "My hunt" : data.huntTitle)
                        .font(.system(.title3, design: .rounded).weight(.bold))
                        .lineLimit(2)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(mmss(data.totalTime))
                        .font(.system(size: 52, weight: .heavy, design: .rounded).monospacedDigit())
                    if data.hintsUsed > 0 {
                        Label("\(data.hintsUsed) \(data.hintsUsed == 1 ? "hint" : "hints") used (+\(mmss(data.hintPenalty)))",
                              systemImage: "lightbulb.fill")
                            .font(.system(.footnote, design: .rounded).weight(.semibold))
                            .foregroundStyle(Brand.textSecondary)
                    }
                    splitRows
                }
                .foregroundStyle(Brand.textPrimary)
                .padding(14)
                .frame(maxWidth: .infinity)
                .background(Brand.surface, in: RoundedRectangle(cornerRadius: Metrics.cardRadius))
                .padding(.horizontal, 18)

                Spacer(minLength: 0)
            }
            .padding(.top, 18)
            .padding(.bottom, 56)
        }
        .frame(width: Self.size.width, height: Self.size.height)
        .clipped()
    }

    private var splitRows: some View {
        VStack(spacing: 3) {
            ForEach(Array(data.splits.prefix(Self.maxSplitRows).enumerated()), id: \.offset) { index, split in
                HStack(spacing: 6) {
                    Text("Checkpoint \(index + 1)")
                    if data.hintedIndices.contains(index) {
                        Image(systemName: "lightbulb.fill").font(.caption2)
                    }
                    Spacer()
                    Text(mmss(split)).monospacedDigit()
                }
                .font(.system(.footnote, design: .rounded))
            }
            if data.splits.count > Self.maxSplitRows {
                Text("+ \(data.splits.count - Self.maxSplitRows) more")
                    .font(.system(.footnote, design: .rounded))
                    .foregroundStyle(Brand.textSecondary)
            }
        }
    }
}

/// Renders the card to a UIImage (3x). Must run on the main actor, as ImageRenderer requires.
@MainActor
enum ResultsCardRenderer {
    static func image(for data: ResultsCardData, scale: CGFloat = 3) -> UIImage? {
        let renderer = ImageRenderer(content: ResultsCardView(data: data))
        renderer.scale = scale
        return renderer.uiImage
    }
}

#Preview {
    ResultsCardView(data: ResultsCardData(
        huntTitle: "Birthday Hunt", totalTime: 214, splits: [62, 80, 72],
        hintedIndices: [1], hintPenalty: 30))
}
