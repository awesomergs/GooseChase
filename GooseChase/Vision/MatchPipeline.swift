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
        /// Final score: `baseScore` plus the label boost when it applied. Equals `baseScore` by default.
        let score: Double
        /// The visual (feature-print) score before any label boost.
        let baseScore: Double
        /// nil when classification wasn't run (policy.useClassificationSignal off).
        let labelOverlap: Bool?
        /// True when the label boost raised `score` above `baseScore`.
        let boosted: Bool
        let cleared: Bool
    }

    /// Phase 2 step 1: the label boost as a pure function. Adds `policy.labelBoost` (capped at
    /// 1.0) only when classification is on, labels overlap, and `baseScore` >= `labelBoostFloor`.
    /// It never returns less than `baseScore`, so labels can't lower a score or block a match.
    static func boostedScore(baseScore: Double, labelOverlap: Bool?, policy: MatchPolicy) -> Double {
        guard policy.useClassificationSignal, labelOverlap == true,
              baseScore >= policy.labelBoostFloor else { return baseScore }
        return min(1.0, baseScore + max(0, policy.labelBoost))
    }

    /// exactMatch checkpoints: feature-print distance → score → cleared, using `policy`.
    /// With `.default`, this reproduces Phase 0's exact behavior (strong 0.45, weak 1.0,
    /// clear at 0.85) — classification never runs unless `policy.useClassificationSignal` is on,
    /// in which case label overlap with `referenceLabels` can add a small boost (never a requirement).
    static func evaluateExactMatch(
        photo: UIImage,
        referencePrints: [Data],
        referenceLabels: [String] = [],
        policy: MatchPolicy = .default
    ) throws -> ExactMatchResult {
        let distance = try VisionMatcher.bestDistance(from: photo, to: referencePrints)
        let base = VisionMatcher.score(forDistance: distance, strong: policy.strong, weak: policy.weak)

        guard policy.useClassificationSignal else {
            return ExactMatchResult(distance: distance, score: base, baseScore: base, labelOverlap: nil,
                                    boosted: false, cleared: base >= policy.clearThreshold)
        }
        // Skip the classification call entirely when the boost couldn't apply anyway.
        guard base >= policy.labelBoostFloor else {
            return ExactMatchResult(distance: distance, score: base, baseScore: base, labelOverlap: false,
                                    boosted: false, cleared: base >= policy.clearThreshold)
        }
        let frameLabels = ((try? VisionMatcher.classify(photo)) ?? [])
            .filter { $0.confidence >= policy.classificationConfidence }
            .map(\.label)
        let overlap = !Set(frameLabels).isDisjoint(with: Set(referenceLabels))
        let final = boostedScore(baseScore: base, labelOverlap: overlap, policy: policy)
        return ExactMatchResult(distance: distance, score: final, baseScore: base, labelOverlap: overlap,
                                boosted: final > base, cleared: final >= policy.clearThreshold)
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
