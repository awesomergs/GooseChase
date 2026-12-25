//
//  ReferencePhotoRules.swift  ·  Phase 2: how many reference photos an exactMatch checkpoint needs.
//
//  Base rules: at least 3, at most 5. Adaptive minimum: once a checkpoint has 3 or more photos, a
//  leave-one-out self-consistency check asks "would each reference photo match the others?" using
//  the play score curve but its own cutoff, MatchPolicy.consistencyThreshold (0.70, not the 0.85
//  clear threshold). If any photo fails, the checkpoint needs one more photo than it has (so 4, then
//  5). The minimum is recomputed from the current photos every time one is added or removed, so
//  it can go back down (for example when an extra angle bridges two very different photos).
//
//  The decision logic is pure (distances in, numbers out) so it's unit-tested without Vision.
//  Only feature prints are stored, not the original images, so the check compares stored prints
//  with each other (whole frame vs whole frame, a little stricter than play, which also tries crops).
//

import Foundation

nonisolated enum ReferencePhotoRules {
    static let baseMinimum = 3
    static let maximum = 5

    /// The minimum to enforce for a stored value (clamped to 3...5, so a bad value can't make a
    /// checkpoint unfinishable).
    static func effectiveMinimum(stored: Int) -> Int {
        min(maximum, max(baseMinimum, stored))
    }

    /// For each reference photo, its best (smallest) distance to any *other* photo, from a
    /// symmetric matrix of pairwise distances. Empty with fewer than 2 photos.
    static func leaveOneOutBestDistances(matrix: [[Float]]) -> [Float] {
        guard matrix.count >= 2 else { return [] }
        return matrix.indices.map { i in
            matrix.indices.filter { $0 != i }.map { matrix[i][$0] }.min() ?? .greatestFiniteMagnitude
        }
    }

    /// Indices of reference photos whose best match among the others scores below
    /// `threshold` (default `policy.consistencyThreshold`).
    static func failingIndices(bestDistances: [Float], policy: MatchPolicy = .default, threshold: Double? = nil) -> [Int] {
        let cutoff = threshold ?? policy.consistencyThreshold
        return bestDistances.indices.filter { i in
            VisionMatcher.score(forDistance: bestDistances[i], strong: policy.strong, weak: policy.weak) < cutoff
        }
    }

    /// The minimum for the photos as they are now (stateless, so it can fall as well as rise).
    /// Fewer than 3 photos, or a consistent set: 3. An inconsistent set needs one more photo than
    /// it has, capped at 5.
    static func minimum(photoCount: Int, anyFailing: Bool) -> Int {
        guard anyFailing, photoCount >= baseMinimum else { return baseMinimum }
        return min(maximum, photoCount + 1)
    }

    /// Calm editor text for a raised minimum; nil at the base minimum.
    static func explanation(minimum: Int, photoCount: Int) -> String? {
        let minimum = effectiveMinimum(stored: minimum)
        guard minimum > baseMinimum else { return nil }
        if photoCount < minimum {
            return "Some of your photos look quite different from each other, so this checkpoint needs \(minimum) photos. Add a photo from an angle between them."
        }
        return "This checkpoint uses \(minimum) photos because some of them look quite different from each other."
    }

    /// Run the check on a checkpoint's stored prints and return its minimum right now.
    /// Needs Vision to decode the prints (so it isn't unit-tested directly; the rules above are).
    static func recomputedMinimum(forReferencePrints prints: [Data], policy: MatchPolicy = .default) -> Int {
        guard prints.count >= baseMinimum,
              let matrix = VisionMatcher.pairwiseDistanceMatrix(forReferencePrints: prints),
              matrix.count >= baseMinimum else { return baseMinimum }
        let failing = failingIndices(bestDistances: leaveOneOutBestDistances(matrix: matrix), policy: policy)
        return minimum(photoCount: prints.count, anyFailing: !failing.isEmpty)
    }
}
