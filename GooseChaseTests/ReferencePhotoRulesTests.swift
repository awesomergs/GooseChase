//
//  ReferencePhotoRulesTests.swift  ·  GooseChaseTests
//  Phase 2: 3...5 reference photos and the adaptive minimum (leave-one-out self-consistency).
//

import Foundation
import Testing
@testable import GooseChase

@Suite("Reference photo rules (Phase 2)")
struct ReferencePhotoRulesTests {

    // Score curve: 0.45 -> 1, 1.0 -> 0. consistencyThreshold 0.70 -> cutoff distance
    // 1.0 - 0.70 * 0.55 = 0.615; the 0.85 clear threshold would be 0.5325.
    static let ok: Float = 0.40
    static let bad: Float = 0.80

    @Test("the consistency cutoff is its own policy value, separate from the clear threshold")
    func ownCutoff() {
        #expect(MatchPolicy.default.consistencyThreshold == 0.70)
        #expect(MatchPolicy.default.clearThreshold == 0.85)
    }

    @Test("limits are 3 and 5; stored minimums are clamped into range")
    func limits() {
        #expect(ReferencePhotoRules.baseMinimum == 3)
        #expect(ReferencePhotoRules.maximum == 5)
        #expect(ReferencePhotoRules.effectiveMinimum(stored: 0) == 3)
        #expect(ReferencePhotoRules.effectiveMinimum(stored: 1) == 3)
        #expect(ReferencePhotoRules.effectiveMinimum(stored: 4) == 4)
        #expect(ReferencePhotoRules.effectiveMinimum(stored: 9) == 5)
    }

    @Test("leave-one-out takes each photo's closest other photo")
    func leaveOneOut() {
        let m: [[Float]] = [
            [0.0, 0.3, 0.9],
            [0.3, 0.0, 0.6],
            [0.9, 0.6, 0.0],
        ]
        #expect(ReferencePhotoRules.leaveOneOutBestDistances(matrix: m) == [0.3, 0.3, 0.6])
        #expect(ReferencePhotoRules.leaveOneOutBestDistances(matrix: [[0]]) == [])
        #expect(ReferencePhotoRules.leaveOneOutBestDistances(matrix: []) == [])
    }

    @Test("a photo fails when its best match scores under the consistency threshold (0.70)")
    func failing() {
        #expect(ReferencePhotoRules.failingIndices(bestDistances: [Self.ok, Self.ok, Self.ok]).isEmpty)
        #expect(ReferencePhotoRules.failingIndices(bestDistances: [Self.ok, Self.bad, Self.ok]) == [1])
        // 0.60 would fail the 0.85 clear bar (cutoff 0.5325) but passes the 0.70 cutoff (0.615)
        #expect(ReferencePhotoRules.failingIndices(bestDistances: [0.60]).isEmpty)
        #expect(ReferencePhotoRules.failingIndices(bestDistances: [0.60], threshold: MatchPolicy.default.clearThreshold) == [0])
        #expect(ReferencePhotoRules.failingIndices(bestDistances: [0.62]) == [0])
        // honors the policy's consistency threshold
        var strict = MatchPolicy.default
        strict.consistencyThreshold = 0.95
        #expect(ReferencePhotoRules.failingIndices(bestDistances: [0.50], policy: strict) == [0])
    }

    @Test("minimum is recomputed from the current photos: rises with a failure, falls when fixed")
    func recomputedMinimum() {
        #expect(ReferencePhotoRules.minimum(photoCount: 3, anyFailing: true) == 4)
        #expect(ReferencePhotoRules.minimum(photoCount: 4, anyFailing: true) == 5)
        #expect(ReferencePhotoRules.minimum(photoCount: 5, anyFailing: true) == 5)
        #expect(ReferencePhotoRules.minimum(photoCount: 3, anyFailing: false) == 3)
        #expect(ReferencePhotoRules.minimum(photoCount: 4, anyFailing: false) == 3)   // can go back down
        #expect(ReferencePhotoRules.minimum(photoCount: 5, anyFailing: false) == 3)
        // fewer than 3 photos: base minimum, whatever the distances say
        #expect(ReferencePhotoRules.minimum(photoCount: 2, anyFailing: true) == 3)
        #expect(ReferencePhotoRules.minimum(photoCount: 0, anyFailing: false) == 3)
    }

    private func minimum(for matrix: [[Float]]) -> Int {
        let failing = ReferencePhotoRules.failingIndices(bestDistances: ReferencePhotoRules.leaveOneOutBestDistances(matrix: matrix))
        return ReferencePhotoRules.minimum(photoCount: matrix.count, anyFailing: !failing.isEmpty)
    }

    @Test("add and remove sequence on distances: 3 consistent → 3; odd one → 4; bridge → 3; remove bridge → 4; remove odd → 3")
    func addRemoveSequence() {
        let consistent: [[Float]] = [[0, 0.3, 0.4], [0.3, 0, 0.35], [0.4, 0.35, 0]]
        #expect(minimum(for: consistent) == 3)

        let odd: [[Float]] = [[0, 0.3, 0.9], [0.3, 0, 0.8], [0.9, 0.8, 0]]
        #expect(minimum(for: odd) == 4)

        let bridged: [[Float]] = [
            [0, 0.3, 0.9, 0.4],
            [0.3, 0, 0.8, 0.5],
            [0.9, 0.8, 0, 0.45],
            [0.4, 0.5, 0.45, 0],
        ]
        #expect(minimum(for: bridged) == 3)   // the extra angle fixed it: back down

        // removing the bridge photo brings the odd set back
        #expect(minimum(for: odd) == 4)
        // removing the odd photo leaves a consistent set
        #expect(minimum(for: consistent) == 3)

        // a 4th photo that doesn't help pushes it to 5
        let stillOdd: [[Float]] = [
            [0, 0.3, 0.9, 0.3],
            [0.3, 0, 0.8, 0.3],
            [0.9, 0.8, 0, 0.9],
            [0.3, 0.3, 0.9, 0],
        ]
        #expect(minimum(for: stillOdd) == 5)
    }

    @Test("explanation only appears once the minimum is raised, and says what to do")
    func explanation() {
        #expect(ReferencePhotoRules.explanation(minimum: 3, photoCount: 3) == nil)
        #expect(ReferencePhotoRules.explanation(minimum: 4, photoCount: 3)?.contains("needs 4 photos") == true)
        #expect(ReferencePhotoRules.explanation(minimum: 5, photoCount: 5)?.contains("uses 5 photos") == true)
    }

    @Test("recomputedMinimum is the base 3 with fewer than 3 (or undecodable) prints")
    func recomputedMinimumGuards() {
        #expect(ReferencePhotoRules.recomputedMinimum(forReferencePrints: []) == 3)
        #expect(ReferencePhotoRules.recomputedMinimum(forReferencePrints: [Data([1]), Data([2])]) == 3)
        #expect(ReferencePhotoRules.recomputedMinimum(forReferencePrints: [Data([1]), Data([2]), Data([3])]) == 3)
    }
}
