import CoreML
import CoreGraphics
import Accelerate
import Foundation

class GazeEstimator {

    private let model: MobileGaze

    // Gaze360 / L2CS-Net config — same for both MobileNetV2 and ResNet34
    private let bins      = GazeConfig.bins
    private let binWidth  = GazeConfig.binWidth
    private let angle     = GazeConfig.angle
    private let inputSize = GazeConfig.inputSize
    private let mean      = GazeConfig.imageMean
    private let std       = GazeConfig.imageStd

    init() throws {
        let config = MLModelConfiguration()
        config.computeUnits = .all
        self.model = try MobileGaze(configuration: config)
    }

    // Returns (pitch°, yaw°) for the given face crop.
    func predict(faceImage: CGImage) -> (pitch: Float, yaw: Float)? {
        guard let input = preprocessImage(faceImage) else { return nil }
        guard let output = try? model.prediction(input: MobileGazeInput(input: input)) else { return nil }

        // var_822 = yaw (fc_yaw / linear_0), var_825 = pitch (fc_pitch / linear_1)
        let yaw   = expectedAngle(logits: toFloats(output.var_822))
        let pitch = expectedAngle(logits: toFloats(output.var_825))
        return (pitch: pitch, yaw: yaw)
    }

    // MARK: - Private

    private func expectedAngle(logits: [Float]) -> Float {
        let probs = softmax(logits)
        var idx: Float = 0
        for (i, p) in probs.enumerated() { idx += Float(i) * p }
        return idx * binWidth - angle
    }

    private func softmax(_ x: [Float]) -> [Float] {
        let maxVal = x.max() ?? 0
        var shifted = x.map { $0 - maxVal }
        var result  = [Float](repeating: 0, count: x.count)
        vvexpf(&result, &shifted, [Int32(x.count)])
        let sum = result.reduce(0, +)
        return result.map { $0 / sum }
    }

    private func toFloats(_ array: MLMultiArray) -> [Float] {
        let count = array.count
        return array.withUnsafeBytes { ptr in
            Array(ptr.bindMemory(to: Float.self).prefix(count))
        }
    }

    // Resize cgImage to 448×448 and build a (1,3,448,448) ImageNet-normalised MLMultiArray.
    private func preprocessImage(_ cgImage: CGImage) -> MLMultiArray? {
        let size = inputSize
        let colorSpace = CGColorSpaceCreateDeviceRGB()

        var pixels = [UInt8](repeating: 0, count: size * size * 4)
        guard let ctx = CGContext(
            data: &pixels,
            width: size, height: size,
            bitsPerComponent: 8, bytesPerRow: size * 4,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        ) else { return nil }
        ctx.draw(cgImage, in: CGRect(x: 0, y: 0, width: size, height: size))

        guard let array = try? MLMultiArray(
            shape: [1, 3, NSNumber(value: size), NSNumber(value: size)],
            dataType: .float32
        ) else { return nil }

        let ptr = UnsafeMutablePointer<Float32>(OpaquePointer(array.dataPointer))
        let hw  = size * size

        for i in 0..<hw {
            let base = i * 4
            ptr[0 * hw + i] = (Float(pixels[base])     / 255.0 - mean[0]) / std[0]
            ptr[1 * hw + i] = (Float(pixels[base + 1]) / 255.0 - mean[1]) / std[1]
            ptr[2 * hw + i] = (Float(pixels[base + 2]) / 255.0 - mean[2]) / std[2]
        }
        return array
    }
}
