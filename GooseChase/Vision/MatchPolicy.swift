//
//  MatchPolicy.swift  ·  Configuration for how a checkpoint decides "cleared."
//
//  Every new matching signal from Phase 1 (docs/phase0/ISSUES.md) is a flag here, OFF by
//  default, so `.default` always reproduces the exact behavior shipped in Phase 0 (feature
//  prints; full frame + center crop + salient-object crop; 0.85 to clear). The evaluation
//  harness (GooseChaseTests/MatchingEvaluationTests.swift, docs/phase1/EVAL.md) is what
//  decides whether a new signal is worth turning on — never guess a value here from vibes.
//

import Foundation

nonisolated struct MatchPolicy: Sendable, Equatable {
    /// VisionMatcher.score(forDistance:) curve: distance <= strong scores 1, >= weak scores 0.
    var strong: Float = 0.45
    var weak: Float = 1.0
    /// Score needed to clear an exactMatch checkpoint. Today's hardcoded 0.85.
    var clearThreshold: Double = 0.85

    /// Phase 1 step 3: prefer Checkpoint.suggestedClearThreshold over `clearThreshold` when
    /// the checkpoint has one. Off by default.
    var usePerCheckpointThresholds: Bool = false

    /// Phase 1 step 4: also require Vision classification label overlap for exactMatch, and
    /// use classification (instead of "any photo clears") for object checkpoints. Off by default.
    var useClassificationSignal: Bool = false
    /// Minimum confidence for a classification label to count, once useClassificationSignal is on.
    var classificationConfidence: Float = 0.3

    static let `default` = MatchPolicy()
}
