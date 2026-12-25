//
//  LocationPermission.swift  ·  Phase 2: location is a hunt-level setting. Standard hunts never
//  touch this file's request path. A location hunt (with at least one "photo + within range"
//  checkpoint) asks for When-In-Use access before the hunt starts, and doesn't start without it:
//  there is deliberately no skip or bypass.
//

import CoreLocation
import SwiftUI

enum LocationPermission {
    nonisolated static func isUsable(_ status: CLAuthorizationStatus) -> Bool {
        status == .authorizedWhenInUse || status == .authorizedAlways
    }

    nonisolated static func isDenied(_ status: CLAuthorizationStatus) -> Bool {
        status == .denied || status == .restricted
    }

    static var currentStatus: CLAuthorizationStatus { CLLocationManager().authorizationStatus }

    /// Shows the system prompt if the choice hasn't been made yet, and returns whether location
    /// is usable afterwards.
    static func request() async -> Bool {
        let manager = CLLocationManager()
        if manager.authorizationStatus == .notDetermined {
            manager.requestWhenInUseAuthorization()
            // The status property updates once the person answers; wait up to 2 minutes.
            for _ in 0..<600 where manager.authorizationStatus == .notDetermined {
                try? await Task.sleep(for: .milliseconds(200))
            }
        }
        return isUsable(manager.authorizationStatus)
    }

    static func openSettings() {
        if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
    }

    static let deniedMessage = "This is a location hunt, so GooseChase needs your location to check you're at each spot. Turn on Location for GooseChase in Settings, then try again."
}

/// "Outdoor · location hunt" pill, for join lists and lobbies.
struct OutdoorBadge: View {
    var body: some View {
        Label("Outdoor · location hunt", systemImage: "location.fill")
            .font(.caption.weight(.semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(Brand.skyDeep, in: Capsule())
    }
}

/// Lobby block for location hunts: the badge, plus an early permission request (so a synced
/// start isn't interrupted by the system prompt) and a clear message if it's denied.
struct LocationHuntNotice: View {
    let hunt: Hunt
    @Environment(\.scenePhase) private var scenePhase
    @State private var denied = false

    var body: some View {
        if hunt.isLocationHunt {
            VStack(spacing: 8) {
                OutdoorBadge()
                if denied {
                    Text(LocationPermission.deniedMessage)
                        .font(.footnote)
                        .multilineTextAlignment(.center)
                    Button("Open Settings") { LocationPermission.openSettings() }
                        .buttonStyle(.glass)
                }
            }
            .task(id: scenePhase) {
                guard scenePhase == .active, hunt.needsLocationPermission else { return }
                denied = !(await LocationPermission.request())
            }
        }
    }
}
