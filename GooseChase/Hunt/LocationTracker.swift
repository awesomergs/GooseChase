//
//  LocationTracker.swift  ·  Phase 2 step 5: a small When-In-Use location helper built on
//  CLLocationUpdate.liveUpdates (no delegate). Used by the checkpoint editor (pin here) and by
//  PlayView (distance hint / in-range check). Only runs while a screen asks for it.
//

import CoreLocation
import Foundation
import Observation

@Observable
final class LocationTracker {
    private(set) var latest: CLLocation?
    private(set) var authorizationDenied = false

    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private var serviceSession: CLServiceSession?

    var isRunning: Bool { task != nil }

    func start() {
        guard task == nil else { return }
        serviceSession = CLServiceSession(authorization: .whenInUse)
        task = Task { [weak self] in
            do {
                for try await update in CLLocationUpdate.liveUpdates() {
                    guard let self, !Task.isCancelled else { return }
                    self.authorizationDenied = update.authorizationDenied || update.authorizationDeniedGlobally
                    if let location = update.location { self.latest = location }
                }
            } catch {
                print("⚠️ Location updates ended:", error)
            }
        }
    }

    func stop() {
        task?.cancel()
        task = nil
        serviceSession?.invalidate()
        serviceSession = nil
    }

    /// Distance in meters from the latest fix to a pin, nil when there's no fix yet.
    func distance(toLatitude lat: Double, longitude lon: Double) -> Double? {
        guard let latest else { return nil }
        return LocationGeofence.distance(fromLatitude: latest.coordinate.latitude, longitude: latest.coordinate.longitude,
                                         toLatitude: lat, longitude: lon)
    }

    func status(for checkpoint: Checkpoint) -> LocationGeofence.Status {
        guard let coordinate = checkpoint.coordinate else { return .searching }
        return LocationGeofence.status(
            distance: distance(toLatitude: coordinate.latitude, longitude: coordinate.longitude),
            accuracy: latest?.horizontalAccuracy,
            radius: checkpoint.radiusMeters,
            authorizationDenied: authorizationDenied
        )
    }
}
