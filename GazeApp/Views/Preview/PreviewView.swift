import SwiftUI
import AVFoundation

// MARK: - Camera Preview Layer

private struct CameraPreviewLayer: UIViewRepresentable {
    let session: AVCaptureSession

    func makeUIView(context: Context) -> PreviewLayerView {
        let view = PreviewLayerView()
        view.previewLayer.session = session
        view.previewLayer.videoGravity = .resizeAspectFill
        return view
    }

    func updateUIView(_ uiView: PreviewLayerView, context: Context) {}

    // UIView subclass whose backing layer IS the AVCaptureVideoPreviewLayer.
    class PreviewLayerView: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
        var previewLayer: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }
    }
}

// MARK: - Face Bounding Box Overlay

private struct FaceBoxOverlay: View {
    let box: CGRect   // normalized [0,1], top-left origin from Vision
    let color: Color

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            // Front camera preview is mirrored — flip x
            let screenX = (1.0 - box.maxX) * w
            let screenY = box.minY * h
            let screenW = box.width  * w
            let screenH = box.height * h

            Rectangle()
                .stroke(color, lineWidth: 2)
                .frame(width: screenW, height: screenH)
                .position(x: screenX + screenW / 2,
                          y: screenY + screenH / 2)
        }
        .ignoresSafeArea()
    }
}

// MARK: - Preview View

struct PreviewView: View {
    let onStart: () -> Void

    @StateObject private var viewModel = PreviewViewModel()

    private var boxColor: Color {
        if !viewModel.faceDetected { return .clear }
        return viewModel.distanceOk ? .green : .yellow
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            // Live camera feed
            CameraPreviewLayer(session: viewModel.camera.session)
                .ignoresSafeArea()

            // Face bounding box
            if let box = viewModel.faceBox {
                FaceBoxOverlay(box: box, color: boxColor)
            }

            // Bottom overlay
            VStack {
                Spacer()

                VStack(spacing: 12) {
                    statusRow(
                        passed: viewModel.faceDetected,
                        passText: "Face detected",
                        failText: "No face detected — look at the camera"
                    )
                    if viewModel.faceDetected {
                        statusRow(
                            passed: viewModel.distanceOk,
                            passText: "Distance OK",
                            failText: "Adjust distance (30–60 cm from screen)"
                        )
                    }
                }
                .padding()
                .background(.ultraThinMaterial)
                .cornerRadius(12)
                .padding(.horizontal)

                Button(action: onStart) {
                    Text("Start Calibration")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding()
                        .background(viewModel.canStart ? Color.green : Color.gray)
                        .foregroundColor(.white)
                        .cornerRadius(12)
                }
                .disabled(!viewModel.canStart)
                .padding(.horizontal)
                .padding(.bottom, 32)
            }

            // Title + camera info
            VStack {
                Text("Gaze Tracking Study")
                    .font(.title2.bold())
                    .foregroundColor(.white)
                    .padding(.top, 60)
                Text("1920×1080 · \(CameraConfig.frameRate) fps")
                    .font(.caption)
                    .foregroundColor(.white.opacity(0.45))
                Spacer()
            }
        }
        .onAppear  { viewModel.start() }
        .onDisappear { viewModel.stop() }
    }

    private func statusRow(passed: Bool, passText: String, failText: String) -> some View {
        HStack {
            Image(systemName: passed ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                .foregroundColor(passed ? .green : .yellow)
            Text(passed ? passText : failText)
                .font(.subheadline)
                .foregroundColor(.primary)
            Spacer()
        }
    }
}
