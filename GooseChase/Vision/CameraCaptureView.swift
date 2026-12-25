//
// CameraCaptureView.swift · OWNER: Person A
//
import AVFoundation
import SwiftUI
import SwiftData
import UIKit

/// Presents the back camera and returns one UIImage per successful shutter tap.
/// Stays open for additional photos; the caller may dismiss from onCaptured.
/// Close/cancellation never calls onCaptured. Images are not saved to Photos.
struct CameraCaptureView: View {
    /// What this capture should verify against.
    enum VerificationMode {
        /// Feature-print matching against the creator's reference photos (today's default
        /// behavior, unchanged). An empty array blocks verification — the creator hasn't
        /// added reference photos yet. `referenceLabels` is only read when
        /// MatchPolicy.useClassificationSignal is on.
        case exactMatch(referencePrints: [Data], referenceLabels: [String])
        /// Object checkpoints never have reference prints to match against, so unlike an
        /// empty exactMatch array this never blocks verification. Until Vision classification
        /// lands as a second signal (Phase 1 step 4), any captured photo clears it.
        case object(targetLabel: String)
    }

    var title: String = "Reference photo"
    var message: String = "Frame the object, then take a photo."
    /// nil keeps plain reference-photo capture (no scoring, any photo succeeds).
    var verification: VerificationMode? = nil
    /// Tuning knobs for exactMatch scoring. `.default` reproduces Phase 0's behavior exactly.
    var policy: MatchPolicy = .default
    let onCaptured: (UIImage) -> Void

    /// Reference prints to score live/still photos against, or nil when there's nothing to
    /// score (plain capture, or an object checkpoint awaiting classification support).
    var referencePrintsForMatching: [Data]? {
        if case .exactMatch(let prints, _) = verification { return prints }
        return nil
    }

    /// Reference classification labels for the still-photo confirm, when
    /// MatchPolicy.useClassificationSignal is on.
    var referenceLabelsForMatching: [String] {
        if case .exactMatch(_, let labels) = verification { return labels }
        return []
    }

