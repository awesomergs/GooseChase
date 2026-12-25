//
//  Models.swift  ·  SHARED CONTRACT. Change only after telling the team.
//

import Foundation
import SwiftData
import CoreLocation

enum CheckpointKind: String, Codable, CaseIterable {
    case exactMatch   // photograph THIS specific thing (Vision feature print)
    case object       // photograph any thing of a category (Vision classification)
}

/// Phase 2: location is a hunt-level setting. Standard hunts have no location UI and never ask for it.
enum HuntMode: String, Codable, CaseIterable {
    case standard
    case location
}

@Model
final class Hunt {
    var title: String
    var createdAt: Date
    /// Stable ID shared across phones. Imports with the same shareID update instead of duplicating,
    /// and a race is identified by it.
    var shareID: UUID = UUID()
    /// Who made it ("Rohan"). Shown on the join screen.
    var hostName: String = ""
    /// True for hunts received from someone else (joined or AirDropped). They appear under
    /// "Your games" in the Join tab, never in Create / Host.
    var isJoined: Bool = false
    /// When this phone last finished the hunt, and its best total time (seconds).
    var lastPlayedAt: Date?
    var bestTime: Double?
    /// Raw HuntMode. Optional with a nil default, so existing stores migrate; nil means standard.
    var modeRaw: String?
    @Relationship(deleteRule: .cascade, inverse: \Checkpoint.hunt)
    var checkpoints: [Checkpoint] = []

    var mode: HuntMode {
        get { modeRaw.flatMap(HuntMode.init(rawValue:)) ?? .standard }
        set { modeRaw = newValue == .standard ? nil : newValue.rawValue }
    }
    var isLocationHunt: Bool { mode == .location }
    /// True when playing needs location access: a location hunt with at least one
    /// "photo + within range" checkpoint that has a pinned spot.
    var needsLocationPermission: Bool {
        isLocationHunt && checkpoints.contains(where: \.isLocationGated)
    }

    init(title: String) {
        self.title = title
        self.createdAt = .now
    }

    /// Checkpoints in play order.
    var orderedCheckpoints: [Checkpoint] {
        checkpoints.sorted { $0.order < $1.order }
    }

    /// A hunt can be played only if it has checkpoints and every one has a reference photo
    /// (exactMatch) or a target label (object).
    var isPlayable: Bool {
        !checkpoints.isEmpty && checkpoints.allSatisfy(\.isReady)
    }
}

@Model
final class Checkpoint {
    var order: Int
    var clue: String
    var kindRaw: String
    /// Archived Vision feature prints of the creator's reference photos (exactMatch).
    var referencePrints: [Data] = []
    /// Small JPEG of the first reference photo, for showing a thumbnail.
    @Attribute(.externalStorage) var thumbnail: Data?
    /// Vision classification label to look for (object), e.g. "bicycle".
    var targetLabel: String?
    /// Phase 1 step 4: top Vision classification labels from the reference photos, recomputed
    /// whenever one is added. Only read when MatchPolicy.useClassificationSignal is on (off by
    /// default): exactMatch uses it as a confirming label-overlap check; object checkpoints
    /// don't use it (they're matched against targetLabel directly, not this).
    var referenceLabels: [String] = []
    /// Phase 1 step 3: a per-checkpoint clear threshold suggested from the reference photos'
    /// own spread (VisionMatcher.suggestedClearThreshold), recomputed whenever a reference
    /// photo is added. Only used when MatchPolicy.usePerCheckpointThresholds is on (off by
    /// default); nil until there are at least 2 reference prints.
    var suggestedClearThreshold: Double?
    /// Phase 2 step 3: optional creator-written hint. Revealing it in play costs
    /// `HuntSession.hintPenalty` seconds. Optional with a nil default, so existing stores migrate.
    var hint: String?
    /// Phase 2: reference photos this exactMatch checkpoint needs (3...5). Starts at 3 and is
    /// raised to 4, then 5, when the photos fail the self-consistency check
    /// (ReferencePhotoRules). Never lowered. A default value, so existing stores migrate.
    var minReferencePhotos: Int = ReferencePhotoRules.baseMinimum
    var hunt: Hunt?

    /// The hint with surrounding whitespace removed, or nil when there isn't a real one.
    var trimmedHint: String? {
        let t = (hint ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return t.isEmpty ? nil : t
    }

    // MARK: Location (optional; a checkpoint without coordinates is camera-only)
    var latitude: Double?
    var longitude: Double?
    /// How close (in meters) the player must be for the checkpoint to count as "here".
    var radiusMeters: Double = 40
    /// If true, the camera only clears when the player is inside the radius
    /// (skipped in Demo Mode). If false, location is just a hot/cold guide.
    var requiresLocation: Bool = false

    init(order: Int, clue: String, kind: CheckpointKind) {
        self.order = order
        self.clue = clue
        self.kindRaw = kind.rawValue
    }

    var kind: CheckpointKind {
        get { CheckpointKind(rawValue: kindRaw) ?? .exactMatch }
        set { kindRaw = newValue.rawValue }
    }

    /// The photo count this checkpoint needs. Hunts received from someone else only need 1:
    /// the player can't add photos, so a hunt made before the 3-photo rule must still play.
    var effectiveMinimumPhotos: Int {
        hunt?.isJoined == true ? 1 : ReferencePhotoRules.effectiveMinimum(stored: minReferencePhotos)
    }

    /// Ready to play: has what the camera needs to verify it.
    var isReady: Bool {
        switch kind {
        case .exactMatch: referencePrints.count >= effectiveMinimumPhotos
        case .object: !(targetLabel ?? "").isEmpty
        }
    }

    /// Whether play must check the player is in range. Only in a location hunt, only when the
    /// creator chose "photo + within range", and only with a pinned spot, so no other
    /// checkpoint can ever be blocked by location.
    var isLocationGated: Bool {
        hunt?.isLocationHunt == true
            && LocationGeofence.isRequired(requiresLocation: requiresLocation, hasCoordinate: coordinate != nil)
    }

    var coordinate: CLLocationCoordinate2D? {
        get {
            guard let latitude, let longitude else { return nil }
            return CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
        }
        set {
            latitude = newValue?.latitude
            longitude = newValue?.longitude
        }
    }
}
