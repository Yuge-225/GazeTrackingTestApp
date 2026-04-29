import Foundation
import Combine
import AVFoundation
import UIKit

enum ExperimentPhase {
    case setup                    // waiting for video selection
    case ready(URL, String)       // video selected — (fileURL, displayName)
    case recording                // stimulus playing, camera recording
    case done                     // video ended, files saved
}

class ExperimentViewModel: ObservableObject {
    @Published var phase: ExperimentPhase = .setup
    @Published var showPicker = false

    let session: CalibrationSession
    private(set) var player: AVPlayer?

    private let camera = CameraService()
    private var logger: EventLogger?
    private var videoFilename: String = ""

    init(session: CalibrationSession) {
        self.session = session
    }

    // MARK: - User actions

    func selectVideo() {
        showPicker = true
    }

    func videoPicked(url: URL, filename: String) {
        videoFilename = filename
        player = AVPlayer(url: url)
        phase  = .ready(url, filename)
    }

    func startExperiment() {
        camera.start()

        // Give camera 0.5 s to initialise, then lock + record
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
            guard let self else { return }
            self.camera.lockSettings()
            self.camera.startRecording(to: self.session.experimentVideoURL)

            let header = "elapsed_ms,event_type,stimulus_filename,stimulus_time_ms,stimulus_duration_ms"
            self.logger = EventLogger(url: self.session.experimentEventsURL, header: header)
            self.logger?.markStart()
            self.logger?.log("0,session_start,\(self.videoFilename),-,-")

            // Start playback
            self.player?.play()
            let elapsed      = self.logger?.elapsedMs() ?? 0
            let durationMs   = self.durationMs()
            self.logger?.log("\(elapsed),stimulus_start,\(self.videoFilename),0,\(durationMs)")

            // Observe playback end
            NotificationCenter.default.addObserver(
                self,
                selector: #selector(self.videoDidEnd),
                name: .AVPlayerItemDidPlayToEndTime,
                object: self.player?.currentItem
            )

            self.phase = .recording
        }
    }

    func stop() {
        player?.pause()
        NotificationCenter.default.removeObserver(self)
        camera.stopRecording { _ in }
        camera.stop()
        logger?.save()
    }

    // MARK: - Private

    @objc private func videoDidEnd() {
        let elapsed    = logger?.elapsedMs() ?? 0
        let durationMs = durationMs()
        logger?.log("\(elapsed),stimulus_end,\(videoFilename),\(durationMs),\(durationMs)")
        logger?.log("\(elapsed),session_end,\(videoFilename),-,-")

        camera.stopRecording { [weak self] _ in
            self?.camera.stop()
        }
        logger?.save()

        DispatchQueue.main.async { [weak self] in
            self?.phase = .done
        }
    }

    private func durationMs() -> Int {
        guard let item = player?.currentItem else { return 0 }
        let secs = CMTimeGetSeconds(item.duration)
        return secs.isFinite ? Int(secs * 1000) : 0
    }
}