    /// True only for an exactMatch checkpoint with no reference photos yet — never for object
    /// checkpoints, which have no reference photos by design.
    var isBlocked: Bool {
        if case .exactMatch(let prints, _) = verification { return prints.isEmpty }
        return false
    }

    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.openURL) private var openURL
    @State private var camera = CameraSession()
    @State private var isReady = false
    @State private var isCapturing = false
    @State private var isVisible = false
    @State private var accessDenied = false
    @State private var status = "Starting camera…"
    @State private var lastPhoto: UIImage?
    @State private var rotationAngle: CGFloat = 90
    @State private var generation = UUID()
    @State private var retryID = 0

    @State private var matchScore = 0.0
    @State private var matchingSince: ContinuousClock.Instant?
    @State private var lastMatchTime: ContinuousClock.Instant?
    @State private var didClear = false
    @State private var errorFeedback = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            CameraPreview(session: camera.session, isReady: isReady, captureAngle: $rotationAngle)
                .ignoresSafeArea()
                .accessibilityHidden(true)
            if !isReady {
                CameraStatusView(status: status, accessDenied: accessDenied) {
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        openURL(url)
                    }
                } retry: {
                    retryID += 1
                }
            }
        }
        .safeAreaInset(edge: .top) {
            HStack(alignment: .top) {
                Button("Close", systemImage: "xmark") {
                    deactivate()
                    dismiss()
                }
                .buttonStyle(.glass)
                Text(title)
                    .font(.headline)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding()
            .background(.black.opacity(reduceTransparency ? 1 : 0.8))
        }
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 12) {
                if let lastPhoto {
                    Image(uiImage: lastPhoto)
                        .resizable()
                        .scaledToFit()
                        .frame(height: 100)
                        .accessibilityLabel("Last captured photo")
                }
                Text(isBlocked ? "Reference photos needed" : (isReady ? message : status))
                    .font(.subheadline)
                    .multilineTextAlignment(.center)
                if isReady, !status.isEmpty {
                    Text(status).font(.caption)
                }
                if referencePrintsForMatching != nil {
                    Text("Match \(matchScore, format: .percent.precision(.fractionLength(0)))")
                        .font(.headline)
                    if isBlocked {
                        Text("Add reference photos to this checkpoint before verifying.")
                            .font(.subheadline)
                    }
                }
                Button {
                    capturePhoto()
                } label: {
                    if referencePrintsForMatching != nil {
                        ZStack {
                            Circle().stroke(.gray, lineWidth: 6)
                            Circle().trim(from: 0, to: matchScore)
                                .stroke(didClear ? Brand.Camera.success : Brand.Camera.text,
                                        style: StrokeStyle(lineWidth: 6, lineCap: .round))
                                .rotationEffect(.degrees(-90))
                                .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: matchScore)
                            Image(systemName: didClear ? "checkmark" : "camera.fill")
                                .font(.title)
                                .foregroundStyle(Brand.Camera.text)
                        }
                        .background(.black, in: .circle)
                        .frame(width: 72, height: 72)
                        .padding(6)
                    } else {
                        Label(isCapturing ? "Taking photo…" : "Take photo", systemImage: "camera.circle.fill")
                            .font(.title2)
                            .frame(maxWidth: .infinity, minHeight: 44)
                    }
                }
                .foregroundStyle(Brand.ink)
                .buttonStyle(.borderedProminent)
                .accessibilityLabel(isCapturing ? "Verifying photo" : "Take photo")
                .disabled(!isReady || isCapturing || scenePhase != .active || didClear || isBlocked)
            }
            .padding()
            .background(.black.opacity(reduceTransparency ? 1 : 0.8))
        }
        .foregroundStyle(.white)
        .tint(Brand.Camera.accent)
        .sensoryFeedback(.success, trigger: didClear)
        .sensoryFeedback(.error, trigger: errorFeedback)
        .task(id: generation) { await monitorMatch() }
        .onAppear { isVisible = true }
        .onDisappear { deactivate() }
        .task(id: scenePhase) { await updateCamera() }
        .task(id: retryID) {
            if retryID > 0 { await updateCamera() }
        }
        .task {
            for await notification in NotificationCenter.default.notifications(named: AVCaptureSession.wasInterruptedNotification, object: nil) {
                guard let session = notification.object as? AVCaptureSession, session === camera.session else { continue }
                generation = UUID()
                isReady = false
                isCapturing = false
                status = "Camera interrupted. Try again when it is available."
            }
        }
        .task {
            for await notification in NotificationCenter.default.notifications(named: AVCaptureSession.interruptionEndedNotification, object: nil) {
                guard let session = notification.object as? AVCaptureSession, session === camera.session else { continue }
                if isVisible, scenePhase == .active { retryID += 1 }
            }
        }
        .task {
            for await notification in NotificationCenter.default.notifications(named: AVCaptureSession.runtimeErrorNotification, object: nil) {
                guard let session = notification.object as? AVCaptureSession, session === camera.session else { continue }
                generation = UUID()
                isReady = false
                isCapturing = false
                status = "Camera unavailable. Try opening it again."
                camera.stop()
            }
        }
    }

    private func monitorMatch() async {
        matchingSince = nil
        lastMatchTime = nil
        matchScore = 0
        guard let references = referencePrintsForMatching, !references.isEmpty else { return }
        let request = generation
        while !Task.isCancelled, generation == request, !didClear {
            let started = ContinuousClock.now
            if isVisible, isReady, scenePhase == .active, !isCapturing {
                do {
                    let score = try await camera.matchScore(references: references, rotationAngle: rotationAngle, policy: policy)
                    guard !Task.isCancelled, generation == request, isVisible, isReady,
                          scenePhase == .active, !didClear else { return }
                    if !isCapturing {
                        matchScore = score ?? 0
                        let now = ContinuousClock.now
                        // A missing frame or long gap cannot count toward a continuous hold.
                        if score != nil, matchScore >= policy.clearThreshold {
                            if let lastMatchTime, lastMatchTime.duration(to: now) > .milliseconds(400) {
                                matchingSince = nil
                            }
                            if matchingSince == nil { matchingSince = now }
                            lastMatchTime = now
                            if let matchingSince, matchingSince.duration(to: now) >= .milliseconds(500) {
                                capturePhoto()
                            }
                        } else {
                            matchingSince = nil
                            lastMatchTime = nil
                        }
                    }
                } catch {
                    guard !Task.isCancelled, generation == request else { return }
                    matchScore = 0
                    matchingSince = nil
                    lastMatchTime = nil
                    status = "Unable to compare. Try again or retake the reference photos."
                    print("⚠️ Vision comparison failed:", error)
                }
            } else {
                matchingSince = nil
                lastMatchTime = nil
            }
            do {
                try await Task.sleep(until: started.advanced(by: .milliseconds(200)), clock: .continuous)
            } catch { return }
        }
    }

    private func updateCamera() async {
        let request = UUID()
        generation = request
        isReady = false
        isCapturing = false
        guard scenePhase == .active else {
            camera.stop()
            status = "Camera paused."
            return
        }
        status = "Starting camera…"
        var authorization = AVCaptureDevice.authorizationStatus(for: .video)
        if authorization == .notDetermined {
            _ = await AVCaptureDevice.requestAccess(for: .video)
            authorization = AVCaptureDevice.authorizationStatus(for: .video)
        }
        guard !Task.isCancelled, generation == request, isVisible else { return }
        accessDenied = authorization == .denied
        guard authorization == .authorized else {
            status = authorization == .restricted
                ? "Camera access is restricted on this device."
                : "Allow camera access in Settings to take photos."
            camera.stop()
            return
        }
        do {
            try await camera.start()
            guard !Task.isCancelled, generation == request, isVisible else { return }
            isReady = true
            status = ""
        } catch {
            guard !Task.isCancelled, generation == request, isVisible else { return }
            status = "The back camera is unavailable. Try again on your iPhone."
        }
    }

    private func deactivate() {
        isVisible = false
        generation = UUID()
        isReady = false
        camera.stop()
    }

    private func capturePhoto() {
        guard isReady, !isCapturing, !didClear, !isBlocked else { return }
        matchingSince = nil
        isCapturing = true
        let request = generation
        let angle = rotationAngle
        Task {
            do {
                let data = try await camera.capture(rotationAngle: angle)
                guard isVisible, scenePhase == .active, generation == request else { return }
                guard let image = UIImage(data: data) else {
                    throw CameraSession.CameraError.captureFailed
                }
                if let references = referencePrintsForMatching {
                    let result = try await camera.evaluateExactMatch(
                        photo: data, referencePrints: references, referenceLabels: referenceLabelsForMatching, policy: policy
                    )
                    guard isVisible, scenePhase == .active, generation == request, !didClear else { return }
                    matchScore = result.score
                    guard result.cleared else {
                        isCapturing = false
                        status = "Not quite. Try another angle."
                        errorFeedback += 1
                        return
                    }
                    didClear = true
                } else if case .object(let targetLabel) = verification {
                    // Without classification (the default), any captured photo clears an object
                    // checkpoint — the interim fix for the Phase 1 step 1 bug. With
                    // MatchPolicy.useClassificationSignal on, it clears only on a label match.
                    let result = await camera.evaluateObject(photo: data, targetLabel: targetLabel, policy: policy)
                    guard isVisible, scenePhase == .active, generation == request, !didClear else { return }
                    guard result.cleared else {
                        isCapturing = false
                        status = "Not quite. Try another angle."
                        errorFeedback += 1
                        return
                    }
                    didClear = true
                }
                lastPhoto = image
                isCapturing = false
                status = "Photo captured."
                onCaptured(image)
            } catch {
                guard isVisible, generation == request else { return }
                print("⚠️ Photo capture failed:", error)
                isCapturing = false
                status = "Couldn’t capture or verify the photo. Please try again."
                errorFeedback += 1
            }
        }
    }
}

