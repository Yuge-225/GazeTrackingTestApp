import SwiftUI
import AVKit
import PhotosUI
import UniformTypeIdentifiers

// MARK: - Top-level view

struct ExperimentView: View {
    let session: CalibrationSession
    let onComplete: () -> Void

    @StateObject private var viewModel: ExperimentViewModel

    init(session: CalibrationSession, onComplete: @escaping () -> Void) {
        self.session    = session
        self.onComplete = onComplete
        _viewModel = StateObject(wrappedValue: ExperimentViewModel(session: session))
    }

    var body: some View {
        Group {
            switch viewModel.phase {
            case .setup:
                SetupView(viewModel: viewModel)

            case .ready(_, let filename):
                ReadyView(viewModel: viewModel, filename: filename)

            case .recording:
                if let player = viewModel.player {
                    RecordingView(player: player)
                }

            case .done:
                Color.black
                    .ignoresSafeArea()
                    .onAppear { onComplete() }
            }
        }
        .sheet(isPresented: $viewModel.showPicker) {
            VideoPicker { url, filename in
                viewModel.videoPicked(url: url, filename: filename)
            }
        }
        .onDisappear { viewModel.stop() }
    }
}

// MARK: - Setup screen

private struct SetupView: View {
    @ObservedObject var viewModel: ExperimentViewModel

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            VStack(spacing: 32) {
                Spacer()
                Image(systemName: "play.rectangle.fill")
                    .font(.system(size: 64))
                    .foregroundColor(.white.opacity(0.3))

                VStack(spacing: 8) {
                    Text("Experiment")
                        .font(.title2.bold())
                        .foregroundColor(.white)
                    Text("Select the stimulus video\nthe participant will watch.")
                        .font(.subheadline)
                        .foregroundColor(.white.opacity(0.5))
                        .multilineTextAlignment(.center)
                }

                Button("Select Video from Library") {
                    viewModel.selectVideo()
                }
                .font(.headline)
                .padding(.horizontal, 32)
                .padding(.vertical, 14)
                .background(Color.blue)
                .foregroundColor(.white)
                .clipShape(RoundedRectangle(cornerRadius: 14))

                Spacer()
            }
        }
    }
}

// MARK: - Ready screen

private struct ReadyView: View {
    @ObservedObject var viewModel: ExperimentViewModel
    let filename: String

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            VStack(spacing: 24) {
                Spacer()

                Image(systemName: "film.fill")
                    .font(.system(size: 56))
                    .foregroundColor(.white.opacity(0.4))

                Text(filename)
                    .font(.headline)
                    .foregroundColor(.white)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 32)

                Text("The stimulus video will play fullscreen.\nThe front camera will record throughout.")
                    .font(.caption)
                    .foregroundColor(.white.opacity(0.45))
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 32)

                Spacer()

                VStack(spacing: 14) {
                    Button("Start Recording") {
                        viewModel.startExperiment()
                    }
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding()
                    .background(Color.green)
                    .foregroundColor(.white)
                    .clipShape(RoundedRectangle(cornerRadius: 14))

                    Button("Change Video") {
                        viewModel.selectVideo()
                    }
                    .font(.subheadline)
                    .foregroundColor(.white.opacity(0.5))
                }
                .padding(.horizontal, 32)
                .padding(.bottom, 48)
            }
        }
    }
}

// MARK: - Recording screen

private struct RecordingView: View {
    let player: AVPlayer

    var body: some View {
        ZStack {
            FullScreenVideoPlayer(player: player)
                .ignoresSafeArea()

            // Minimal REC indicator in corner
            VStack {
                HStack {
                    Spacer()
                    HStack(spacing: 6) {
                        Circle()
                            .fill(Color.red)
                            .frame(width: 8, height: 8)
                        Text("REC")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(.white)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Color.black.opacity(0.45))
                    .clipShape(Capsule())
                    .padding(.top, 56)
                    .padding(.trailing, 16)
                }
                Spacer()
            }
        }
    }
}

// MARK: - AVPlayerViewController wrapper (no playback controls)

private struct FullScreenVideoPlayer: UIViewControllerRepresentable {
    let player: AVPlayer

    func makeUIViewController(context: Context) -> AVPlayerViewController {
        let vc = AVPlayerViewController()
        vc.player = player
        vc.showsPlaybackControls = false
        vc.videoGravity = .resizeAspect
        return vc
    }

    func updateUIViewController(_ uiViewController: AVPlayerViewController, context: Context) {
        uiViewController.player = player
    }
}

// MARK: - PHPicker wrapper

private struct VideoPicker: UIViewControllerRepresentable {
    let onPicked: (URL, String) -> Void

    func makeUIViewController(context: Context) -> PHPickerViewController {
        var config = PHPickerConfiguration(photoLibrary: .shared())
        config.filter = .videos
        config.selectionLimit = 1
        let picker = PHPickerViewController(configuration: config)
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: PHPickerViewController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(onPicked: onPicked) }

    class Coordinator: NSObject, PHPickerViewControllerDelegate {
        let onPicked: (URL, String) -> Void
        init(onPicked: @escaping (URL, String) -> Void) { self.onPicked = onPicked }

        func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
            picker.dismiss(animated: true)
            guard let result = results.first else { return }
            result.itemProvider.loadFileRepresentation(forTypeIdentifier: UTType.movie.identifier) { url, _ in
                guard let url else { return }
                // The provided URL is temporary — copy before returning
                let filename = url.lastPathComponent
                let dest = FileManager.default.temporaryDirectory.appendingPathComponent(filename)
                try? FileManager.default.removeItem(at: dest)
                try? FileManager.default.copyItem(at: url, to: dest)
                DispatchQueue.main.async { self.onPicked(dest, filename) }
            }
        }
    }
}
