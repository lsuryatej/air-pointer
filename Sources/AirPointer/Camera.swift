import AirPointerCore
import AVFoundation
import Vision

/// Finds one hand in a picture with Apple's own model. Nothing is stored or sent.
final class HandFinder {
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
    private var last: Point?

    /// Where the joints are, mirrored, and how many of them were really seen.
    static func points(of seen: VNHumanHandPoseObservation, ratio: Double) -> ([Point], sure: Int) {
        let all = (try? seen.recognizedPoints(.all)) ?? [:]
        let found = joints.map { all[$0] }
        return (found.map { $0.map { Point(1 - $0.location.x, (1 - $0.location.y) * ratio) } ?? .zero }, found.count { ($0?.confidence ?? 0) > 0.3 })
    }

    func find(_ handler: VNImageRequestHandler, ratio: Double) -> Hand? {
        try? handler.perform([request])
        let hands = (request.results ?? []).compactMap { seen -> Hand? in
            guard seen.confidence > 0.5 else { return nil }
            let (points, sure) = Self.points(of: seen, ratio: ratio)
            // Guessed joints make a hand jump about, so a mostly hidden hand is no hand.
            return sure >= 17 ? Hand(points: points) : nil
        }
        // Stay with the same hand. Otherwise take the nearest one.
        let hand: Hand? = if let last {
            hands.min { (a: Hand, b: Hand) -> Bool in apart(a.anchor, last) < apart(b.anchor, last) }
        } else {
            hands.max { (a: Hand, b: Hand) -> Bool in a.size < b.size }
        }
        last = hand?.anchor
        return hand
    }
}

final class Camera: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate {
    enum Problem: Error { case missing, blocked }

    /// Called on the main thread for every frame looked at.
    var onHand: ((Hand?, Double) -> Void)?
    private let session = AVCaptureSession()
    private let queue = DispatchQueue(label: "air-pointer.camera", qos: .userInteractive)
    // Starting and stopping wait for the camera, so they never share a queue with its pictures.
    private let power = DispatchQueue(label: "air-pointer.power", qos: .userInitiated)
    private let finder = HandFinder()
    private var isReady = false
    private var lastSeen = 0.0
    private var count = 0

    static var isAllowed: Bool { AVCaptureDevice.authorizationStatus(for: .video) == .authorized }

    func start() throws {
        guard Self.isAllowed else { throw Problem.blocked }
        if !isReady { try prepare() }
        queue.async { self.lastSeen = CACurrentMediaTime() }
        power.async { self.session.startRunning() }
    }

    func stop() { power.async { self.session.stopRunning() } }

    private func prepare() throws {
        guard let device = AVCaptureDevice.default(for: .video) else { throw Problem.missing }
        session.beginConfiguration()
        defer { session.commitConfiguration() }
        // A small picture is enough to find a hand, and costs far less to look at.
        session.sessionPreset = .vga640x480
        let input = try AVCaptureDeviceInput(device: device)
        guard session.canAddInput(input) else { throw Problem.missing }
        session.addInput(input)
        let output = AVCaptureVideoDataOutput()
        output.alwaysDiscardsLateVideoFrames = true
        output.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr8BiPlanarFullRange]
        output.setSampleBufferDelegate(self, queue: queue)
        guard session.canAddOutput(output) else { throw Problem.missing }
        session.addOutput(output)
        let thirty = CMTime(value: 1, timescale: 30)
        if device.activeFormat.videoSupportedFrameRateRanges.contains(where: { $0.minFrameRate <= 30 && $0.maxFrameRate >= 30 }),
           (try? device.lockForConfiguration()) != nil {
            device.activeVideoMinFrameDuration = thirty
            device.activeVideoMaxFrameDuration = thirty
            device.unlockForConfiguration()
        }
        isReady = true
    }

    func captureOutput(_: AVCaptureOutput, didOutput buffer: CMSampleBuffer, from _: AVCaptureConnection) {
        let t = CACurrentMediaTime()
        count += 1
        // With no hand about, five looks a second are plenty.
        if t - lastSeen > 3, count % 6 != 0 { return }
        guard let image = CMSampleBufferGetImageBuffer(buffer) else { return }
        let ratio = Double(CVPixelBufferGetHeight(image)) / Double(CVPixelBufferGetWidth(image))
        let hand = finder.find(VNImageRequestHandler(cvPixelBuffer: image), ratio: ratio)
        if hand != nil { lastSeen = t }
        DispatchQueue.main.async { self.onHand?(hand, t) }
    }
}