private struct CameraStatusView: View {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    let status: String
    let accessDenied: Bool
    let openSettings: () -> Void
    let retry: () -> Void

    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "camera").font(.largeTitle)
            Text(status).multilineTextAlignment(.center)
            if accessDenied {
                Button("Open Settings", action: openSettings)
                    .foregroundStyle(Brand.ink)
                    .buttonStyle(.borderedProminent)
            } else {
                Button("Try again", action: retry)
                    .buttonStyle(.bordered)
            }
        }
        .padding()
        .foregroundStyle(Brand.Camera.text)
        .tint(Brand.Camera.accent)
        .background(.black.opacity(reduceTransparency ? 1 : 0.8), in: RoundedRectangle(cornerRadius: 16))
        .padding()
    }
}

private struct CameraPreview: UIViewRepresentable {
    let session: AVCaptureSession
    let isReady: Bool
    @Binding var captureAngle: CGFloat

    func makeUIView(context: Context) -> PreviewView {
        let view = PreviewView()
        view.previewLayer.session = session
        view.previewLayer.videoGravity = .resizeAspectFill
        return view
    }

    func updateUIView(_ view: PreviewView, context: Context) {
        guard isReady else { return }
        view.configureRotation { angle in
            captureAngle = angle
        }
    }

    static func dismantleUIView(_ view: PreviewView, coordinator: ()) {
        view.previewLayer.session = nil
    }
}

