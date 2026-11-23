import SwiftUI
import PhotosUI

struct FaceEditorView: View {
    @EnvironmentObject var settings: AppSettingsManager
    @Environment(\.dismiss) var dismiss

    @State private var selectedPhoto: PhotosPickerItem?
    @State private var faceImage: UIImage?
    @State private var showCropper = false
    @State private var showPreview = false

    var body: some View {
        NavigationStack {
            ZStack {
                Color(hex: "05060c").ignoresSafeArea()

                ScrollView {
                    VStack(spacing: 24) {
                        // Current Face Preview
                        facePreviewSection

                        // Photo Picker
                        photoPickerSection

                        // Face Configuration Sliders
                        if faceImage != nil {
                            slidersSection
                        }

                        // Actions
                        actionsSection
                    }
                    .padding(.horizontal, 20)
                }
                .navigationTitle("Face Editor")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .navigationBarLeading) {
                        Button("Cancel") { dismiss() }
                    }
                    ToolbarItem(placement: .navigationBarTrailing) {
                        Button("Save") { saveFace() }
                            .fontWeight(.semibold)
                    }
            }
        }
    }

    // MARK: - Sections

    private var facePreviewSection: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 20)
                .fill(Color.white.opacity(0.03))
                .overlay(
                    RoundedRectangle(cornerRadius: 20)
                        .stroke(Color.white.opacity(0.05), lineWidth: 1)
                )

            if let image = faceImage {
                Image(uiImage: image)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(height: 300)
                    .clipShape(RoundedRectangle(cornerRadius: 16))
                    .overlay(
                        FaceOverlayView(config: settings.faceConfiguration)
                    )
            } else {
                VStack(spacing: 16) {
                    Image(systemName: "person.crop.circle.fill.badge.plus")
                        .font(.system(size: 60))
                        .foregroundStyle(.cyan.opacity(0.5))
                    Text("Add a Photo")
                        .font(.title2)
                        .fontWeight(.semibold)
                        .foregroundStyle(.white)
                    Text("Upload a photo to create your 3D avatar")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
            }
        }
        .frame(height: 350)
        .padding(.horizontal, 20)
    }

    private var photoPickerSection: some View {
        PhotosPicker(selection: $selectedPhoto, matching: .images, photoLibrary: .shared()) {
            HStack {
                Image(systemName: "photo.on.rectangle.angled")
                Text(faceImage == nil ? "Choose Photo" : "Change Photo")
            }
            .font(.headline)
            .foregroundStyle(.cyan)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 16)
            .background(
                RoundedRectangle(cornerRadius: 14)
                    .fill(Color.cyan.opacity(0.15))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12)
                            .stroke(Color.cyan.opacity(0.3), lineWidth: 1)
                    )
            )
        }
        .onChange(of: selectedPhoto) { _, newItem in
            Task {
                if let data = try? await newItem?.loadTransferable(type: Data.self),
                   let image = UIImage(data: data) {
                    faceImage = image
                }
            }
        }
    }

    private var slidersSection: some View {
        VStack(spacing: 16) {
            Text("Face Configuration")
                .font(.headline)
                .foregroundStyle(.white)

            SliderRow(
                label: "Zoom",
                value: $settings.faceConfiguration.zoom,
                range: 1.0...3.0,
                format: "%.2f",
                icon: "magnifyingglass"
            )

            SliderRow(
                label: "Center X",
                value: $settings.faceConfiguration.centerX,
                range: 0.1...0.9,
                format: "%.2f",
                icon: "arrow.left.and.right"
            )

            SliderRow(
                label: "Center Y",
                value: $settings.faceConfiguration.centerY,
                range: 0.1...0.9,
                format: "%.2f",
                icon: "arrow.up.and.down"
            )

            Divider().background(Color.white.opacity(0.1))

            Text("Mouth")
                .font(.subheadline)
                .foregroundStyle(.secondary)

            SliderRow(
                label: "Mouth X",
                value: $settings.faceConfiguration.mouthX,
                range: 0.2...0.8,
                format: "%.3f",
                icon: "mouth"
            )

            SliderRow(
                label: "Mouth Y",
                value: $settings.faceConfiguration.mouthY,
                range: 0.1...0.7,
                format: "%.3f",
                icon: "arrow.up.and.down"
            )

            SliderRow(
                label: "Mouth Width",
                value: $settings.faceConfiguration.mouthWidth,
                range: 0.02...0.25,
                format: "%.3f",
                icon: "arrow.left.and.right"
            )

            SliderRow(
                label: "Mouth Height",
                value: $settings.faceConfiguration.mouthHeight,
                range: 0.02...0.25,
                format: "%.3f",
                icon: "arrow.up.and.down"
            )

            Divider().background(Color.white.opacity(0.1))

            SliderRow(
                label: "Eyes Y",
                value: $settings.faceConfiguration.eyesY,
                range: 0.3...0.9,
                format: "%.3f",
                icon: "eye"
            )
        }
        .padding(20)
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(Color.white.opacity(0.03))
                .overlay(
                    RoundedRectangle(cornerRadius: 16)
                        .stroke(Color.white.opacity(0.05), lineWidth: 1)
                )
        )
    }

    private var actionsSection: some View {
        VStack(spacing: 12) {
            Button(action: {
                showPreview = true
            }) {
                HStack {
                    Image(systemName: "eye.fill")
                    Text("Preview 3D Avatar")
                }
                .font(.headline)
                .foregroundStyle(.black)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 16)
                .background(
                    LinearGradient(
                        colors: [Color.cyan, Color.purple],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                )
                .clipShape(RoundedRectangle(cornerRadius: 14))
            }

            Button(action: {
                uploadFace()
            }) {
                HStack {
                    Image(systemName: "arrow.up.circle.fill")
                    Text("Upload to Server")
                }
                .font(.headline)
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 16)
                .background(
                    LinearGradient(
                        colors: [Color.purple, Color.blue],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                )
                .clipShape(RoundedRectangle(cornerRadius: 14))
            }
        }
        .padding(.horizontal, 20)
    }

    // MARK: - Actions

    private func uploadFace() {
        // Upload face to server
    }

    private func saveFace() {
        settings.faceConfiguration.updatedAt = Date()
        dismiss()
    }
}

