//
//  MatchPipelineTests.swift  ·  GooseChaseTests
//  MatchPolicy.default must reproduce Phase 0's hardcoded matching behavior exactly (strong
//  0.45, weak 1.0, clear at 0.85), since every new Phase 1 signal is supposed to be off by
//  default. MatchPipeline.evaluate{ExactMatch,Object} are the pure functions CameraSession and
//  the evaluation harness both call.
//

import Foundation
import Testing
import UIKit
@testable import GooseChase

@MainActor
@Suite("MatchPolicy defaults match Phase 0's hardcoded behavior")
struct MatchPolicyTests {
    @Test("default policy reproduces the old hardcoded constants")
    func defaultsUnchanged() {
        let policy = MatchPolicy.default
        #expect(policy.strong == 0.45)
        #expect(policy.weak == 1.0)
        #expect(policy.clearThreshold == 0.85)
        #expect(policy.usePerCheckpointThresholds == false)
        #expect(policy.useClassificationSignal == false)
        #expect(policy.labelBoost == 0.05)
        #expect(policy.labelBoostFloor == 0.70)
    }
}

@MainActor
@Suite("Label boost (Phase 2 step 1)")
struct LabelBoostTests {
    private var on: MatchPolicy { var p = MatchPolicy.default; p.useClassificationSignal = true; return p }

    @Test("boost applies when labels overlap and score >= floor")
    func boostApplies() {
        #expect(abs(MatchPipeline.boostedScore(baseScore: 0.80, labelOverlap: true, policy: on) - 0.85) < 1e-9)
        #expect(abs(MatchPipeline.boostedScore(baseScore: 0.70, labelOverlap: true, policy: on) - 0.75) < 1e-9)
    }

    @Test("boost is capped at 1.0")
    func capped() {
        #expect(MatchPipeline.boostedScore(baseScore: 0.98, labelOverlap: true, policy: on) == 1.0)
    }

    @Test("no boost below the floor, without overlap, or with classification off")
    func noBoost() {
        #expect(MatchPipeline.boostedScore(baseScore: 0.69, labelOverlap: true, policy: on) == 0.69)
        #expect(MatchPipeline.boostedScore(baseScore: 0.80, labelOverlap: false, policy: on) == 0.80)
        #expect(MatchPipeline.boostedScore(baseScore: 0.80, labelOverlap: nil, policy: on) == 0.80)
        #expect(MatchPipeline.boostedScore(baseScore: 0.80, labelOverlap: true, policy: .default) == 0.80)
    }

    @Test("labels never lower a score, even with a negative boost configured")
    func neverLowers() {
        var p = on
        p.labelBoost = -0.5
        for base in stride(from: 0.0, through: 1.0, by: 0.05) {
            for overlap in [true, false, nil] as [Bool?] {
                #expect(MatchPipeline.boostedScore(baseScore: base, labelOverlap: overlap, policy: p) >= base)
            }
        }
    }

    @Test("default policy never classifies or boosts")
    func defaultResultUnboosted() throws {
        let result = try MatchPipeline.evaluateExactMatch(photo: UIImage(), referencePrints: [])
        #expect(result.labelOverlap == nil)
        #expect(result.boosted == false)
        #expect(result.score == result.baseScore)
    }
}

@MainActor
@Suite("MatchPipeline (pure, no camera/Vision image needed for these cases)")
struct MatchPipelineTests {

    @Test("evaluateExactMatch with no reference prints: greatestFiniteMagnitude distance, score 0, never cleared")
    func noReferencePrintsNeverClears() throws {
        // bestDistance returns .greatestFiniteMagnitude before it ever touches the image when
        // references is empty, so a blank UIImage is safe here (mirrors VisionMatcherScoreTests).
        let result = try MatchPipeline.evaluateExactMatch(photo: UIImage(), referencePrints: [])
        #expect(result.distance == .greatestFiniteMagnitude)
        #expect(result.score == 0)
        #expect(result.cleared == false)
    }

    @Test("evaluateExactMatch respects a custom clearThreshold")
    func customClearThreshold() throws {
        var policy = MatchPolicy.default
        policy.clearThreshold = 1.1   // impossible to reach: score tops out at 1
        let result = try MatchPipeline.evaluateExactMatch(photo: UIImage(), referencePrints: [], policy: policy)
        #expect(result.cleared == false)
    }

    @Test("evaluateObject: without classification, any photo clears (the Phase 1 step 1 interim fix)")
    func objectAlwaysClearsWithoutClassification() {
        let result = MatchPipeline.evaluateObject(photo: UIImage(), targetLabel: "ball")
        #expect(result.cleared == true)
    }

    @Test("evaluateObject: same result regardless of target label text", arguments: ["", "bicycle", "anything"])
    func objectClearsRegardlessOfLabel(targetLabel: String) {
        let result = MatchPipeline.evaluateObject(photo: UIImage(), targetLabel: targetLabel)
        #expect(result.cleared == true)
    }
}
