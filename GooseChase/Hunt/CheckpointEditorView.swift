//
//  CheckpointEditorView.swift  ·  OWNER: Person B (hunt flow)
//  Form editor for one Checkpoint: set the clue and capture up to 3 reference photos.
//  Calling VisionMatcher.makeReferencePrint on a background task keeps Vision off the main thread.
//

import SwiftUI
import SwiftData
import CoreLocation

struct CheckpointEditorView: View {
    @Bindable var checkpoint: Checkpoint

    @State private var capturedImages: [UIImage] = []
    @State private var isProcessing = false
    @State private var errorMessage: String?
    @State private var showingPicker = false
    /// Advisory-only feedback (Phase 1 step 5) on the most recently added reference photo.
    @State private var qualityWarnings: [ReferencePhotoQuality.Warning] = []

    /// Phase 2 step 2: calm, never-blocking nudge about the spread of reference angles.
    @State private var angleAdvice: ReferenceAngleAdvice.Advice?

    /// Phase 2 step 5: pinning the checkpoint to the creator's current location.
    @State private var tracker = LocationTracker()
    @State private var isPinning = false
    @State private var pinMessage: String?

    @FocusState private var isEditingText: Bool

    var body: some View {
        Form {
            // MARK: Clue
            Section("01 · Write the clue") {
                TextField("Describe what to find", text: $checkpoint.clue, axis: .vertical)
                    .focused($isEditingText)
                    .lineLimit(3...6)
                    .font(.system(.title3, design: .rounded).weight(.semibold))
                    .padding(.vertical, 8)
            }
            .listRowBackground(Brand.surface)

            // MARK: Hint (optional)
            Section {
                TextField("Optional hint", text: hintBinding, axis: .vertical)
                    .focused($isEditingText)
                    .lineLimit(1...4)
            } header: {
                Text("Hint (optional)")
            } footer: {
                Text("Players can reveal it for a \(Int(HuntSession.hintPenalty)) second penalty.")
                    .foregroundStyle(Brand.textSecondary)
            }
            .listRowBackground(Brand.surface)

            // MARK: Location (location hunts only)
            if checkpoint.hunt?.isLocationHunt == true {
                locationSection
            }

            // MARK: Reference photos
            Section {
                // One slot per saved reference photo. capturedImages is always a prefix of the saved
                // prints (this session's photos, or the saved thumbnail for the first one on re-open),
                // so slot i shows capturedImages[i] when there is one. Each can be removed.
                if !checkpoint.referencePrints.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 12) {
                            ForEach(0..<checkpoint.referencePrints.count, id: \.self) { index in
                                photoSlot(at: index)
                            }
                        }
                        .padding(.vertical, 4)
                    }
                    .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
                }

