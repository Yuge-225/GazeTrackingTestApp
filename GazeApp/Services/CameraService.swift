import AVFoundation
import CoreGraphics
import UIKit
import Combine

class CameraService: NSObject, ObservableObject {

    let session = AVCaptureSession()
    private let videoOutput  = AVCaptureVideoDataOutput()
    private let sessionQueue = DispatchQueue(label: "camera.session", qos: .userInitiated)
    private let outputQueue  = DispatchQueue(label: "camera.output",  qos: .userInitiated)

    // Called on outputQueue for every captured frame
    var onFrame: ((CVPixelBuffer, CMTime) -> Void)?

    private var recorder: VideoRecorder?

    @Published var isRunning = false

    func start() {
        sessionQueue.async { [weak self] in
            self?.configure()
            self?.session.startRunning()
            DispatchQueue.main.async { self?.isRunning = true }
        }
    }

    func stop() {
        sessionQueue.async { [weak self] in
            self?.session.stopRunning()
            DispatchQueue.main.async { self?.isRunning = false }
        }
    }

    /// Locks exposure, focus, and white balance at their current values.
    /// Call after the camera has had ~1 second to auto-adjust.
    func lockSettings() {
        sessionQueue.async { [weak self] in
            guard let self,
                  let device = (self.session.inputs.first as? AVCaptureDeviceInput)?.device
            else { return }
            try? device.lockForConfiguration()
            if device.isExposureModeSupported(.locked)      { device.exposureMode      = .locked }
            if device.isFocusModeSupported(.locked)         { device.focusMode         = .locked }
            if device.isWhiteBalanceModeSupported(.locked)  { device.whiteBalanceMode  = .locked }
            device.unlockForConfiguration()
        }
    }

    func startRecording(to url: URL) {
        recorder = VideoRecorder(url: url)
        recorder?.start()
    }

    func stopRecording(completion: @escaping (URL?) -> Void) {
        recorder?.stop { [weak self] url in
            self?.recorder = nil
            completion(url)
        }
    }

    // MARK: - Private

    private func configure() {
        session.beginConfiguration()
        session.sessionPreset = .hd1920x1080

        guard let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .front),
              let input  = try? AVCaptureDeviceInput(device: device),
              session.canAddInput(input)
        else { session.commitConfiguration(); return }

        session.addInput(input)

        try? device.lockForConfiguration()
        device.activeVideoMinFrameDuration = CMTime(value: 1, timescale: CameraConfig.frameRate)
        device.activeVideoMaxFrameDuration = CMTime(value: 1, timescale: CameraConfig.frameRate)
        device.unlockForConfiguration()

        videoOutput.videoSettings = [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA
        ]
        videoOutput.alwaysDiscardsLateVideoFrames = true
        videoOutput.setSampleBufferDelegate(self, queue: outputQueue)

        if session.canAddOutput(videoOutput) { session.addOutput(videoOutput) }
        videoOutput.connection(with: .video)?.videoOrientation = .portrait

        session.commitConfiguration()
    }
}

extension CameraService: AVCaptureVideoDataOutputSampleBufferDelegate {
    func captureOutput(_ output: AVCaptureOutput,
                       didOutput sampleBuffer: CMSampleBuffer,
                       from connection: AVCaptureConnection) {
        recorder?.append(sampleBuffer)

        guard let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        let timestamp = CMSampleBufferGetPresentationTimeStamp(sampleBuffer)
        onFrame?(pixelBuffer, timestamp)
    }
}
