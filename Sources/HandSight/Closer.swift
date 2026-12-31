import AirPointerCore
import CoreML
import CoreVideo

/// Google's hand model (MediaPipe, Apache 2.0), which looks at one upright square cut out
/// around the hand. It makes other mistakes than Apple's, which is what makes it useful.
final class Closer {
    private static let side = 256
    private let model: MLModel
    private let input: MLMultiArray

    init?(model url: URL) {
        let config = MLModelConfiguration()
        config.computeUnits = .cpuAndNeuralEngine
        guard let model = try? MLModel(contentsOf: url, configuration: config),
              let input = try? MLMultiArray(shape: [1, 3, 256, 256], dataType: .float32) else { return nil }
        (self.model, self.input) = (model, input)
    }

    /// The joints as seen from closer up, and how sure it is that this is a hand.
    /// points: where the hand is or was just now, mirrored like every hand here.
    func look(at image: CVPixelBuffer, near points: [Point]) -> (points: [Point], sure: Double)? {
        let p = points.map { Point(1 - $0.x, $0.y) }
        // From the wrist to the fingers, which is up in the square.
        let reach = (p[5] + p[9] * 2 + p[13]) / 4 - p[0]
        let length = apart(reach, .zero)
        guard length > 0.005 else { return nil }
        let up = reach / length, right = Point(-up.y, up.x)
        // The fingertips move too much to say where the hand is.
        let palm = [0, 1, 2, 3, 5, 6, 9, 10, 13, 14, 17, 18].map { Point((p[$0] * right).sum(), (p[$0] * up).sum()) }
        let low = palm.reduce(palm[0]) { pointwiseMin($0, $1) }, high = palm.reduce(palm[0]) { pointwiseMax($0, $1) }
        let size = 2 * max(high.x - low.x, high.y - low.y)
        let middle = (low + high) / 2 + Point(0, 0.1 * (high.y - low.y))
        let corner = right * (middle.x - size / 2) + up * (middle.y + size / 2)
        guard cut(image, from: corner, right: right * size, down: -up * size),
              let out = try? model.prediction(from: MLDictionaryFeatureProvider(dictionary: ["image": input])),
              let found = out.featureValue(for: "landmarks")?.multiArrayValue,
              let sure = out.featureValue(for: "scores")?.multiArrayValue?[0].doubleValue else { return nil }
        return ((0..<21).map { i in
            let x = found[[0, NSNumber(value: i), 0]].doubleValue, y = found[[0, NSNumber(value: i), 1]].doubleValue
            let q = corner + right * (x * size) - up * (y * size)
            return Point(1 - q.x, q.y)
        }, sure)
    }

    /// Copies a turned square of the camera's picture into the model's input, as red, green and blue.
    private func cut(_ image: CVPixelBuffer, from corner: Point, right: Point, down: Point) -> Bool {
        guard CVPixelBufferGetPixelFormatType(image) == kCVPixelFormatType_420YpCbCr8BiPlanarFullRange,
              CVPixelBufferLockBaseAddress(image, .readOnly) == kCVReturnSuccess else { return false }
        defer { CVPixelBufferUnlockBaseAddress(image, .readOnly) }
        guard let light = CVPixelBufferGetBaseAddressOfPlane(image, 0)?.assumingMemoryBound(to: UInt8.self),
              let colour = CVPixelBufferGetBaseAddressOfPlane(image, 1)?.assumingMemoryBound(to: UInt8.self) else { return false }
        let w = CVPixelBufferGetWidth(image), h = CVPixelBufferGetHeight(image)
        let row = CVPixelBufferGetBytesPerRowOfPlane(image, 0), colourRow = CVPixelBufferGetBytesPerRowOfPlane(image, 1)
        let n = Self.side, all = n * n
        let out = input.dataPointer.assumingMemoryBound(to: Float.self)
        let across = SIMD2<Float>(right * Double(w) / Double(n)), along = SIMD2<Float>(down * Double(w) / Double(n))
        let start = SIMD2<Float>(corner * Double(w))
        for j in 0..<n {
            var at = start + along * (Float(j) + 0.5) + across * 0.5 - 0.5
            for i in j * n..<(j + 1) * n {
                defer { at += across }
                let x = Int(at.x.rounded(.down)), y = Int(at.y.rounded(.down))
                guard x >= 0, y >= 0, x < w - 1, y < h - 1 else {
                    (out[i], out[all + i], out[2 * all + i]) = (0, 0, 0)
                    continue
                }
                let fx = at.x - Float(x), fy = at.y - Float(y), p = light + y * row + x
                let top = Float(p[0]) + (Float(p[1]) - Float(p[0])) * fx
                let bottom = Float(p[row]) + (Float(p[row + 1]) - Float(p[row])) * fx
                let c = colour + (y / 2) * colourRow + (x / 2) * 2
                let l = top + (bottom - top) * fy, b = Float(c[0]) - 128, r = Float(c[1]) - 128
                out[i] = max(0, min(1, (l + 1.402 * r) / 255))
                out[all + i] = max(0, min(1, (l - 0.344 * b - 0.714 * r) / 255))
                out[2 * all + i] = max(0, min(1, (l + 1.772 * b) / 255))
            }
        }
        return true
    }
}
