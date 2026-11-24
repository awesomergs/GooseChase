//
//  CameraVerificationTests.swift  ·  GooseChaseTests
//  Bug fix (Phase 1 step 1): CheckpointKind.object checkpoints have no reference prints by
//  design, but CameraCaptureView's "block verification" check used to key off an empty
//  referencePrints array — which an object checkpoint always has — so it could never be
//  cleared. VerifyCameraView now sends .object checkpoints down a different VerificationMode
//  that CameraCaptureView never blocks.
//

import Foundation
import Testing
@testable import GooseChase

@MainActor
@Suite("Camera verification mode (object checkpoints are never blocked)")
struct CameraVerificationTests {

    @Test("object checkpoints map to .object, not .exactMatch")
    func objectChecksVerificationMode() {
        let cp = Checkpoint(order: 0, clue: "Find something round", kind: .object)
        cp.targetLabel = "ball"
        let view = VerifyCameraView(checkpoint: cp, onCleared: {})
        guard case .object = view.verificationMode else {
            Issue.record("expected .object, got \(view.verificationMode)")
            return
        }
    }

    @Test("exactMatch checkpoints map to .exactMatch with their reference prints")
    func exactMatchChecksVerificationMode() {
        let cp = Checkpoint(order: 0, clue: "Find the blue cup", kind: .exactMatch)
        cp.referencePrints = [Data([0x01, 0x02])]
        cp.referenceLabels = ["mug"]
        let view = VerifyCameraView(checkpoint: cp, onCleared: {})
        guard case .exactMatch(let prints, let labels) = view.verificationMode else {
            Issue.record("expected .exactMatch, got \(view.verificationMode)")
            return
        }
        #expect(prints == cp.referencePrints)
        #expect(labels == cp.referenceLabels)
    }

    @Test("the bug: .object is never blocked, even with zero reference prints")
    func objectIsNeverBlocked() {
        let camera = CameraCaptureView(verification: .object(targetLabel: "ball")) { _ in }
        #expect(camera.isBlocked == false)
        #expect(camera.referencePrintsForMatching == nil)
    }

    @Test("exactMatch with no reference prints yet is still blocked (unchanged, intentional)")
    func exactMatchWithNoPrintsIsStillBlocked() {
        let camera = CameraCaptureView(verification: .exactMatch(referencePrints: [], referenceLabels: [])) { _ in }
        #expect(camera.isBlocked == true)
    }

    @Test("exactMatch with reference prints is never blocked and scores against them")
    func exactMatchWithPrintsIsNotBlocked() {
        let prints = [Data([0x01]), Data([0x02])]
        let camera = CameraCaptureView(verification: .exactMatch(referencePrints: prints, referenceLabels: [])) { _ in }
        #expect(camera.isBlocked == false)
        #expect(camera.referencePrintsForMatching == prints)
    }

    @Test("plain capture (nil verification) is never blocked and never scored")
    func plainCaptureIsNotBlocked() {
        let camera = CameraCaptureView { _ in }
        #expect(camera.isBlocked == false)
        #expect(camera.referencePrintsForMatching == nil)
    }
}
