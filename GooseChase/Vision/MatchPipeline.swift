//
//  MatchPipeline.swift  ·  The one place that decides "does this photo clear this checkpoint."
//
//  CameraSession (live play, GooseChase/Vision/CameraSession.swift) and the Phase 1 evaluation
//  harness (GooseChaseTests/MatchingEvaluationTests.swift) both call evaluateExactMatch, so a
//  harness number always describes what the app actually does — never a parallel reimplementation
//  that could quietly drift from production behavior.
//

import UIKit

nonisolated enum MatchPipeline {

    struct ExactMatchResult: Sendable {
        let distance: Float
        let score: Double
        let cleared: Bool
    }

    /// exactMatch checkpoints: feature-print distance → score → cleared, using `policy`.
    /// With `.default`, this reproduces Phase 0's exact behavior (strong 0.45, weak 1.0,
    /// clear at 0.85).
    static func evaluateExactMatch(
        photo: UIImage,
        referencePrints: [Data],
        policy: MatchPolicy = .default
    ) throws -> ExactMatchResult {
        let distance = try VisionMatcher.bestDistance(from: photo, to: referencePrints)
        let score = VisionMatcher.score(forDistance: distance, strong: policy.strong, weak: policy.weak)
        return ExactMatchResult(distance: distance, score: score, cleared: score >= policy.clearThreshold)
    }

    struct ObjectMatchResult: Sendable {
        let cleared: Bool
    }

    /// object checkpoints have no reference prints to score against. Until Vision
    /// classification lands (Phase 1 step 4, gated by `policy.useClassificationSignal`), any
    /// captured photo clears it — this is the interim fix for the "object checkpoints can
    /// never clear" bug, kept here so the harness can report on it too.
    static func evaluateObject(
        photo: UIImage,
        targetLabel: String,
        policy: MatchPolicy = .default
    ) -> ObjectMatchResult {
        ObjectMatchResult(cleared: true)
    }
}
