//
//  HuntPackage+SwiftData.swift  ·  OWNER: Person B
//  Converts between HuntPackage (wire format) and the SwiftData model.
//

import Foundation
import SwiftData

extension HuntPackage {
    /// Flatten a SwiftData Hunt into the wire-format package.
    init(hunt: Hunt) {
        self.init(
            formatVersion: 5,   // v2 suggestedClearThreshold, v3 referenceLabels, v4 hint, v5 hunt mode + min reference photos
            shareID: hunt.shareID,
            title: hunt.title,
            hostName: hunt.hostName,
            checkpoints: hunt.orderedCheckpoints.map { cp in
                CheckpointPackage(
                    order: cp.order,
                    clue: cp.clue,
                    kindRaw: cp.kindRaw,
                    referencePrints: cp.referencePrints,
                    thumbnail: cp.thumbnail,
                    targetLabel: cp.targetLabel,
                    suggestedClearThreshold: cp.suggestedClearThreshold,
                    referenceLabels: cp.referenceLabels,
                    latitude: cp.latitude,
                    longitude: cp.longitude,
                    radiusMeters: cp.radiusMeters,
                    requiresLocation: cp.requiresLocation,
                    hint: cp.trimmedHint,
                    minReferencePhotos: cp.minReferencePhotos
                )
            },
            mode: hunt.isLocationHunt ? hunt.mode.rawValue : nil
        )
    }

    /// Find an existing Hunt with the same shareID and replace its title and checkpoints,
    /// or insert a new one. Returns the Hunt (inserted or updated).
    @discardableResult
    func importHunt(into context: ModelContext) -> Hunt {
        let shareID = self.shareID
        let descriptor = FetchDescriptor<Hunt>(
            predicate: #Predicate { $0.shareID == shareID }
        )

        if let existing = (try? context.fetch(descriptor))?.first {
            existing.title = self.title
            existing.hostName = self.hostName
            existing.mode = HuntMode(rawValue: self.mode ?? "") ?? .standard
            for cp in existing.checkpoints {
                context.delete(cp)
            }
            for pkg in checkpoints {
                existing.checkpoints.append(makeCheckpoint(from: pkg, context: context))
            }
            return existing
        } else {
            let hunt = Hunt(title: self.title)
            hunt.shareID = self.shareID
            hunt.hostName = self.hostName
            hunt.mode = HuntMode(rawValue: self.mode ?? "") ?? .standard
            context.insert(hunt)
            for pkg in checkpoints {
                hunt.checkpoints.append(makeCheckpoint(from: pkg, context: context))
            }
            return hunt
        }
    }
}

private func makeCheckpoint(from pkg: CheckpointPackage, context: ModelContext) -> Checkpoint {
    let cp = Checkpoint(
        order: pkg.order,
        clue: pkg.clue,
        kind: CheckpointKind(rawValue: pkg.kindRaw) ?? .exactMatch
    )
    cp.referencePrints = pkg.referencePrints
    cp.thumbnail = pkg.thumbnail
    cp.targetLabel = pkg.targetLabel
    cp.suggestedClearThreshold = pkg.suggestedClearThreshold
    cp.referenceLabels = pkg.referenceLabels ?? []
    cp.latitude = pkg.latitude
    cp.longitude = pkg.longitude
    cp.radiusMeters = pkg.radiusMeters
    cp.requiresLocation = pkg.requiresLocation
    cp.hint = pkg.hint
    cp.minReferencePhotos = ReferencePhotoRules.effectiveMinimum(stored: pkg.minReferencePhotos ?? 0)
    context.insert(cp)
    return cp
}
