import AirPointerCore
import CoreVideo
import Vision

/// Finds one hand in the camera's picture with two models. Nothing is stored or sent.
public final class HandFinder {
    private let request: VNDetectHumanHandPoseRequest = {
        let r = VNDetectHumanHandPoseRequest()
        r.maximumHandCount = 2
        return r
    }()
    private static let joints: [VNHumanHandPoseObservation.JointName] = [
        .wrist, .thumbCMC, .thumbMP, .thumbIP, .thumbTip,
        .indexMCP, .indexPIP, .indexDIP, .indexTip,
        .middleMCP, .middlePIP, .middleDIP, .middleTip,
        .ringMCP, .ringPIP, .ringDIP, .ringTip,
        .littleMCP, .littlePIP, .littleDIP, .littleTip,
    ]
    private let closer: Closer?
    private var last: Hand?
    private var lastCloser: [Point] = []

    /// Where the app keeps the second model, or the tools when run from the project's folder.
    public static var model: URL? {
        Bundle.main.url(forResource: "HandLandmarks", withExtension: "mlmodelc")
            ?? ["Models/HandLandmarks.mlmodelc"].map { URL(fileURLWithPath: $0) }.first { FileManager.default.fileExists(atPath: $0.path) }
    }

    /// model: the second model, compiled. Without it, Apple's works alone.
    public init(model: URL? = HandFinder.model) { closer = model.flatMap(Closer.init) }
    public var hasBoth: Bool { closer != nil }

    /// Joints are mirrored.
    public func find(in image: CVPixelBuffer) -> Sighting {
        let ratio = Double(CVPixelBufferGetHeight(image)) / Double(CVPixelBufferGetWidth(image))
        try? VNImageRequestHandler(cvPixelBuffer: image).perform([request])
        let hands = (request.results ?? []).filter { $0.confidence > 0.3 }.compactMap { seen -> (hand: Hand, sure: [Double])? in
            let all = (try? seen.recognizedPoints(.all)) ?? [:]
            let found = Self.joints.map { all[$0] }
            return Hand(points: found.map { $0.map { Point(1 - $0.location.x, (1 - $0.location.y) * ratio) } ?? .zero })
                .map { ($0, found.map { Double($0?.confidence ?? 0) }) }
        }
        // Stay with the same hand. Otherwise take the nearest one.
        let best = if let last {
            hands.min { a, b in apart(a.hand.anchor, last.anchor) < apart(b.hand.anchor, last.anchor) }
        } else {
            hands.max { a, b in a.hand.size < b.hand.size }
        }
        // The second model starts from where it saw the hand itself, unless Apple's has it elsewhere.
        var near = lastCloser
        if let best, near.isEmpty || Hand(points: near).map({ apart($0.anchor, best.hand.anchor) > 0.5 * best.hand.size }) ?? true {
            near = best.hand.points
        }
        if !near.isEmpty, let seen = closer?.look(at: image, near: near), seen.sure > 0.5 { lastCloser = seen.points } else { lastCloser = [] }
        last = best?.hand ?? Hand(points: lastCloser)
        return Sighting(points: best?.hand.points ?? [], sure: best?.sure ?? [], closer: lastCloser)
    }
}
