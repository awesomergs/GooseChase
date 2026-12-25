//
//  HuntPackageTests.swift  ·  GooseChaseTests
//  HuntPackage / CheckpointPackage (GooseChase/Shared/HuntPackage.swift) and NearbyMessage
//  (GooseChase/Shared/RaceMessages.swift): the wire formats sent over AirDrop (.quarryhunt files)
//  and MultipeerConnectivity. A change that breaks these round-trips breaks joining between
//  phones on different builds. Pure Codable tests: no SwiftData, no networking.
//

import Foundation
import CoreLocation
import Testing
import UniformTypeIdentifiers
@testable import GooseChase

@MainActor
@Suite("HuntPackage wire format")
struct HuntPackageTests {

    static func sample() -> HuntPackage {
        HuntPackage(
            shareID: UUID(uuidString: "6F9619FF-8B86-D011-B42D-00C04FC964FF")!,
            title: "Birthday Hunt",
            hostName: "Rohan",
            checkpoints: [
                CheckpointPackage(
                    order: 0,
                    clue: "Find the thing that keeps the milk cold.",
                    kindRaw: "exactMatch",
                    referencePrints: [Data([0x01, 0x02, 0x03]), Data(repeating: 0xAB, count: 64)],
                    thumbnail: Data([0xFF, 0xD8, 0xFF]),
                    targetLabel: nil,
                    suggestedClearThreshold: 0.72,
                    referenceLabels: ["water bottle", "bottle"],
                    latitude: nil,
                    longitude: nil,
                    radiusMeters: 40,
                    requiresLocation: false
                ),
                CheckpointPackage(
                    order: 1,
                    clue: "Find something with wheels 🛞 — \"quotes\" & ünïcödé",
                    kindRaw: "object",
                    referencePrints: [],
                    thumbnail: nil,
                    targetLabel: "wheel",
                    suggestedClearThreshold: nil,
                    referenceLabels: nil,
                    latitude: 34.0224,
                    longitude: -118.2851,
                    radiusMeters: 25.5,
                    requiresLocation: true
                )
            ]
        )
    }

    @Test("formatVersion defaults to 1")
    func formatVersionDefault() {
        #expect(Self.sample().formatVersion == 1)
    }

    @Test("JSON encode → decode round-trips every field")
    func jsonRoundTrip() throws {
        let original = Self.sample()
        let data = try JSONEncoder().encode(original)
        let decoded = try JSONDecoder().decode(HuntPackage.self, from: data)
        #expect(decoded == original)
        #expect(decoded.checkpoints.map(\.order) == [0, 1])
        #expect(decoded.checkpoints[0].referencePrints == original.checkpoints[0].referencePrints)
        #expect(decoded.checkpoints[1].latitude == 34.0224)
        #expect(decoded.checkpoints[1].clue == original.checkpoints[1].clue)
    }

    @Test("an empty hunt round-trips")
    func emptyHuntRoundTrip() throws {
        let empty = HuntPackage(shareID: UUID(), title: "", hostName: "", checkpoints: [])
        let decoded = try JSONDecoder().decode(HuntPackage.self, from: JSONEncoder().encode(empty))
        #expect(decoded == empty)
    }

    @Test("load(from:) reads a .quarryhunt file written as JSON")
    func loadFromFile() throws {
        let original = Self.sample()
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString)
            .appendingPathExtension("quarryhunt")
        try JSONEncoder().encode(original).write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }

        #expect(try HuntPackage.load(from: url) == original)
    }

    @Test("load(from:) throws on a file that isn't a hunt")
    func loadFromGarbage() throws {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString)
            .appendingPathExtension("quarryhunt")
        try Data("not a hunt".utf8).write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }

        #expect(throws: (any Error).self) { try HuntPackage.load(from: url) }
    }

    @Test("UTType.quarryHunt keeps its identifier (Info.plist declares com.quarryapp.hunt)")
    func utTypeIdentifier() {
        // Keep this identifier through the GooseChase rename, or older .quarryhunt files stop opening.
        #expect(UTType.quarryHunt.identifier == "com.quarryapp.hunt")
    }
}

@MainActor
@Suite("NearbyMessage wire format")
struct NearbyMessageTests {

    static let player = PlayerProgress(
        id: "B8E3A1F2-0000-4000-8000-000000000001",
        name: "Maya",
        cleared: 2,
        total: 5,
        finishedAt: nil,
        updatedAt: Date(timeIntervalSinceReferenceDate: 800_000_000)
    )

    private func roundTrip(_ message: NearbyMessage) throws -> NearbyMessage {
        try NearbyMessage.decode(message.encoded())
    }

    @Test(".hello round-trips")
    func hello() throws {
        guard case .hello(let p) = try roundTrip(.hello(player: Self.player)) else {
            Issue.record("decoded to a different case"); return
        }
        #expect(p == Self.player)
    }

