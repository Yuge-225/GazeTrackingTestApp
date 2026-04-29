import AVFoundation
import Foundation

class VideoRecorder {

    private let url: URL
    private var writer: AVAssetWriter?
    private var videoInput: AVAssetWriterInput?
    private var isStarted = false
    private var isFinished = false
    private var sessionStarted = false   // guards against calling startSession twice

    init(url: URL) {
        self.url = url
    }

    func start() {
        try? FileManager.default.removeItem(at: url)

        guard let writer = try? AVAssetWriter(outputURL: url, fileType: .mp4) else { return }

        let settings: [String: Any] = [
            AVVideoCodecKey:  AVVideoCodecType.h264,
            AVVideoWidthKey:  1080,
            AVVideoHeightKey: 1920,
        ]
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: settings)
        input.expectsMediaDataInRealTime = true

        if writer.canAdd(input) { writer.add(input) }
        writer.startWriting()

        self.writer        = writer
        self.videoInput    = input
        self.isStarted     = true
        self.sessionStarted = false
    }

    func append(_ sampleBuffer: CMSampleBuffer) {
        guard isStarted, !isFinished,
              let writer, writer.status == .writing,
              let input = videoInput, input.isReadyForMoreMediaData
        else { return }

        // Start the AVAssetWriter session exactly once, anchored to the first frame's timestamp.
        if !sessionStarted {
            let ts = CMSampleBufferGetPresentationTimeStamp(sampleBuffer)
            writer.startSession(atSourceTime: ts)
            sessionStarted = true
        }

        input.append(sampleBuffer)
    }

    func stop(completion: @escaping (URL?) -> Void) {
        guard isStarted, !isFinished else { completion(nil); return }
        isFinished = true
        videoInput?.markAsFinished()
        writer?.finishWriting { [weak self] in
            guard let self else { return }
            completion(self.writer?.status == .completed ? self.url : nil)
        }
    }
}
