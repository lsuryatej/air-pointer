import AirPointerCore
import AVFoundation
import HandSight

final class Camera: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate {
    enum Problem: Error { case missing, blocked }

    /// Called on the main thread for every frame looked at: the hand, what each model saw, and when.
    var onHand: ((Hand?, Sighting, Double) -> Void)?
    let session = AVCaptureSession()
    private let queue = DispatchQueue(label: "air-pointer.camera", qos: .userInteractive)
    // Starting and stopping wait for the camera, so they never share a queue with its pictures.
    private let power = DispatchQueue(label: "air-pointer.power", qos: .userInitiated)
    private let finder = HandFinder()
    private var follower = Follower()
    private var isReady = false
    private var lastSeen = 0.0
    private var count = 0
    private var isPatient = true
    private var film: Film?

    static var isAllowed: Bool { AVCaptureDevice.authorizationStatus(for: .video) == .authorized }

    /// everyFrame: also while no hand is in view.
    func start(everyFrame: Bool = false) throws {
        guard Self.isAllowed else { throw Problem.blocked }
        if !isReady { try prepare() }
        queue.async {
            self.lastSeen = CACurrentMediaTime()
            self.isPatient = !everyFrame
        }
        power.async { self.session.startRunning() }
    }

    /// Saves what the camera sees from now on, or stops doing so. Only the hand test does this,
    /// and only for people who chose it.
    func record(to film: Film?) {
        queue.async {
            self.film?.finish()
            self.film = film
        }
    }

    func stop() { power.async { self.session.stopRunning() } }

    private func prepare() throws {
        guard let device = AVCaptureDevice.default(for: .video) else { throw Problem.missing }
        session.beginConfiguration()
        defer { session.commitConfiguration() }
        let input = try AVCaptureDeviceInput(device: device)
        guard session.canAddInput(input) else { throw Problem.missing }
        session.addInput(input)
        // A hand at arm's length is a tenth of the picture. In a smaller one that left 60 pixels
        // for all of it, and a few for the space between two fingertips.
        let isSharp = session.canSetSessionPreset(.hd1280x720)
        session.sessionPreset = isSharp ? .hd1280x720 : .vga640x480
        Picture.ratio = isSharp ? 0.5625 : 0.75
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
        if isPatient, t - lastSeen > 3, count % 6 != 0 { return }
        guard let image = CMSampleBufferGetImageBuffer(buffer) else { return }
        film?.add(buffer, at: t)
        let seen = finder.find(in: image)
        let hand = follower.follow(seen, at: t)
        if hand != nil { lastSeen = t }
        DispatchQueue.main.async { self.onHand?(hand, seen, t) }
    }
}