    @Test(".hunt round-trips")
    func hunt() throws {
        let package = HuntPackageTests.sample()
        guard case .hunt(let decoded) = try roundTrip(.hunt(package)) else {
            Issue.record("decoded to a different case"); return
        }
        #expect(decoded == package)
    }

    @Test(".start(at:) round-trips the exact start time")
    func start() throws {
        let date = Date(timeIntervalSinceReferenceDate: 800_000_123.25)
        guard case .start(let decoded) = try roundTrip(.start(at: date)) else {
            Issue.record("decoded to a different case"); return
        }
        #expect(decoded == date)
    }

    @Test(".progress and .leaderboard round-trip")
    func progressAndLeaderboard() throws {
        var finished = Self.player
        finished.id = "other"
        finished.cleared = 5
        finished.finishedAt = Date(timeIntervalSinceReferenceDate: 800_000_500)

        guard case .progress(let p) = try roundTrip(.progress(finished)) else {
            Issue.record("decoded to a different case"); return
        }
        #expect(p == finished)

        guard case .leaderboard(let list) = try roundTrip(.leaderboard([finished, Self.player])) else {
            Issue.record("decoded to a different case"); return
        }
        #expect(list == [finished, Self.player])
    }

    @Test("decode rejects garbage")
    func garbage() {
        #expect(throws: (any Error).self) { try NearbyMessage.decode(Data("{}".utf8)) }
        #expect(throws: (any Error).self) { try NearbyMessage.decode(Data()) }
    }
}

@MainActor
@Suite("Hints (Phase 2 step 3)")
struct HintTests {

    @Test("package round-trips a hint, and nil hint stays nil")
    func roundTrip() throws {
        var pkg = HuntPackageTests.sample()
        pkg.checkpoints[0].hint = "Look near the cold things 🧊"
        let decoded = try JSONDecoder().decode(HuntPackage.self, from: JSONEncoder().encode(pkg))
        #expect(decoded == pkg)
        #expect(decoded.checkpoints[0].hint == "Look near the cold things 🧊")
        #expect(decoded.checkpoints[1].hint == nil)
    }

    @Test("an older package with no hint key still decodes")
    func oldPackageDecodes() throws {
        let pkg = HuntPackageTests.sample()
        let data = try JSONEncoder().encode(pkg)
        var json = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        var cps = try #require(json["checkpoints"] as? [[String: Any]])
        for i in cps.indices { cps[i].removeValue(forKey: "hint") }
        json["checkpoints"] = cps
        let stripped = try JSONSerialization.data(withJSONObject: json)
        let decoded = try JSONDecoder().decode(HuntPackage.self, from: stripped)
        #expect(decoded.checkpoints.allSatisfy { $0.hint == nil })
    }

    @Test("Hunt → package → Hunt keeps the hint; blank hints are dropped")
    func swiftDataConversion() {
        let hunt = Hunt(title: "H")
        let a = Checkpoint(order: 0, clue: "a", kind: .exactMatch); a.hint = "  warm  "
        let b = Checkpoint(order: 1, clue: "b", kind: .exactMatch); b.hint = "   "
        hunt.checkpoints = [a, b]
        let pkg = HuntPackage(hunt: hunt)
        #expect(pkg.formatVersion == 5)
        #expect(pkg.checkpoints[0].hint == "warm")
        #expect(pkg.checkpoints[1].hint == nil)
    }

    @Test("split math: penalty only when a hint was used, never negative")
    func splitMath() {
        #expect(HuntSession.hintPenalty == 30)
        #expect(HuntSession.split(elapsed: 42, hintUsed: false) == 42)
        #expect(HuntSession.split(elapsed: 42, hintUsed: true) == 72)
        #expect(HuntSession.split(elapsed: -5, hintUsed: false) == 0)
    }

    @Test("session: hint adds 30 s to that split and the total, once, and is counted")
    func sessionTiming() {
        let hunt = Hunt(title: "H")
        let a = Checkpoint(order: 0, clue: "a", kind: .exactMatch); a.hint = "hint a"
        let b = Checkpoint(order: 1, clue: "b", kind: .exactMatch)
        let c = Checkpoint(order: 2, clue: "c", kind: .exactMatch); c.hint = "hint c"
        hunt.checkpoints = [a, b, c]
        let session = HuntSession(hunt: hunt)
        session.start()
        let t0 = Date.now

        #expect(session.useHint() == true)
        #expect(session.useHint() == true)       // viewing again doesn't double charge
        #expect(session.hintsUsed == 1)
        session.clearCurrent(at: t0.addingTimeInterval(10))
        session.advance()

        #expect(session.useHint() == false)      // checkpoint b has no hint
        session.clearCurrent(at: t0.addingTimeInterval(25))
        session.advance()

        #expect(session.useHint() == true)
        session.clearCurrent(at: t0.addingTimeInterval(40))
        session.advance()

        #expect(session.isFinished)
        #expect(session.splits.count == 3)
        // ~10+30, ~15, ~15+30 (the first split also includes the tiny gap between start() and t0)
        #expect(abs(session.splits[0] - 40) < 1)
        #expect(abs(session.splits[1] - 15) < 1)
        #expect(abs(session.splits[2] - 45) < 1)
        #expect(session.hintsUsed == 2)
        #expect(session.hintPenaltyTotal == 60)
        #expect(abs(session.totalTime - 100) < 1.5)
        #expect(session.usedHint(at: 0) && !session.usedHint(at: 1) && session.usedHint(at: 2))
    }
}

