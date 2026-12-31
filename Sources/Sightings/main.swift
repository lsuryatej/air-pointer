// Runs both hand models over raw video, to test on footage: nv12 frames of 640 by 480 in,
// one line of numbers a frame out.
import AirPointerCore
import CoreVideo
import Foundation
import HandSight

let finder = HandFinder(model: URL(fileURLWithPath: CommandLine.arguments[1]))
guard finder.hasBoth else { fatalError("The second model did not load") }
let w = 640, h = 480, bytes = w * h * 3 / 2
var buffer: CVPixelBuffer!
CVPixelBufferCreate(nil, w, h, kCVPixelFormatType_420YpCbCr8BiPlanarFullRange, [kCVPixelBufferIOSurfacePropertiesKey: [:]] as CFDictionary, &buffer)
var frame = [UInt8](repeating: 0, count: bytes)
while fread(&frame, 1, bytes, stdin) == bytes {
    CVPixelBufferLockBaseAddress(buffer, [])
    for (plane, rows, from) in [(0, h, 0), (1, h / 2, w * h)] {
        let to = CVPixelBufferGetBaseAddressOfPlane(buffer, plane)!, step = CVPixelBufferGetBytesPerRowOfPlane(buffer, plane)
        frame.withUnsafeBytes { f in for y in 0..<rows { memcpy(to + y * step, f.baseAddress! + from + y * w, w) } }
    }
    CVPixelBufferUnlockBaseAddress(buffer, [])
    let s = finder.find(in: buffer)
    func said(_ v: [Double]) -> String { v.map { String(format: "%.4f", $0) }.joined(separator: " ") }
    print([said(s.points.flatMap { [$0.x, $0.y] }), said(s.sure), said(s.closer.flatMap { [$0.x, $0.y] })].joined(separator: ","))
}
