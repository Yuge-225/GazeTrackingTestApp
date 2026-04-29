import Foundation

struct PolynomialParams: Codable {
    let weightsX: [Float]   // [w0..w5] for screen_x
    let weightsY: [Float]   // [v0..v5] for screen_y
}
