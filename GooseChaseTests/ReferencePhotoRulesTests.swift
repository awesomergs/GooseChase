//
//  ReferencePhotoRulesTests.swift  ·  GooseChaseTests
//  Phase 2: 3...5 reference photos and the adaptive minimum (leave-one-out self-consistency).
//

import Foundation
import Testing
@testable import GooseChase

@Suite("Reference photo rules (Phase 2)")
struct ReferencePhotoRulesTests {

    // 0.45 -> score 1, 1.0 -> score 0, so with the default 0.85 clear threshold the cutoff
    // distance is 1.0 - 0.85 * 0.55 = 0.5325.
    static let ok: Float = 0.40
    static let bad: Float = 0.80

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

    @Test("a photo fails when its best match scores under the clear threshold")
    func failing() {
        #expect(ReferencePhotoRules.failingIndices(bestDistances: [Self.ok, Self.ok, Self.ok]).isEmpty)
        #expect(ReferencePhotoRules.failingIndices(bestDistances: [Self.ok, Self.bad, Self.ok]) == [1])
        // right at the cutoff distance (score 0.85) still passes; just beyond fails
        #expect(ReferencePhotoRules.failingIndices(bestDistances: [0.53]).isEmpty)
        #expect(ReferencePhotoRules.failingIndices(bestDistances: [0.54]) == [0])
        // honors the policy's clear threshold
        var strict = MatchPolicy.default
        strict.clearThreshold = 0.95
        #expect(ReferencePhotoRules.failingIndices(bestDistances: [0.50], policy: strict) == [0])
    }

    @Test("minimum rises 3 → 4 → 5 on failures, only once enough photos exist, and never past 5")
    func nextMinimum() {
        #expect(ReferencePhotoRules.nextMinimum(current: 3, photoCount: 3, anyFailing: true) == 4)
        #expect(ReferencePhotoRules.nextMinimum(current: 4, photoCount: 4, anyFailing: true) == 5)
        #expect(ReferencePhotoRules.nextMinimum(current: 5, photoCount: 5, anyFailing: true) == 5)
        // nothing failing: unchanged
        #expect(ReferencePhotoRules.nextMinimum(current: 3, photoCount: 3, anyFailing: false) == 3)
        #expect(ReferencePhotoRules.nextMinimum(current: 4, photoCount: 4, anyFailing: false) == 4)   // never lowered
        // fewer photos than the current minimum: the check doesn't escalate yet
        #expect(ReferencePhotoRules.nextMinimum(current: 4, photoCount: 3, anyFailing: true) == 4)
        #expect(ReferencePhotoRules.nextMinimum(current: 3, photoCount: 2, anyFailing: true) == 3)
    }

    @Test("end to end on distances: a consistent set stays at 3, an inconsistent one climbs")
    func endToEnd() {
        let consistent: [[Float]] = [[0, 0.3, 0.4], [0.3, 0, 0.35], [0.4, 0.35, 0]]
        var failing = ReferencePhotoRules.failingIndices(bestDistances: ReferencePhotoRules.leaveOneOutBestDistances(matrix: consistent))
        #expect(ReferencePhotoRules.nextMinimum(current: 3, photoCount: 3, anyFailing: !failing.isEmpty) == 3)

        // photo 2 looks nothing like the others
        let odd: [[Float]] = [[0, 0.3, 0.9], [0.3, 0, 0.8], [0.9, 0.8, 0]]
        failing = ReferencePhotoRules.failingIndices(bestDistances: ReferencePhotoRules.leaveOneOutBestDistances(matrix: odd))
        #expect(failing == [2])
        #expect(ReferencePhotoRules.nextMinimum(current: 3, photoCount: 3, anyFailing: !failing.isEmpty) == 4)

        // a 4th photo that bridges the gap fixes the set, so the minimum stays at 4
        let bridged: [[Float]] = [
            [0, 0.3, 0.9, 0.4],
            [0.3, 0, 0.8, 0.5],
            [0.9, 0.8, 0, 0.45],
            [0.4, 0.5, 0.45, 0],
        ]
        failing = ReferencePhotoRules.failingIndices(bestDistances: ReferencePhotoRules.leaveOneOutBestDistances(matrix: bridged))
        #expect(failing.isEmpty)
        #expect(ReferencePhotoRules.nextMinimum(current: 4, photoCount: 4, anyFailing: !failing.isEmpty) == 4)
    }

    @Test("explanation only appears once the minimum is raised, and says what to do")
    func explanation() {
        #expect(ReferencePhotoRules.explanation(minimum: 3, photoCount: 3) == nil)
        #expect(ReferencePhotoRules.explanation(minimum: 4, photoCount: 3)?.contains("needs 4 photos") == true)
        #expect(ReferencePhotoRules.explanation(minimum: 5, photoCount: 5)?.contains("uses 5 photos") == true)
    }

    @Test("updatedMinimum leaves the minimum alone with fewer than 3 (or undecodable) prints")
    func updatedMinimumGuards() {
        #expect(ReferencePhotoRules.updatedMinimum(forReferencePrints: [], current: 3) == 3)
        #expect(ReferencePhotoRules.updatedMinimum(forReferencePrints: [Data([1]), Data([2])], current: 3) == 3)
        #expect(ReferencePhotoRules.updatedMinimum(forReferencePrints: [Data([1]), Data([2]), Data([3])], current: 4) == 4)
    }
}
