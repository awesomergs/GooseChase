//
//  LocationGeofence.swift  ·  Phase 2 step 5: pure distance / geofence logic for location checkpoints.
//  No CoreLocation objects and no UI, so every rule here is unit-tested with plain numbers.
//
//  Rules: a checkpoint only gates on location when it has `requiresLocation` AND a pinned
//  coordinate (a checkpoint with no coordinate never blocks). GPS can be poor indoors, so a fix
//  whose accuracy is worse than `maxUsableAccuracy` is "weak signal" (never "out of range"):
//  the player gets a clear message instead of a misleading distance.
//

import Foundation

nonisolated enum LocationGeofence {

    /// Radius bounds offered to creators (meters), and the default (matches Checkpoint.radiusMeters).
    static let radiusRange: ClosedRange<Double> = 15...200
    static let defaultRadius: Double = 40
    /// A fix with a horizontal accuracy worse than this (meters) is too vague to judge by.
    static let maxUsableAccuracy: Double = 65
    /// Pinning a checkpoint wants a tighter fix than playing does.
    static let maxPinAccuracy: Double = 50

    /// Great-circle distance in meters (haversine).
    static func distance(fromLatitude lat1: Double, longitude lon1: Double,
                         toLatitude lat2: Double, longitude lon2: Double) -> Double {
        let earthRadius = 6_371_000.0
        let p1 = lat1 * .pi / 180, p2 = lat2 * .pi / 180
        let dLat = (lat2 - lat1) * .pi / 180
        let dLon = (lon2 - lon1) * .pi / 180
        let a = sin(dLat / 2) * sin(dLat / 2) + cos(p1) * cos(p2) * sin(dLon / 2) * sin(dLon / 2)
        return 2 * earthRadius * asin(min(1, sqrt(a)))
    }

    /// Whether play must check location for a checkpoint. No pinned coordinate means never.
    static func isRequired(requiresLocation: Bool, hasCoordinate: Bool) -> Bool {
        requiresLocation && hasCoordinate
    }

    /// Clamp a creator-chosen radius into the allowed range.
    static func clampedRadius(_ radius: Double) -> Double {
        min(radiusRange.upperBound, max(radiusRange.lowerBound, radius))
    }

    enum Status: Equatable {
        /// Location permission was refused or restricted.
        case denied
        /// No fix yet.
        case searching
        /// A fix exists but is too inaccurate to trust (typical indoors).
        case weakSignal
        case outOfRange(distance: Double)
        case inRange(distance: Double)

        /// Only an in-range fix lets the player clear a location-required checkpoint.
        var allowsClearing: Bool {
            if case .inRange = self { return true }
            return false
        }
    }

    /// `distance`: meters from the player to the pin (nil = no fix). `accuracy`: the fix's
    /// horizontal accuracy in meters (negative or nil = invalid).
    static func status(distance: Double?, accuracy: Double?, radius: Double, authorizationDenied: Bool = false) -> Status {
        if authorizationDenied { return .denied }
        guard let distance else { return .searching }
        guard let accuracy, accuracy >= 0, accuracy <= maxUsableAccuracy else { return .weakSignal }
        return distance <= radius ? .inRange(distance: distance) : .outOfRange(distance: distance)
    }

    /// Short, calm player-facing text for a status.
    static func message(for status: Status) -> String {
        switch status {
        case .denied:
            "Location is off. Turn it on in Settings to clear this checkpoint."
        case .searching:
            "Finding your location…"
        case .weakSignal:
            "Weak GPS signal. It helps to step outside or near a window, then wait a moment."
        case .outOfRange(let distance):
            "You're about \(roundedDistanceText(distance)) away. Get closer to this spot."
        case .inRange:
            "You're here! Snap it."
        }
    }

    /// "40 m" under 1 km (rounded to 10 m, never 0), otherwise "1.3 km".
    static func roundedDistanceText(_ meters: Double) -> String {
        if meters >= 1000 { return String(format: "%.1f km", meters / 1000) }
        let rounded = max(10, Int((meters / 10).rounded()) * 10)
        return "\(rounded) m"
    }
}
