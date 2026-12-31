import AVFoundation

/// Saves what the camera sees to a file on this Mac. Used on the camera's own queue.
final class Film {
    private let writer: AVAssetWriter
    private let input: AVAssetWriterInput
    /// Called on the main thread once the file is whole, with when each picture was taken.
    var onEnd: (([Double]) -> Void)?
    private var times: [Double] = []

    init(to url: URL, width: Int = 640, height: Int = 480) throws {
        writer = try AVAssetWriter(outputURL: url, fileType: .mov)
        input = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.hevc, AVVideoWidthKey: width, AVVideoHeightKey: height,
            AVVideoCompressionPropertiesKey: [AVVideoAverageBitRateKey: 4_000_000], // enough to look at single fingers
        ])
        input.expectsMediaDataInRealTime = true
        writer.add(input)
    }

    func add(_ buffer: CMSampleBuffer, at t: Double) {
        if writer.status == .unknown {
            guard writer.startWriting() else { return }
            writer.startSession(atSourceTime: CMSampleBufferGetPresentationTimeStamp(buffer))
        }
        // A picture that cannot be saved in time is left out, and not listed.
        guard writer.status == .writing, input.isReadyForMoreMediaData, input.append(buffer) else { return }
        times.append(t)
    }

    func finish() {
        guard writer.status == .writing else { return done([]) }
        input.markAsFinished()
        writer.finishWriting { self.done(self.writer.status == .completed ? self.times : []) }
    }

    private func done(_ times: [Double]) { DispatchQueue.main.async { self.onEnd?(times) } }
}