@MainActor
@Suite("Hunt mode (location is a hunt-level setting)")
struct HuntModeTests {

    @Test("hunts default to standard; unknown raw values are standard")
    func defaults() {
        let hunt = Hunt(title: "H")
        #expect(hunt.mode == .standard)
        #expect(hunt.modeRaw == nil)
        hunt.modeRaw = "somethingNew"
        #expect(hunt.mode == .standard)
        hunt.mode = .location
        #expect(hunt.isLocationHunt)
        hunt.mode = .standard
        #expect(hunt.modeRaw == nil)
    }

    @Test("package round-trips the mode; standard writes none; old packages decode as standard")
    func packageRoundTrip() throws {
        let hunt = Hunt(title: "H")
        #expect(HuntPackage(hunt: hunt).mode == nil)
        hunt.mode = .location
        let pkg = HuntPackage(hunt: hunt)
        #expect(pkg.mode == "location")
        let decoded = try JSONDecoder().decode(HuntPackage.self, from: JSONEncoder().encode(pkg))
        #expect(decoded.mode == "location")

        var json = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(pkg)) as? [String: Any])
        json.removeValue(forKey: "mode")
        let old = try JSONDecoder().decode(HuntPackage.self, from: JSONSerialization.data(withJSONObject: json))
        #expect(old.mode == nil)
    }

    @Test("a standard hunt never gates on location, even if a checkpoint has a pin and the flag")
    func standardNeverGates() {
        let hunt = Hunt(title: "H")
        let cp = Checkpoint(order: 0, clue: "a", kind: .exactMatch)
        cp.latitude = 1; cp.longitude = 2; cp.requiresLocation = true
        hunt.checkpoints = [cp]
        #expect(cp.isLocationGated == false)
        #expect(hunt.needsLocationPermission == false)
    }

    @Test("location hunt: gated only for photo + within range with a pin")
    func locationGating() {
        let hunt = Hunt(title: "H")
        hunt.mode = .location
        let photoOnly = Checkpoint(order: 0, clue: "a", kind: .exactMatch)
        photoOnly.latitude = 1; photoOnly.longitude = 2
        let noPin = Checkpoint(order: 1, clue: "b", kind: .exactMatch)
        noPin.requiresLocation = true
        hunt.checkpoints = [photoOnly, noPin]
        #expect(photoOnly.isLocationGated == false)
        #expect(noPin.isLocationGated == false)
        #expect(hunt.needsLocationPermission == false)

        let ranged = Checkpoint(order: 2, clue: "c", kind: .exactMatch)
        ranged.latitude = 1; ranged.longitude = 2; ranged.requiresLocation = true
        hunt.checkpoints.append(ranged)
        #expect(ranged.isLocationGated)
        #expect(hunt.needsLocationPermission)
    }

    @Test("permission status mapping")
    func permissionMapping() {
        #expect(LocationPermission.isUsable(.authorizedWhenInUse))
        #expect(LocationPermission.isUsable(.authorizedAlways))
        #expect(!LocationPermission.isUsable(.denied))
        #expect(!LocationPermission.isUsable(.notDetermined))
        #expect(LocationPermission.isDenied(.denied))
        #expect(LocationPermission.isDenied(.restricted))
        #expect(!LocationPermission.isDenied(.notDetermined))
    }
}

@MainActor
@Suite("Min reference photos in the package")
struct MinPhotosPackageTests {
    @Test("round-trips, and old packages without it decode as nil (→ base minimum on import)")
    func roundTrip() throws {
        let hunt = Hunt(title: "H")
        let cp = Checkpoint(order: 0, clue: "a", kind: .exactMatch)
        cp.minReferencePhotos = 4
        hunt.checkpoints = [cp]
        let pkg = HuntPackage(hunt: hunt)
        #expect(pkg.checkpoints[0].minReferencePhotos == 4)
        let decoded = try JSONDecoder().decode(HuntPackage.self, from: JSONEncoder().encode(pkg))
        #expect(decoded.checkpoints[0].minReferencePhotos == 4)

        var json = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(pkg)) as? [String: Any])
        var cps = try #require(json["checkpoints"] as? [[String: Any]])
        cps[0].removeValue(forKey: "minReferencePhotos")
        json["checkpoints"] = cps
        let old = try JSONDecoder().decode(HuntPackage.self, from: JSONSerialization.data(withJSONObject: json))
        #expect(old.checkpoints[0].minReferencePhotos == nil)
    }
}
