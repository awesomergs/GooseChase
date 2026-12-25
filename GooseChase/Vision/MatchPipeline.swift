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
        /// nil when classification wasn't run (policy.useClassificationSignal off).
        let labelOverlap: Bool?
        let cleared: Bool
    }

    /// exactMatch checkpoints: feature-print distance → score → cleared, using `policy`.
    /// With `.default`, this reproduces Phase 0's exact behavior (strong 0.45, weak 1.0,
    /// clear at 0.85) — classification never runs unless `policy.useClassificationSignal` is on,
    /// in which case label overlap with `referenceLabels` is also required to clear.
    static func evaluateExactMatch(
        photo: UIImage,
        referencePrints: [Data],
        referenceLabels: [String] = [],
        policy: MatchPolicy = .default
    ) throws -> ExactMatchResult {
        let distance = try VisionMatcher.bestDistance(from: photo, to: referencePrints)
        let score = VisionMatcher.score(forDistance: distance, strong: policy.strong, weak: policy.weak)
        let scorePasses = score >= policy.clearThreshold

        guard policy.useClassificationSignal else {
            return ExactMatchResult(distance: distance, score: score, labelOverlap: nil, cleared: scorePasses)
        }
        let frameLabels = ((try? VisionMatcher.classify(photo)) ?? [])
            .filter { $0.confidence >= policy.classificationConfidence }
            .map(\.label)
        let overlap = !Set(frameLabels).isDisjoint(with: Set(referenceLabels))
        return ExactMatchResult(distance: distance, score: score, labelOverlap: overlap, cleared: scorePasses && overlap)
    }

    struct ObjectMatchResult: Sendable {
        let labels: [(label: String, confidence: Float)]
        let matchedLabel: String?
        let cleared: Bool
    }

    /// object checkpoints have no reference prints to score against. Without classification
    /// (`policy.useClassificationSignal` off, the default), any captured photo clears it — the
    /// interim fix for the "object checkpoints can never clear" bug. With classification on,
    /// it clears only when `targetLabel` (or a close match) appears with enough confidence.
    static func evaluateObject(
        photo: UIImage,
        targetLabel: String,
        policy: MatchPolicy = .default
    ) -> ObjectMatchResult {
        guard policy.useClassificationSignal else {
            return ObjectMatchResult(labels: [], matchedLabel: nil, cleared: true)
        }
        guard let labels = try? VisionMatcher.classify(photo) else {
            return ObjectMatchResult(labels: [], matchedLabel: nil, cleared: false)
        }
        let match = labels.first {
            $0.confidence >= policy.classificationConfidence &&
            $0.label.localizedCaseInsensitiveContains(targetLabel)
        }
        return ObjectMatchResult(labels: labels, matchedLabel: match?.label, cleared: match != nil)
    }
}