// MARK: - Supporting Views

struct SliderRow: View {
    let label: String
    @Binding var value: CGFloat
    let range: ClosedRange<CGFloat>
    let format: String
    let icon: String

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Image(systemName: icon)
                    .foregroundStyle(.cyan)
                    .font(.subheadline)
                Text(label)
                    .font(.subheadline)
                    .foregroundStyle(.white)
                Spacer()
                Text(value, format: .number.precision(.fractionLength(3)))
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(.cyan)
            }

            Slider(value: value, in: range) {
                // Label
            } minimumValueLabel: {
                Text(range.lowerBound, format: .number.precision(.fractionLength(2)))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            } maximumValueLabel: {
                Text(range.upperBound, format: .number.precision(.fractionLength(2)))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            .tint(.cyan)
        }
        .padding(.vertical, 4)
    }
}

struct FaceOverlayView: View {
    let config: FaceConfiguration

    var body: some View {
        GeometryReader { geometry in
            let width = geometry.size.width
            let height = geometry.size.height

            // Mouth
            Ellipse()
                .fill(Color.red.opacity(0.3))
                .frame(
                    width: config.mouthWidth * width,
                    height: config.mouthHeight * height
                )
                .position(
                    x: config.mouthX * width,
                    y: (1 - config.mouthY) * height
                )

            // Eyes
            ForEach([config.eyesY, config.eyesY], id: \.self) { eyeY in
                Circle()
                    .fill(Color.black.opacity(0.8))
                    .frame(width: width * 0.08, height: height * 0.08)
                    .position(
                        x: width * (config.faceConfiguration.cx == 0.5 ? 0.5 : config.centerX),
                        y: (1 - config.eyesY) * height
                    )
            }
        }
    }
}