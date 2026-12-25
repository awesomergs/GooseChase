//
//  ReferenceAngleAdviceTests.swift  ·  GooseChaseTests
//  Phase 2 step 2: the thresholds behind the checkpoint editor's angle nudges.
//

import Testing
@testable import GooseChase

@Suite("Reference angle advice (Phase 2 step 2)")
struct ReferenceAngleAdviceTests {

    @Test("fewer than two photos or no distances: no advice")
    func tooFew() {
        #expect(ReferenceAngleAdvice.advice(forPairwiseDistances: [], photoCount: 0) == nil)
        #expect(ReferenceAngleAdvice.advice(forPairwiseDistances: [], photoCount: 1) == nil)
        #expect(ReferenceAngleAdvice.advice(forPairwiseDistances: [0.9], photoCount: 1) == nil)
    }

    @Test("comfortable spread: no advice")
    func healthy() {
        #expect(ReferenceAngleAdvice.advice(forPairwiseDistances: [0.4], photoCount: 2) == nil)
        #expect(ReferenceAngleAdvice.advice(forPairwiseDistances: [0.3, 0.5, 0.6], photoCount: 3) == nil)
    }

    @Test("very different photos with room: suggests in-between angles")
    func farWithRoom() {
        let mid = ReferenceAngleAdvice.advice(forPairwiseDistances: [0.80], photoCount: 2)
        #expect(mid?.kind == .addInBetween(count: 1))
        let high = ReferenceAngleAdvice.advice(forPairwiseDistances: [0.95], photoCount: 2)
        #expect(high?.kind == .addInBetween(count: 2))
    }

    @Test("threshold edges")
    func edges() {
        #expect(ReferenceAngleAdvice.advice(forPairwiseDistances: [0.7499], photoCount: 2) == nil)
        #expect(ReferenceAngleAdvice.advice(forPairwiseDistances: [0.75], photoCount: 2)?.kind == .addInBetween(count: 1))
        #expect(ReferenceAngleAdvice.advice(forPairwiseDistances: [0.90], photoCount: 2)?.kind == .addInBetween(count: 2))
    }

    @Test("in-between count never exceeds the free slots; none when full (5 photos)")
    func roomLimited() {
        #expect(ReferenceAngleAdvice.advice(forPairwiseDistances: [0.95, 0.9, 0.9], photoCount: 5) == nil)
        #expect(ReferenceAngleAdvice.advice(forPairwiseDistances: [0.95, 0.9, 0.9], photoCount: 3)?.kind == .addInBetween(count: 2))
        // 4 photos leaves exactly 1 free slot, so the count is capped at 1
        #expect(ReferenceAngleAdvice.advice(forPairwiseDistances: [1.2], photoCount: 4)?.kind == .addInBetween(count: 1))
    }

    @Test("near-duplicates suggest a different side, and take priority")
    func duplicates() {
        #expect(ReferenceAngleAdvice.advice(forPairwiseDistances: [0.05], photoCount: 2)?.kind == .tryDifferentSide)
        #expect(ReferenceAngleAdvice.advice(forPairwiseDistances: [0.05, 0.9, 0.9], photoCount: 3)?.kind == .tryDifferentSide)
        #expect(ReferenceAngleAdvice.advice(forPairwiseDistances: [0.12], photoCount: 2) == nil)
    }

    @Test("duplicate threshold agrees with the photo-quality warning")
    func agreesWithQualityWarning() {
        #expect(ReferenceAngleAdvice.nearDuplicateThreshold == 0.12)
        #expect(ReferencePhotoQuality.nearDuplicateWarning(forMinDistanceToExisting: 0.12) == nil)
    }
}
