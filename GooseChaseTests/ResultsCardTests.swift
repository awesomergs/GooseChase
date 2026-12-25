//
//  ResultsCardTests.swift  ·  GooseChaseTests
//  Phase 2 step 4: the results card renders outside a window with ImageRenderer. Also writes a
//  sample render to docs/phase2/review/ (gitignored) so it can be eyeballed.
//

import Foundation
import Testing
import UIKit
@testable import GooseChase

@MainActor
@Suite("Results card (Phase 2 step 4)")
struct ResultsCardTests {

    static let sample = ResultsCardData(
        huntTitle: "Birthday Hunt", totalTime: 214, splits: [62, 80, 72],
        hintedIndices: [1], hintPenalty: 30)

    @Test("renders a non-empty image at the card's size × scale")
    func renders() throws {
        let image = try #require(ResultsCardRenderer.image(for: Self.sample, scale: 2))
        #expect(image.size.width == ResultsCardView.size.width)
        #expect(image.size.height == ResultsCardView.size.height)
        #expect(image.pixelSize.width == ResultsCardView.size.width * 2)
    }

    @Test("many checkpoints and no hints still render")
    func manySplits() throws {
        let data = ResultsCardData(huntTitle: "", totalTime: 3725, splits: Array(repeating: 60, count: 12))
        #expect(ResultsCardRenderer.image(for: data, scale: 1) != nil)
    }

    @Test("writes sample renders for review")
    func writesSamples() throws {
        let dir = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("docs/phase2/review", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let long = ResultsCardData(huntTitle: "The Great Dorm Room Expedition", totalTime: 1325,
                                   splits: [90, 120, 60, 200, 45, 300, 80, 30], hintedIndices: [0, 3], hintPenalty: 60)
        for (name, data) in [("results-card-sample.png", Self.sample), ("results-card-long.png", long)] {
            let image = try #require(ResultsCardRenderer.image(for: data))
            try #require(image.pngData()).write(to: dir.appendingPathComponent(name))
        }
    }
}

private extension UIImage {
    var pixelSize: CGSize { CGSize(width: size.width * scale, height: size.height * scale) }
}
