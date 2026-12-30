import AppKit
import CoreBluetooth
import RemoteLink

/// Waits for the watch over Bluetooth. The Mac offers and the watch connects, because
/// watchOS allows an app nothing else without a phone or network in between.
final class WatchReceiver: NSObject, CBPeripheralManagerDelegate {
    enum State { case off, blocked, waiting, connected }

    var onMessage: ((Message) -> Void)?
    private(set) var state = State.off

    private var radio: CBPeripheralManager?
    private let toWatch = CBMutableCharacteristic(type: CBUUID(string: Air.toWatch), properties: .notify, value: nil, permissions: .readable)
    private let toMac = CBMutableCharacteristic(type: CBUUID(string: Air.toMac), properties: [.write, .writeWithoutResponse], value: nil, permissions: .writeable)
    private var watch: CBCentral?
    private var end = WatchReceiver.newEnd()
    private var unsent: [Data] = []
    private var isAsking = false
    private var refused: Set<UUID> = [] // asks once, not over and over

    // One watch is enough, so a single entry holds its id and key.
    private static func newEnd() -> MacEnd {
        MacEnd { id in
            guard let kept = Keychain.read("watch"), kept.count == 48, kept.prefix(16) == id else { return nil }
            return Data(kept.suffix(32))
        }
    }

    static var isPaired: Bool { Keychain.read("watch") != nil }
    func forget() {
        Keychain.write(nil, "watch")
        (end, watch) = (Self.newEnd(), nil)
        if state == .connected { state = .waiting }
    }

    /// macOS asks about Bluetooth the first time.
    func start() {
        guard radio == nil else { return }
        state = .waiting
        radio = CBPeripheralManager(delegate: self, queue: .main)
    }

    func stop() {
        radio?.stopAdvertising()
        radio?.removeAllServices()
        (radio, watch, unsent, state, refused) = (nil, nil, [], .off, [])
    }

    func peripheralManagerDidUpdateState(_ radio: CBPeripheralManager) {
        guard radio.state == .poweredOn else {
            (watch, state) = (nil, .blocked)
            return
        }
        state = .waiting
        radio.removeAllServices()
        let service = CBMutableService(type: CBUUID(string: Air.service), primary: true)
        service.characteristics = [toWatch, toMac]
        radio.add(service)
        radio.startAdvertising([CBAdvertisementDataServiceUUIDsKey: [service.uuid], CBAdvertisementDataLocalNameKey: "Air Pointer"])
    }

    func peripheralManager(_: CBPeripheralManager, didReceiveWrite requests: [CBATTRequest]) {
        guard let first = requests.first else { return }
        // All of one call comes from one device.
        let from = first.central
        defer { radio?.respond(to: first, withResult: .success) }
        if refused.contains(from.identifier) {
            // So its screen says why nothing happens.
            radio?.updateValue(MacEnd.refusal, for: toWatch, onSubscribedCentrals: [from])
            return
        }
        // Once a watch is in use, nobody else gets to interrupt it.
        if state == .connected, let watch, watch.identifier != from.identifier { return }
        watch = from
        for data in Air.joined(requests.compactMap { r in r.value.map { (r.offset, $0) } }) { handle(end.receive(data)) }
    }

    func peripheralManager(_: CBPeripheralManager, central: CBCentral, didUnsubscribeFrom _: CBCharacteristic) {
        guard central.identifier == watch?.identifier else { return }
        onMessage?(.leave)
        (watch, unsent, state) = (nil, [], .waiting)
    }

    func peripheralManagerIsReady(toUpdateSubscribers _: CBPeripheralManager) { send() }

    private func handle(_ events: [MacEnd.Event]) {
        for event in events {
            switch event {
            case .reply(let data):
                unsent.append(data)
                send()
            case .compare(let code): ask(code)
            case .ready: state = .connected
            case .message(let m): onMessage?(m)
            }
        }
    }

    private func send() {
        while let next = unsent.first, let watch, radio?.updateValue(next, for: toWatch, onSubscribedCentrals: [watch]) == true { unsent.removeFirst() }
    }

    private func ask(_ code: String) {
        guard !isAsking else { return }
        isAsking = true
        let asked = watch?.identifier
        // Not from inside the Bluetooth callback, which has to return first.
        DispatchQueue.main.async { [self] in
            let alert = NSAlert()
            alert.messageText = "Does Your Watch Show \(code)?"
            alert.informativeText = "An Apple Watch wants to move the pointer and click on this Mac. Allow it only if it is yours and shows the same number."
            // Return does not let anyone in by accident.
            alert.addButton(withTitle: "Don’t Allow")
            alert.addButton(withTitle: "Allow").keyEquivalent = ""
            NSApp.activate()
            let isSame = alert.runModal() == .alertSecondButtonReturn
            isAsking = false
            guard let asked, asked == watch?.identifier else { return }
            if !isSame { refused.insert(asked) }
            let (keep, events) = end.answer(isSame)
            if let keep { Keychain.write(keep.id + keep.shared, "watch") }
            handle(events)
        }
    }
}
