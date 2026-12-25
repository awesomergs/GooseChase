//
//  LocationGeofenceTests.swift  ·  GooseChaseTests
//  Phase 2 step 5: pure distance / geofence rules (no CoreLocation, no permissions).
//

import Foundation
import Testing
@testable import GooseChase

@Suite("Location geofence (Phase 2 step 5)")
struct LocationGeofenceTests {

    private func status(_ d: Double?, acc: Double? = 10, r: Double = 40, denied: Bool = false) -> LocationGeofence.Status {
        LocationGeofence.status(distance: d, accuracy: acc, radius: r, authorizationDenied: denied)
    }

    @Test("haversine: same point is 0; 0.001° of latitude is ~111 m")
    func distances() {
        #expect(LocationGeofence.distance(fromLatitude: 34.0, longitude: -118.0, toLatitude: 34.0, longitude: -118.0) == 0)
        let d = LocationGeofence.distance(fromLatitude: 34.0, longitude: -118.0, toLatitude: 34.001, longitude: -118.0)
        #expect(abs(d - 111.2) < 1)
        // Symmetric
        let back = LocationGeofence.distance(fromLatitude: 34.001, longitude: -118.0, toLatitude: 34.0, longitude: -118.0)
        #expect(abs(d - back) < 1e-6)
        // Longitude shrinks with latitude: 0.001° at 60°N is about half of 111 m
        let lon = LocationGeofence.distance(fromLatitude: 60, longitude: 10, toLatitude: 60, longitude: 10.001)
        #expect(abs(lon - 55.6) < 1)
    }

    @Test("location only gates when required AND a coordinate is pinned")
    func requirement() {
        #expect(LocationGeofence.isRequired(requiresLocation: true, hasCoordinate: true))
        #expect(!LocationGeofence.isRequired(requiresLocation: true, hasCoordinate: false))
        #expect(!LocationGeofence.isRequired(requiresLocation: false, hasCoordinate: true))
        #expect(!LocationGeofence.isRequired(requiresLocation: false, hasCoordinate: false))
    }

    @Test("in range at and inside the radius, out of range beyond it")
    func rangeEdges() {
        #expect(status(0) == .inRange(distance: 0))
        #expect(status(40) == .inRange(distance: 40))
        #expect(status(40.1) == .outOfRange(distance: 40.1))
        #expect(status(500).allowsClearing == false)
        #expect(status(10).allowsClearing)
    }

    @Test("no fix = searching; poor accuracy = weak signal, never a misleading out-of-range")
    func poorSignal() {
        #expect(status(nil) == .searching)
        #expect(status(300, acc: 200) == .weakSignal)
        #expect(status(10, acc: 65.1) == .weakSignal)
        #expect(status(10, acc: 65) == .inRange(distance: 10))
        #expect(status(10, acc: -1) == .weakSignal)
        #expect(status(10, acc: nil) == .weakSignal)
        #expect(status(10, acc: 200).allowsClearing == false)
    }

    @Test("denied permission wins over everything")
    func denied() {
        #expect(status(5, denied: true) == .denied)
        #expect(status(nil, denied: true) == .denied)
        #expect(status(5, denied: true).allowsClearing == false)
    }

    @Test("radius is clamped to 15...200 m")
    func radius() {
        #expect(LocationGeofence.clampedRadius(1) == 15)
        #expect(LocationGeofence.clampedRadius(40) == 40)
        #expect(LocationGeofence.clampedRadius(9999) == 200)
        #expect(LocationGeofence.defaultRadius == 40)
    }

    @Test("messages: distance text rounds sensibly and every status has a message")
    func messages() {
        #expect(LocationGeofence.roundedDistanceText(3) == "10 m")
        #expect(LocationGeofence.roundedDistanceText(124) == "120 m")
        #expect(LocationGeofence.roundedDistanceText(999) == "1000 m")
        #expect(LocationGeofence.roundedDistanceText(1300) == "1.3 km")
        #expect(LocationGeofence.message(for: .outOfRange(distance: 124)).contains("120 m"))
        for s in [LocationGeofence.Status.denied, .searching, .weakSignal, .inRange(distance: 1), .outOfRange(distance: 99)] {
            #expect(!LocationGeofence.message(for: s).isEmpty)
        }
        #expect(LocationGeofence.message(for: .weakSignal).contains("GPS"))
    }
}
