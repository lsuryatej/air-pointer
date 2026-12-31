import AVFoundation

/// Saves what the camera sees to a file on this Mac. Used on the camera's own queue.
final class Film {
    private let writer: AVAssetWriter
    private var input: AVAssetWriterInput?
    /// Called on the main thread once the file is whole, with when each picture was taken.
    var onEnd: (([Double]) -> Void)?
    private var times: [Double] = []

    init(to url: URL) throws { writer = try AVAssetWriter(outputURL: url, fileType: .mov) }

    /// As big as the pictures that come in.
    private func prepare(for buffer: CMSampleBuffer) {
        guard let image = CMSampleBufferGetImageBuffer(buffer) else { return }
        let width = CVPixelBufferGetWidth(image), height = CVPixelBufferGetHeight(image)
        let new = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.hevc, AVVideoWidthKey: width, AVVideoHeightKey: height,
            AVVideoCompressionPropertiesKey: [AVVideoAverageBitRateKey: 10 * width * height], // enough to look at single fingers
        ])
        new.expectsMediaDataInRealTime = true
        writer.add(new)
        input = new
    }

    func add(_ buffer: CMSampleBuffer, at t: Double) {
        if writer.status == .unknown {
            if input == nil { prepare(for: buffer) }
            guard input != nil, writer.startWriting() else { return }
            writer.startSession(atSourceTime: CMSampleBufferGetPresentationTimeStamp(buffer))
        }
        // A picture that cannot be saved in time is left out, and not listed.
        guard writer.status == .writing, let input, input.isReadyForMoreMediaData, input.append(buffer) else { return }
        times.append(t)
    }

    func finish() {
        guard writer.status == .writing, let input else { return done([]) }
        input.markAsFinished()
        writer.finishWriting { self.done(self.writer.status == .completed ? self.times : []) }
    }

    private func done(_ times: [Double]) { DispatchQueue.main.async { self.onEnd?(times) } }
}
