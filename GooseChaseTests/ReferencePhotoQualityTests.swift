//
//  ReferencePhotoQualityTests.swift  ·  GooseChaseTests
//  Phase 1 step 5: creator feedback for bad reference photos. The pure half (xWarning(for: a
//  number)) is fully deterministic and tested directly. The Core Image half (averageLuminance,
//  edgeStrength) doesn't need Vision's CoreML models, so — unlike MatchingEvaluationTests — it's
//  expected to work in any environment; tested here with synthetic images.
//

import Foundation
import Testing
import UIKit
@testable import GooseChase

@MainActor
@Suite("ReferencePhotoQuality (pure checks)")
struct ReferencePhotoQualityPureTests {

    @Test("dark photo warns, normal and bright don't")
    func brightness() {
        #expect(ReferencePhotoQuality.brightnessWarning(forAverageLuminance: 0.05)?.symbol == "moon.fill")
        #expect(ReferencePhotoQuality.brightnessWarning(forAverageLuminance: 0.5) == nil)
        #expect(ReferencePhotoQuality.brightnessWarning(forAverageLuminance: 0.98)?.symbol == "sun.max.fill")
    }

    @Test("low edge strength warns (blurry), higher doesn't")
    func blur() {
        #expect(ReferencePhotoQuality.blurWarning(forEdgeStrength: 0.01) != nil)
        #expect(ReferencePhotoQuality.blurWarning(forEdgeStrength: 0.5) == nil)
    }

    @Test("no salient subject at all warns \"mostly background\"")
    func noSalientSubject() {
        let warning = ReferencePhotoQuality.subjectSizeWarning(forSalientFraction: nil)
        #expect(warning?.symbol == "viewfinder")
    }

    @Test("a tiny salient subject warns \"move closer\"")
    func tinySalientSubject() {
        let warning = ReferencePhotoQuality.subjectSizeWarning(forSalientFraction: 0.01)
        #expect(warning?.symbol == "arrow.up.left.and.arrow.down.right")
    }

    @Test("a reasonably sized subject doesn't warn")
    func normalSalientSubject() {
        #expect(ReferencePhotoQuality.subjectSizeWarning(forSalientFraction: 0.4) == nil)
    }

    @Test("a near-identical reference photo warns")
    func nearDuplicate() {
        #expect(ReferencePhotoQuality.nearDuplicateWarning(forMinDistanceToExisting: 0.02) != nil)
    }

    @Test("a clearly different distance doesn't warn")
    func notADuplicate() {
        #expect(ReferencePhotoQuality.nearDuplicateWarning(forMinDistanceToExisting: 0.6) == nil)
    }

    @Test("no existing references at all: nothing to compare against, no warning")
    func noExistingReferences() {
        #expect(ReferencePhotoQuality.nearDuplicateWarning(forMinDistanceToExisting: nil) == nil)
    }
}

@MainActor
@Suite("ReferencePhotoQuality (Core Image measurements — no CoreML needed)")
struct ReferencePhotoQualityImageTests {

    private func solidImage(_ color: UIColor, size: CGSize = CGSize(width: 256, height: 256)) -> UIImage {
        UIGraphicsImageRenderer(size: size).image { ctx in
            color.setFill()
            ctx.fill(CGRect(origin: .zero, size: size))
        }
    }

    @Test("a black image measures as very dark")
    func darkImageMeasuresDark() throws {
        let luminance = try #require(ReferencePhotoQuality.averageLuminance(of: solidImage(.black)))
        #expect(luminance < 0.1)
    }

    @Test("a white image measures as very bright")
    func brightImageMeasuresBright() throws {
        let luminance = try #require(ReferencePhotoQuality.averageLuminance(of: solidImage(.white)))
        #expect(luminance > 0.9)
    }

    @Test("a flat solid-color image has near-zero edge strength (no detail at all)")
    func solidColorHasLowEdgeStrength() throws {
        let edge = try #require(ReferencePhotoQuality.edgeStrength(of: solidImage(.gray)))
        #expect(edge < 0.1)
    }

    @Test("a checkerboard (lots of hard edges) has higher edge strength than a solid color")
    func checkerboardHasHigherEdgeStrengthThanSolid() throws {
        let size = CGSize(width: 256, height: 256)
        let checkerboard = UIGraphicsImageRenderer(size: size).image { ctx in
            let squares = 8
            let step = size.width / CGFloat(squares)
            for row in 0..<squares {
                for col in 0..<squares {
                    ((row + col).isMultiple(of: 2) ? UIColor.black : UIColor.white).setFill()
                    ctx.fill(CGRect(x: CGFloat(col) * step, y: CGFloat(row) * step, width: step, height: step))
                }
            }
        }
        let checkerEdge = try #require(ReferencePhotoQuality.edgeStrength(of: checkerboard))
        let solidEdge = try #require(ReferencePhotoQuality.edgeStrength(of: solidImage(.gray)))
        #expect(checkerEdge > solidEdge)
    }
}
