import AirPointerCore
import AppKit
import AVFoundation
import SwiftUI

/// What the camera sees, small in a corner, with the hand as the app understands it drawn on
/// top. Nothing in it is saved. It lets clicks through, and moves aside for the pointer.
final class CameraView {
    @Observable final class Model {
        var hand: Hand?
        var isPinched = false
        var said: String?
    }

    static let width = 224.0, edge = 16.0
    let model = Model()
    private var panel: NSPanel?
    private var preview: AVCaptureVideoPreviewLayer?
    private var isLeft = false

    func show(_ session: AVCaptureSession, on screen: NSScreen) {
        let panel = panel ?? make(session)
        self.panel = panel
        // Mirrored like the pointer, so moving right looks like moving right.
        if let link = preview?.connection, link.isVideoMirroringSupported {
            link.automaticallyAdjustsVideoMirroring = false
            link.isVideoMirrored = true
        }
        model.hand = nil
        place(on: screen)
        panel.orderFrontRegardless()
    }

    func hide() { panel?.orderOut(nil) }

    func see(_ hand: Hand?, isPinched: Bool, said: String?) {
        guard panel?.isVisible == true else { return }
        (model.hand, model.isPinched) = (hand, isPinched)
        if model.said != said { model.said = said }
    }

    /// pointer: with the origin at the bottom left of the main screen.
    func avoid(_ pointer: CGPoint, on screen: NSScreen) {
        guard let panel, panel.isVisible, panel.frame.insetBy(dx: -40, dy: -40).contains(pointer) else { return }
        isLeft.toggle()
        place(on: screen)
    }

    private func place(on screen: NSScreen) {
        panel?.setFrame(Self.frame(in: screen.visibleFrame, isLeft: isLeft), display: true)
    }

    static func frame(in area: CGRect, isLeft: Bool) -> CGRect {
        let height = (width * Picture.ratio).rounded()
        return CGRect(x: isLeft ? area.minX + edge : area.maxX - edge - width, y: area.minY + edge, width: width, height: height)
    }

    private func make(_ session: AVCaptureSession) -> NSPanel {
        let panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.ignoresMouseEvents = true
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        let view = NSView()
        view.wantsLayer = true
        view.layer?.cornerRadius = 12
        view.layer?.cornerCurve = .continuous
        view.layer?.masksToBounds = true
        view.layer?.backgroundColor = NSColor.black.cgColor
        let picture = AVCaptureVideoPreviewLayer(session: session)
        picture.videoGravity = .resizeAspectFill
        picture.autoresizingMask = [.layerWidthSizable, .layerHeightSizable]
        view.layer?.addSublayer(picture)
        preview = picture
        let host = NSHostingView(rootView: HandOnPicture(model: model))
        host.sizingOptions = []
        host.autoresizingMask = [.width, .height]
        view.addSubview(host)
        panel.contentView = view
        return panel
    }
}

/// How high the camera's picture is for a width of 1.
enum Picture { static var ratio = 0.5625 }

struct HandOnPicture: View {
    var model: CameraView.Model

    var body: some View {
        ZStack(alignment: .bottom) {
            if let hand = model.hand { LineHand(hand: hand, isPinched: model.isPinched, ink: .white, weight: 1.2) }
            if let said = model.said {
                Text(said).font(.callout.weight(.medium)).foregroundStyle(.white)
                    .padding(.horizontal, 9).padding(.vertical, 4)
                    .background(.black.opacity(0.62), in: .rect(cornerRadius: 7))
                    .padding(8)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityHidden(true)
    }
}