                if checkpoint.referencePrints.isEmpty {
                    VStack(alignment: .leading, spacing: 12) {
                        Image(systemName: "camera.viewfinder")
                            .font(.largeTitle)
                            .foregroundStyle(Brand.orange)
                            .accessibilityHidden(true)
                        Text("Give the camera something to recognize.")
                            .font(Metrics.heading)
                        Text("Photograph the object from a few angles. Players will match it with their camera.")
                            .font(.subheadline)
                            .foregroundStyle(Brand.textSecondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 12)
                }

                // Processing indicator while Vision is running
                if isProcessing {
                    HStack(spacing: 10) {
                        ProgressView()
                        Text("Processing photo…")
                            .font(.subheadline)
                            .foregroundStyle(Brand.textSecondary)
                    }
                } else if checkpoint.referencePrints.count < ReferencePhotoRules.maximum {
                    Button {
                        isEditingText = false
                        showingPicker = true
                    } label: {
                        Label(
                            "Add photo",
                            systemImage: capturedImages.isEmpty ? "camera" : "plus"
                        )
                    }
                }

                // Inline error message (never fatalError per SPEC §11)
                if let message = errorMessage {
                    Label(message, systemImage: "exclamationmark.triangle")
                        .font(.subheadline)
                        .foregroundStyle(.red)
                }

                // Advisory-only photo-quality feedback (Phase 1 step 5): never blocks saving.
                if !qualityWarnings.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(Array(qualityWarnings.enumerated()), id: \.offset) { _, warning in
                            Label(warning.message, systemImage: warning.symbol)
                                .font(.subheadline)
                                .foregroundStyle(Brand.warning)
                        }
                    }
                    .padding(.vertical, 2)
                }

                // Phase 2: why the minimum was raised (calm, explanatory, never blocking saving).
                if let why = ReferencePhotoRules.explanation(minimum: checkpoint.minReferencePhotos,
                                                             photoCount: checkpoint.referencePrints.count) {
                    Label(why, systemImage: "photo.stack")
                        .font(.subheadline)
                        .foregroundStyle(Brand.textSecondary)
                        .padding(.vertical, 2)
                }

                // Phase 2 step 2: angle nudge (in-between angles, or a different side).
                if let angleAdvice {
                    Label(angleAdvice.message, systemImage: angleAdvice.symbol)
                        .font(.subheadline)
                        .foregroundStyle(Brand.textSecondary)
                        .padding(.vertical, 2)
                }

            } header: {
                Text("02 · Add reference photos")
            } footer: {
                Text("\(checkpoint.referencePrints.count) of \(checkpoint.effectiveMinimumPhotos) needed added (up to \(ReferencePhotoRules.maximum)). Try a few angles so the camera can recognize it.")
                    .foregroundStyle(Brand.textSecondary)
            }
            .listRowBackground(Brand.surface)
        }
        .scrollDismissesKeyboard(.interactively)
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                if isEditingText {
                    Spacer()
                    Button("Done") { isEditingText = false }
                }
            }
        }
        .onDisappear { isEditingText = false }
        .scrollContentBackground(.hidden)
        .background(Brand.canvas)
        .foregroundStyle(Brand.textPrimary)
        .navigationTitle("Checkpoint \(checkpoint.order + 1)")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showingPicker) {
            CameraPicker { image in
                handlePickedImage(image)
            }
            .presentationBackground(Brand.surface)
        }
        .onAppear {
            // Seed the display with the saved thumbnail so the strip shows up on re-open.
            if capturedImages.isEmpty,
               let data = checkpoint.thumbnail,
               let image = UIImage(data: data) {
                capturedImages = [image]
            }
            updateAngleAdvice()
        }
    }

    // MARK: - Photo handling

    /// Runs the Vision feature-print computation off the main thread, then stores
    /// the result on the Checkpoint and updates local display state.
    private func handlePickedImage(_ image: UIImage) {
        isProcessing = true
        errorMessage = nil
        qualityWarnings = []

        Task {
            defer { isProcessing = false }
            do {
                // Heavy Vision work runs on a background thread (required by SPEC §11).
                let printData = try await Task.detached {
                    try VisionMatcher.makeReferencePrint(from: image)
                }.value
                // Best-effort: classification labels are a secondary signal (Phase 1 step 4,
                // off by default), so a failure here shouldn't block saving the reference photo.
                let newLabels = (try? await Task.detached {
                    try VisionMatcher.classify(image)
                }.value) ?? []
                // Phase 1 step 5: advisory-only quality checks, against the prints saved so
                // far (before this one is added) so a near-duplicate check has something to
                // compare against. Never blocks saving.
                let existingPrints = checkpoint.referencePrints
                let newWarnings = await Task.detached {
                    ReferencePhotoQuality.warnings(for: image, existingReferencePrints: existingPrints)
                }.value

                // Back on the main actor: mutate SwiftData model and local state.
                checkpoint.referencePrints.append(printData)
                capturedImages.append(image)
                if checkpoint.thumbnail == nil {
                    checkpoint.thumbnail = downsizedJPEG(image)
                }
                // Phase 1 step 3: recompute the suggested per-checkpoint threshold. Only used
                // when MatchPolicy.usePerCheckpointThresholds is on (off by default).
                checkpoint.suggestedClearThreshold = VisionMatcher.suggestedClearThreshold(
                    forReferencePrints: checkpoint.referencePrints
                )
                // Phase 1 step 4: merge in this photo's confident top labels (deduped, capped).
                // Only read when MatchPolicy.useClassificationSignal is on (off by default).
                let confidentLabels = newLabels.filter { $0.confidence >= 0.1 }.map(\.label)
                var mergedLabels = checkpoint.referenceLabels
                for label in confidentLabels where !mergedLabels.contains(label) {
                    mergedLabels.append(label)
                }
                checkpoint.referenceLabels = Array(mergedLabels.prefix(15))
                qualityWarnings = newWarnings
                // Phase 2: adaptive minimum, recomputed from the photos as they are now.
                await refreshMinimum()
                updateAngleAdvice()
            } catch {
                errorMessage = "Couldn't process photo — try again."
                print("⚠️ VisionMatcher.makeReferencePrint failed: \(error)")
            }
        }
    }

    @ViewBuilder
    private var locationSection: some View {
        Section {
            if let coordinate = checkpoint.coordinate {
                Label(String(format: "Pinned at %.5f, %.5f", coordinate.latitude, coordinate.longitude),
                      systemImage: "mappin.and.ellipse")
                    .font(.subheadline)
                Stepper(value: radiusBinding, in: LocationGeofence.radiusRange, step: 5) {
                    Text("Range: \(Int(checkpoint.radiusMeters)) m")
                }
                Picker("Clearing", selection: $checkpoint.requiresLocation) {
                    Text("Photo only").tag(false)
                    Text("Photo + within range").tag(true)
                }
                .pickerStyle(.segmented)
                Button("Remove pin", role: .destructive) {
                    checkpoint.coordinate = nil
                    checkpoint.requiresLocation = false
                    pinMessage = nil
                }
            }
            if isPinning {
                HStack(spacing: 10) {
                    ProgressView()
                    Text("Finding your location…")
                        .font(.subheadline)
                        .foregroundStyle(Brand.textSecondary)
                }
            } else {
                Button {
                    isEditingText = false
                    pinCurrentLocation()
                } label: {
                    Label(checkpoint.coordinate == nil ? "Pin to my current location" : "Move pin to here",
                          systemImage: "location.fill")
                }
            }
            if let pinMessage {
                Label(pinMessage, systemImage: "info.circle")
                    .font(.subheadline)
                    .foregroundStyle(Brand.textSecondary)
            }
        } header: {
            Text("Location (optional)")
        } footer: {
            Text("Stand where players should be and pin it. With \"Photo + within range\", players must be close to clear this checkpoint; \"Photo only\" works anywhere. GPS is weaker indoors, so pin outdoors if you can.")
                .foregroundStyle(Brand.textSecondary)
        }
        .listRowBackground(Brand.surface)
        .onDisappear { tracker.stop() }
    }

    private var radiusBinding: Binding<Double> {
        Binding(get: { checkpoint.radiusMeters },
                set: { checkpoint.radiusMeters = LocationGeofence.clampedRadius($0) })
    }

    /// Waits up to ~15 s for a reasonably precise fix, then pins it. Never blocks editing.
    private func pinCurrentLocation() {
        isPinning = true
        pinMessage = nil
        tracker.start()
        Task {
            defer { isPinning = false; tracker.stop() }
            for _ in 0..<30 {
                if tracker.authorizationDenied {
                    pinMessage = "Location is off for GooseChase. Turn it on in Settings to pin this spot."
                    return
                }
                if let fix = tracker.latest, fix.horizontalAccuracy >= 0,
                   fix.horizontalAccuracy <= LocationGeofence.maxPinAccuracy {
                    checkpoint.coordinate = fix.coordinate
                    if checkpoint.radiusMeters < LocationGeofence.radiusRange.lowerBound {
                        checkpoint.radiusMeters = LocationGeofence.defaultRadius
                    }
                    return
                }
                try? await Task.sleep(for: .milliseconds(500))
            }
            pinMessage = "Couldn't get a precise location. GPS is weak indoors, so try stepping outside or near a window."
        }
    }

    private var hintBinding: Binding<String> {
        Binding(get: { checkpoint.hint ?? "" },
                set: { checkpoint.hint = $0.isEmpty ? nil : $0 })
    }

    /// Recomputes the effective minimum from the current prints (it can fall as well as rise).
    private func refreshMinimum() async {
        let prints = checkpoint.referencePrints
        let minimum = await Task.detached {
            ReferencePhotoRules.recomputedMinimum(forReferencePrints: prints)
        }.value
        checkpoint.minReferencePhotos = minimum
    }

    @ViewBuilder
    private func photoSlot(at index: Int) -> some View {
        Group {
            if capturedImages.indices.contains(index) {
                Image(uiImage: capturedImages[index])
                    .resizable()
                    .scaledToFill()
            } else {
                Image(systemName: "photo")
                    .foregroundStyle(Brand.textSecondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Brand.wing)
            }
        }
        .frame(width: 80, height: 80)
        .clipShape(RoundedRectangle(cornerRadius: Metrics.thumbRadius))
        .overlay(alignment: .topTrailing) {
            Button {
                removePhoto(at: index)
            } label: {
                Image(systemName: "xmark")
                    .font(.caption.weight(.bold))
                    .frame(width: 18, height: 18)
            }
            .buttonStyle(.glass)
            .buttonBorderShape(.circle)
            .disabled(isProcessing)
            .offset(x: 6, y: -6)
            .accessibilityLabel("Remove reference photo \(index + 1)")
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Reference photo \(index + 1)")
    }

    /// Removes one reference photo, keeps the derived data in step, and recomputes the minimum.
    private func removePhoto(at index: Int) {
        guard checkpoint.referencePrints.indices.contains(index) else { return }
        checkpoint.referencePrints.remove(at: index)
        if capturedImages.indices.contains(index) { capturedImages.remove(at: index) }
        checkpoint.thumbnail = capturedImages.first.flatMap { downsizedJPEG($0) }
        checkpoint.suggestedClearThreshold = VisionMatcher.suggestedClearThreshold(
            forReferencePrints: checkpoint.referencePrints
        )
        if checkpoint.referencePrints.isEmpty { checkpoint.referenceLabels = [] }
        qualityWarnings = []
        updateAngleAdvice()
        Task {
            await refreshMinimum()
            updateAngleAdvice()
        }
    }

    private func updateAngleAdvice() {
        let prints = checkpoint.referencePrints
        angleAdvice = ReferenceAngleAdvice.advice(
            forPairwiseDistances: VisionMatcher.pairwiseDistances(forReferencePrints: prints),
            photoCount: prints.count
        )
    }

    /// Returns a ≤300 px JPEG for use as a thumbnail. Never stores full-size images per SPEC §11.
    private func downsizedJPEG(_ image: UIImage, maxDimension: CGFloat = 300) -> Data? {
        let scale = min(maxDimension / image.size.width,
                        maxDimension / image.size.height,
                        1)
        let newSize = CGSize(width: image.size.width * scale,
                             height: image.size.height * scale)
        let renderer = UIGraphicsImageRenderer(size: newSize)
        let resized = renderer.image { _ in
            image.draw(in: CGRect(origin: .zero, size: newSize))
        }
        return resized.jpegData(compressionQuality: 0.7)
    }
}

// MARK: - Preview

#Preview {
    let schema = Schema([Hunt.self, Checkpoint.self])
    let config = ModelConfiguration(isStoredInMemoryOnly: true)
    let container = try! ModelContainer(for: schema, configurations: config)
    let cp = Checkpoint(order: 0, clue: "Find the thing that keeps the milk cold.", kind: .exactMatch)
    container.mainContext.insert(cp)
    return NavigationStack {
        CheckpointEditorView(checkpoint: cp)
    }
    .modelContainer(container)
}
