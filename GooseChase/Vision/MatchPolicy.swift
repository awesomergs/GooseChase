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

    /// Phase 1 step 4: run Vision classification. For exactMatch it is a *boost* only (Phase 2
    /// step 1, see `labelBoost`): labels never lower a score or block a match. For object
    /// checkpoints it replaces "any photo clears" with a label check. Off by default.
    var useClassificationSignal: Bool = false
    /// Phase 2 step 1: added to an exactMatch score (capped at 1.0) when classification is on,
    /// the photo's labels overlap the reference labels, and the visual score is already
    /// >= `labelBoostFloor`. A weak visual match never gets help from labels.
    var labelBoost: Double = 0.05
    var labelBoostFloor: Double = 0.70
    /// Minimum confidence for a classification label to count, once useClassificationSignal is on.
    var classificationConfidence: Float = 0.3

    /// Phase 2: score each reference photo must reach against the *other* reference photos
    /// (leave-one-out, ReferencePhotoRules) before a checkpoint is considered self-consistent.
    /// Deliberately lower than `clearThreshold`: references are taken from different angles on
    /// purpose, so holding them to the live-play bar would demand extra photos too often.
    var consistencyThreshold: Double = 0.70

    static let `default` = MatchPolicy()
}
