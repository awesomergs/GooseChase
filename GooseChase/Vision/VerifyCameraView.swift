//
// VerifyCameraView.swift · OWNER: Person A
//
import SwiftUI
import SwiftData

struct VerifyCameraView: View {
    let checkpoint: Checkpoint
    let onCleared: () -> Void

    var body: some View {
        CameraCaptureView(
            title: checkpoint.clue,
            message: "Frame the object and hold steady.",
            verification: verificationMode
        ) { _ in
            onCleared()
        }
    }

    var verificationMode: CameraCaptureView.VerificationMode {
        switch checkpoint.kind {
        case .exactMatch: .exactMatch(referencePrints: checkpoint.referencePrints)
        case .object: .object(targetLabel: checkpoint.targetLabel ?? "")
        }
    }
}

#Preview {
    VerifyCameraView(checkpoint: Checkpoint(order: 0, clue: "Find the blue cup.", kind: .exactMatch), onCleared: {})
        .modelContainer(for: [Hunt.self, Checkpoint.self], inMemory: true)
}
