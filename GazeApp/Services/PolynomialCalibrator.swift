import Accelerate
import Foundation

// Fits a degree-2 polynomial (pitch,yaw) → (screen_x, screen_y) via ridge regression.
class PolynomialCalibrator {

    private let nFeatures = 6  // [1, p, y, p², p·y, y²]

    func fit(points: [CalibrationPoint]) -> PolynomialParams? {
        guard points.count >= nFeatures else { return nil }

        let n = points.count
        var X  = [Float]()
        var tX = [Float]()
        var tY = [Float]()

        for pt in points {
            guard let p = pt.filteredAveragePitch, let y = pt.filteredAverageYaw else { return nil }
            X.append(contentsOf: features(pitch: p, yaw: y))
            tX.append(pt.targetX)
            tY.append(pt.targetY)
        }

        guard let wX = ridgeSolve(X: X, y: tX, n: n),
              let wY = ridgeSolve(X: X, y: tY, n: n) else { return nil }

        return PolynomialParams(weightsX: wX, weightsY: wY)
    }

    func predict(pitch: Float, yaw: Float, params: PolynomialParams) -> (x: Float, y: Float) {
        let f = features(pitch: pitch, yaw: yaw)
        let x = zip(f, params.weightsX).map(*).reduce(0, +)
        let y = zip(f, params.weightsY).map(*).reduce(0, +)
        return (x: max(0, min(1, x)), y: max(0, min(1, y)))
    }

    // MARK: - Private

    private func features(pitch: Float, yaw: Float) -> [Float] {
        [1.0, pitch, yaw, pitch * pitch, pitch * yaw, yaw * yaw]
    }

    // Solves (X^T X + α·I) w = X^T y  where X is n×p row-major.
    private func ridgeSolve(X: [Float], y: [Float], n: Int, alpha: Float = 1.0) -> [Float]? {
        let p = nFeatures

        // A = X^T X  (p×p, row-major)
        var A = [Float](repeating: 0, count: p * p)
        cblas_sgemm(CblasRowMajor, CblasTrans, CblasNoTrans,
                    Int32(p), Int32(p), Int32(n),
                    1.0, X, Int32(p), X, Int32(p),
                    0.0, &A, Int32(p))

        for i in 0..<p { A[i * p + i] += alpha }

        // b = X^T y  (p×1)
        var b = [Float](repeating: 0, count: p)
        cblas_sgemv(CblasRowMajor, CblasTrans,
                    Int32(n), Int32(p),
                    1.0, X, Int32(p), y, 1,
                    0.0, &b, 1)

        // Solve A w = b via LAPACK sgesv (column-major)
        var Acm  = toColMajor(A, rows: p, cols: p)
        var nEq  = Int32(p)
        var nRhs = Int32(1)
        var ipiv = [Int32](repeating: 0, count: p)
        var info = Int32(0)

        var lda = Int32(p)
        var ldb = Int32(p)
        sgesv_(&nEq, &nRhs, &Acm, &lda, &ipiv, &b, &ldb, &info)

        return info == 0 ? b : nil
    }

    private func toColMajor(_ m: [Float], rows: Int, cols: Int) -> [Float] {
        var result = [Float](repeating: 0, count: rows * cols)
        for r in 0..<rows { for c in 0..<cols { result[c * rows + r] = m[r * cols + c] } }
        return result
    }
}
