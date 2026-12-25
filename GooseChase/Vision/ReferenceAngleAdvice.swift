//
//  ReferenceAngleAdvice.swift  ·  Phase 2 step 2: calm nudges about reference-photo angles.
//  Advisory only, never blocks saving. Uses the pairwise feature-print distances between a
//  checkpoint's reference photos (VisionMatcher.pairwiseDistances): photos that are very
//  different suggest in-between angles; near-duplicates suggest a different side or distance.
//  The thresholds live here as defaults so they can be unit-tested and tuned in one place.
//

import Foundation

nonisolated enum ReferenceAngleAdvice {

    struct Advice: Equatable, Sendable {
        enum Kind: Equatable, Sendable { case addInBetween(count: Int), tryDifferentSide }
        let kind: Kind
        let symbol: String
        let message: String
    }

    /// Largest pair distance at or above this: the photos look very different (1.0 already scores 0).
    static let farThreshold: Float = 0.75
    /// At or above this: ask for two in-between angles instead of one.
    static let veryFarThreshold: Float = 0.90
    /// Smallest pair distance below this: two photos are near-duplicates. Matches
    /// ReferencePhotoQuality.nearDuplicateWarning's default so the two never disagree.
    static let nearDuplicateThreshold: Float = 0.12

    static let maxReferencePhotos = 3

    /// Returns at most one nudge. Needs at least 2 photos (i.e. at least one distance).
    /// Near-duplicates win over "very different" because fixing a duplicate also adds spread.
    static func advice(forPairwiseDistances distances: [Float], photoCount: Int) -> Advice? {
        guard photoCount >= 2, let maxD = distances.max(), let minD = distances.min() else { return nil }

        if minD < nearDuplicateThreshold {
            return Advice(
                kind: .tryDifferentSide,
                symbol: "arrow.triangle.2.circlepath.camera",
                message: "Two of these photos look almost the same. Try a different side, or a bit closer or farther away."
            )
        }
        // In-between angles only make sense while there's room to add them. With the 3-photo
        // cap and at least 2 photos already in, exactly one slot can be left, so the nudge asks
        // for one angle (a very large spread just means that one matters more).
        if maxD >= farThreshold, photoCount < maxReferencePhotos {
            return Advice(
                kind: .addInBetween(count: min(maxReferencePhotos - photoCount, maxD >= veryFarThreshold ? 2 : 1)),
                symbol: "camera.aperture",
                message: "These photos look quite different. An angle in between would help the camera recognize it."
            )
        }
        return nil
    }
}
