import Foundation

struct CalibrationPoint {
    let pointIndex: Int
    let targetX: Float
    let targetY: Float
    var pitchSamples: [Float] = []
    var yawSamples:   [Float] = []
    var timestamp: Date = Date()

    var frameCount: Int { pitchSamples.count }

    /// Raw means (used for debugging)
    var averagePitch: Float? { mean(pitchSamples) }
    var averageYaw:   Float? { mean(yawSamples) }

    /// Quality-filtered means used for polynomial fitting:
    /// 1) discard first 25% of samples (eye still moving to target)
    /// 2) remove outliers beyond 1.5σ (blinks, head micro-movements)
    var filteredAveragePitch: Float? { filteredMean(pitchSamples) }
    var filteredAverageYaw:   Float? { filteredMean(yawSamples) }

    // MARK: - Helpers

    private func mean(_ samples: [Float]) -> Float? {
        guard !samples.isEmpty else { return nil }
        return samples.reduce(0, +) / Float(samples.count)
    }

    private func filteredMean(_ samples: [Float]) -> Float? {
        guard !samples.isEmpty else { return nil }
        // Drop the first 25% — eye saccade / stabilization period
        let stable = Array(samples.dropFirst(max(1, samples.count / 4)))
        guard let m = mean(stable) else { return nil }
        guard stable.count >= 4 else { return m }
        // 1.5σ outlier rejection
        let variance = stable.map { ($0 - m) * ($0 - m) }.reduce(0, +) / Float(stable.count)
        let threshold = 1.5 * sqrt(variance)
        let clean = stable.filter { abs($0 - m) <= threshold }
        return mean(clean.isEmpty ? stable : clean)
    }
}