private final class PreviewView: UIView {
    let previewLayer = AVCaptureVideoPreviewLayer()

    override init(frame: CGRect) {
        super.init(frame: frame)
        layer.addSublayer(previewLayer)
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        layer.addSublayer(previewLayer)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        previewLayer.frame = bounds
    }
    private var rotationCoordinator: AVCaptureDevice.RotationCoordinator?
    private var previewObservation: NSKeyValueObservation?
    private var captureObservation: NSKeyValueObservation?

    func configureRotation(onCaptureAngle: @escaping (CGFloat) -> Void) {
        guard rotationCoordinator == nil,
              let input = previewLayer.session?.inputs.first as? AVCaptureDeviceInput else { return }
        let coordinator = AVCaptureDevice.RotationCoordinator(device: input.device, previewLayer: previewLayer)
        rotationCoordinator = coordinator
        previewObservation = coordinator.observe(\.videoRotationAngleForHorizonLevelPreview, options: [.initial, .new]) { [weak self] coordinator, _ in
            let angle = coordinator.videoRotationAngleForHorizonLevelPreview
            Task { @MainActor [weak self] in
                guard let connection = self?.previewLayer.connection,
                      connection.isVideoRotationAngleSupported(angle) else { return }
                connection.videoRotationAngle = angle
            }
        }
        captureObservation = coordinator.observe(\.videoRotationAngleForHorizonLevelCapture, options: [.initial, .new]) { coordinator, _ in
            let angle = coordinator.videoRotationAngleForHorizonLevelCapture
            Task { @MainActor in onCaptureAngle(angle) }
        }
    }
}

#Preview("Reference capture") {
    CameraCaptureView { _ in }
        .modelContainer(for: [Hunt.self, Checkpoint.self], inMemory: true)
}

#Preview("Camera access denied") {
    CameraStatusView(status: "Allow camera access in Settings to take photos.", accessDenied: true, openSettings: {}, retry: {})
        .modelContainer(for: [Hunt.self, Checkpoint.self], inMemory: true)
}
