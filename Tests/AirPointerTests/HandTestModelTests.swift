import AVFoundation
import Foundation
import HandTrials
import Testing
@testable import AirPointer
@testable import AirPointerCore

/// A grey picture such as the camera gives, for time t.
private func picture(at t: Double) -> CMSampleBuffer {
    var pixels: CVPixelBuffer?, format: CMFormatDescription?, buffer: CMSampleBuffer?
    CVPixelBufferCreate(nil, 640, 480, kCVPixelFormatType_420YpCbCr8BiPlanarFullRange, [kCVPixelBufferIOSurfacePropertiesKey: [:]] as CFDictionary, &pixels)
    CMVideoFormatDescriptionCreateForImageBuffer(allocator: nil, imageBuffer: pixels!, formatDescriptionOut: &format)
    var timing = CMSampleTimingInfo(duration: CMTime(value: 1, timescale: 30), presentationTimeStamp: CMTime(seconds: t, preferredTimescale: 600), decodeTimeStamp: .invalid)
    CMSampleBufferCreateReadyWithImageBuffer(allocator: nil, imageBuffer: pixels!, formatDescription: format!, sampleTiming: &timing, sampleBufferOut: &buffer)
    return buffer!
}

@MainActor private func eventually(_ isTrue: () -> Bool) async throws {
    for _ in 0..<500 where !isTrue() { try await _Concurrency.Task.sleep(for: .milliseconds(10)) }
    #expect(isTrue())
}

@MainActor @Test func aPartIsSavedWithItsFilmAndCarriedOnLater() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("hand-test-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: root) }
    let model = HandTestModel(root: root)
    #expect(model.savesFilm == nil && model.unfinished == nil)
    model.begin()
    #expect(model.page == .welcome, "nothing is saved before a choice is made")
    model.savesFilm = true
    model.begin()
    var film: Film?
    model.record = { new in
        film?.finish()
        film = new
    }

    // Broken off once, which must leave nothing behind that matters.
    model.start()
    for i in 0..<10 { film?.add(picture(at: Double(i) / 30), at: Double(i) / 30) }
    model.breakOff()
    #expect(model.page == .intro)

    model.start()
    var t = 100.0
    while model.page == .running, t < 200 {
        film?.add(picture(at: t), at: t)
        model.see(nil, Sighting(), at: t)
        for i in 1...4 { model.tick(at: t + Double(i) / 120) }
        t += 1 / 30
        // As fast as the film can be written, and no faster.
        if Int(t * 30) % 15 == 0 { try await _Concurrency.Task.sleep(for: .milliseconds(4)) }
    }
    try await eventually { model.index == 1 && model.page == .intro }
    let saved = model.home.appendingPathComponent("01-body-pinch")
    let take = try JSONDecoder().decode(HandTest.Take.self, from: Data(contentsOf: saved.appendingPathExtension("json")))
    let asset = AVURLAsset(url: saved.appendingPathExtension("mov"))
    let track = try #require(try await asset.loadTracks(withMediaType: .video).first)
    let reader = try AVAssetReader(asset: asset), output = AVAssetReaderTrackOutput(track: track, outputSettings: nil)
    reader.add(output)
    reader.startReading()
    var count = 0
    while let b = output.copyNextSampleBuffer() { count += CMSampleBufferGetNumSamples(b) }
    #expect(count == take.pictures.count && count > 100, "every picture in the film has its time: \(count), \(take.pictures.count)")
    #expect(take.pictures.first == 100)

    let later = HandTestModel(root: root)
    #expect(later.unfinished?.next == 1 && later.unfinished?.savesFilm == true)
    later.carryOn()
    #expect(later.page == .intro && later.index == 1)
}

@MainActor @Test func questionsAreAskedAndKept() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("hand-test-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: root) }
    let model = HandTestModel(root: root)
    model.savesFilm = false
    model.begin()
    var filmed = false
    model.record = { if $0 != nil { filmed = true } }
    model.index = HandTest.parts.firstIndex { $0.job == .drag }!
    model.start()
    model.test = HandTest.sat(model.part, by: .recorded)
    model.tick(at: 1e6)
    #expect(model.page == .asking && !model.isAnswered)
    let wrong = model.questions.first { $0.isMany }!
    model.choose("Nothing", for: wrong)
    model.choose("Jumpy", for: wrong)
    model.choose("Hard to aim", for: wrong)
    #expect(model.answers["wrong"] == ["Jumpy", "Hard to aim"])
    for q in model.questions where !q.isMany { model.choose(q.options[0], for: q); model.choose(q.options[1], for: q) }
    #expect(model.isAnswered)
    model.next()
    let take = try JSONDecoder().decode(HandTest.Take.self, from: Data(contentsOf: model.home.appendingPathComponent("08-body-drag.json")))
    #expect(take.answers["feel"] == ["Okay"] && take.pictures.isEmpty && !filmed)
}
