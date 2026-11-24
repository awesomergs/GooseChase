//
// VerifyCameraView.swift · OWNER: Person A
//
import SwiftUI
import SwiftData

struct VerifyCameraView: View {
    let checkpoint: Checkpoint
    /// Base policy; `.default` reproduces Phase 0's behavior exactly. Per-checkpoint
    /// thresholds (Phase 1 step 3) only kick in when this policy enables them.
    var policy: MatchPolicy = .default
    let onCleared: () -> Void

    var body: some View {
        CameraCaptureView(
            title: checkpoint.clue,
            message: "Frame the object and hold steady.",
            verification: verificationMode,
            policy: effectivePolicy
        ) { _ in
            onCleared()
        }
    }

    var verificationMode: CameraCaptureView.VerificationMode {
        switch checkpoint.kind {
        case .exactMatch: .exactMatch(referencePrints: checkpoint.referencePrints, referenceLabels: checkpoint.referenceLabels)
        case .object: .object(targetLabel: checkpoint.targetLabel ?? "")
        }
    }

    /// Swaps in the checkpoint's own suggested threshold when per-checkpoint thresholds are
    /// enabled and one has been computed; otherwise `policy` is used unchanged.
    var effectivePolicy: MatchPolicy {
        var resolved = policy
        if policy.usePerCheckpointThresholds, let suggested = checkpoint.suggestedClearThreshold {
            resolved.clearThreshold = suggested
        }
        return resolved
    }
}

#Preview {
    VerifyCameraView(checkpoint: Checkpoint(order: 0, clue: "Find the blue cup.", kind: .exactMatch), onCleared: {})
        .modelContainer(for: [Hunt.self, Checkpoint.self], inMemory: true)
}
