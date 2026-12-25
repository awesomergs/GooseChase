//
//  SuggestedThresholdTests.swift  ·  GooseChaseTests
//  Phase 1 step 3: VisionMatcher.suggestedClearThreshold (pure: distances in, threshold out)
//  and MatchPolicy's per-checkpoint resolution in VerifyCameraView. The heuristic itself is a
//  starting point, not a tuned value — the evaluation harness decides whether it helps.
//

import Foundation
import Testing
@testable import GooseChase

@MainActor
@Suite("VisionMatcher.suggestedClearThreshold (pure)")
struct SuggestedThresholdTests {

    @Test("fewer than 2 distances (i.e. fewer than 2 reference prints): nil")
    func needsAtLeastTwoDistances() {
        #expect(VisionMatcher.suggestedClearThreshold(forPairwiseDistances: []) == nil)
    }

    @Test("result always stays within 0.5...0.9")
    func staysInBounds() throws {
        for spread: Float in [0, 0.1, 0.3, 0.45, 0.6, 0.8, 1.0, 2.0] {
            let threshold = VisionMatcher.suggestedClearThreshold(forPairwiseDistances: [spread])
            let value = try #require(threshold)
            #expect((0.5...0.9).contains(value), "spread \(spread) -> \(value)")
        }
    }

    @Test("a tight spread (near-identical references) suggests a stricter (higher) threshold than a wide spread")
    func tighterSpreadSuggestsHigherThreshold() throws {
        let tight = try #require(VisionMatcher.suggestedClearThreshold(forPairwiseDistances: [0.1, 0.12]))
        let wide = try #require(VisionMatcher.suggestedClearThreshold(forPairwiseDistances: [0.7, 0.75]))
        #expect(tight > wide)
    }

    @Test("uses the maximum pairwise distance, not an average")
    func usesMaxNotAverage() throws {
        let withOutlier = try #require(VisionMatcher.suggestedClearThreshold(forPairwiseDistances: [0.1, 0.1, 0.9]))
        let withoutOutlier = try #require(VisionMatcher.suggestedClearThreshold(forPairwiseDistances: [0.1, 0.1]))
        #expect(withOutlier < withoutOutlier)
    }

    @Test("garbage/empty reference prints (not real Vision data) yield nil, not a crash")
    func garbageReferencePrintsYieldNil() {
        #expect(VisionMatcher.suggestedClearThreshold(forReferencePrints: []) == nil)
        #expect(VisionMatcher.suggestedClearThreshold(forReferencePrints: [Data([0x01])]) == nil)
        #expect(VisionMatcher.suggestedClearThreshold(forReferencePrints: [Data([0x01]), Data([0x02])]) == nil)
    }
}

@MainActor
@Suite("VerifyCameraView per-checkpoint threshold resolution")
struct VerifyCameraViewPolicyTests {

    @Test("usePerCheckpointThresholds off: the checkpoint's suggestion is ignored")
    func offIgnoresSuggestion() {
        let cp = Checkpoint(order: 0, clue: "Find the mug", kind: .exactMatch)
        cp.suggestedClearThreshold = 0.6
        let view = VerifyCameraView(checkpoint: cp, onCleared: {})
        #expect(view.effectivePolicy.clearThreshold == MatchPolicy.default.clearThreshold)
    }

    @Test("usePerCheckpointThresholds on with a suggestion: overrides clearThreshold")
    func onUsesSuggestionWhenPresent() {
        let cp = Checkpoint(order: 0, clue: "Find the mug", kind: .exactMatch)
        cp.suggestedClearThreshold = 0.6
        var policy = MatchPolicy.default
        policy.usePerCheckpointThresholds = true
        let view = VerifyCameraView(checkpoint: cp, policy: policy, onCleared: {})
        #expect(view.effectivePolicy.clearThreshold == 0.6)
    }

    @Test("usePerCheckpointThresholds on with no suggestion yet: falls back to the base policy")
    func onFallsBackWithNoSuggestion() {
        let cp = Checkpoint(order: 0, clue: "Find the mug", kind: .exactMatch)
        #expect(cp.suggestedClearThreshold == nil)
        var policy = MatchPolicy.default
        policy.usePerCheckpointThresholds = true
        let view = VerifyCameraView(checkpoint: cp, policy: policy, onCleared: {})
        #expect(view.effectivePolicy.clearThreshold == MatchPolicy.default.clearThreshold)
    }

    @Test("new checkpoints have no suggested threshold until reference photos are saved")
    func newCheckpointHasNoSuggestion() {
        let cp = Checkpoint(order: 0, clue: "", kind: .exactMatch)
        #expect(cp.suggestedClearThreshold == nil)
    }
}
