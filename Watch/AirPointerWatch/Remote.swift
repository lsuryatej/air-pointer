import CoreBluetooth
import CoreMotion
import Observation
import WatchKit

/// Finds the Mac, pairs with it, and sends what the wrist, a finger and the crown do.
@Observable final class Remote: NSObject {
    enum Stage: Equatable { case bluetoothOff, looking, comparing(String), refused, ready }
    enum Way: String, CaseIterable { case aim = "Aim", touchpad = "Touchpad" }

    private(set) var stage = Stage.looking
    var way = Way(rawValue: UserDefaults.standard.string(forKey: "way") ?? "") ?? .aim {
        didSet {
            UserDefaults.standard.set(way.rawValue, forKey: "way")
            updateMotion()
        }
    }
    /// In case the pointer goes the wrong way on some wrist.
    var isReversed = UserDefaults.standard.bool(forKey: "isReversed") {
        didSet { UserDefaults.standard.set(isReversed, forKey: "isReversed") }
    }
    /// What the last stretch of use cost, to answer the battery question on this very watch.
    private(set) var battery = UserDefaults.standard.string(forKey: "battery")

    @ObservationIgnored private var radio: CBCentralManager!
    @ObservationIgnored private var mac: CBPeripheral?
    @ObservationIgnored private var toMac: CBCharacteristic?
    @ObservationIgnored private var end = WatchEnd(id: Keychain.read("id"), shared: Keychain.read("key"))
    @ObservationIgnored private let motion = CMMotionManager()
    @ObservationIgnored private var last: Double?
    @ObservationIgnored private var owed = SIMD2<Double>.zero // moved but not sent yet
    @ObservationIgnored private var turned = 0.0 // by the crown
    @ObservationIgnored private var beat: Timer?
    @ObservationIgnored private var since: (date: Date, level: Float)?
    @ObservationIgnored private var isAwake = true

    override init() {
        super.init()
        Keychain.write(end.id, "id")
        radio = CBCentralManager(delegate: self, queue: .main)
    }

    // MARK: What the person does

    func move(by: SIMD2<Double>) { owed += by }
    func turnCrown(by: Double) { turned += by }
    func wakePointer() { send(.wake) }
    func down() { send(.down) }
    func up() { send(.up) }
    func tap() { send(.tap) }
    func doubleTap() { send(.doubleTap) }

    func wake(_ on: Bool) {
        guard on != isAwake else { return }
        isAwake = on
        if !on { send(.leave) }
        updateMotion()
        if on, stage != .ready { look() }
    }

    func tryAgain() {
        if let mac { radio.cancelPeripheralConnection(mac) } else { look() }
    }

    // MARK: Sending

    private func updateMotion() {
        beat?.invalidate()
        beat = nil
        let isOn = stage == .ready && isAwake
        measure(isOn)
        guard isOn else { return motion.stopDeviceMotionUpdates() }
        if way == .aim, motion.isDeviceMotionAvailable {
            motion.deviceMotionUpdateInterval = 1 / 50
            last = nil
            motion.startDeviceMotionUpdates(to: .main) { [weak self] m, _ in if let m { self?.feel(m) } }
        } else {
            motion.stopDeviceMotionUpdates()
        }
        // Thirty times a second is as often as the camera, and spares the battery.
        beat = Timer.scheduledTimer(withTimeInterval: 1 / 30, repeats: true) { [weak self] _ in self?.flush() }
    }

    private func feel(_ m: CMDeviceMotion) {
        defer { last = m.timestamp }
        guard let last, m.timestamp - last < 0.2 else { return }
        let device = WKInterfaceDevice.current()
        // Is the crown on the side of the hand?
        let isHandSide = (device.wristLocation == .left) == (device.crownOrientation == .right)
        let aim = WristAim(crownSide: isHandSide ? 1 : -1)
        let w = m.rotationRate, g = m.gravity
        let by = aim.move(turning: SIMD3(w.x, w.y, w.z), gravity: SIMD3(g.x, g.y, g.z), over: m.timestamp - last)
        owed += isReversed ? -by : by
    }

    @ObservationIgnored private var quiet = 0
    private func flush() {
        guard let mac, mac.canSendWriteWithoutResponse else { return } // it adds up until there is room
        quiet += 1
        if abs(turned) >= 1 {
            let whole = turned.rounded()
            turned -= whole
            send(.scroll(whole))
        }
        if abs(owed.x) + abs(owed.y) > 0.0008 {
            send(.move(owed))
            owed = .zero
        } else if quiet > 10 {
            send(.still)
        }
    }

    private func send(_ message: Message) {
        guard stage == .ready, let mac, let toMac, let data = end.seal(message) else { return }
        quiet = 0
        mac.writeValue(data, for: toMac, type: .withoutResponse)
    }

    // MARK: Battery

    private func measure(_ on: Bool) {
        let device = WKInterfaceDevice.current()
        device.isBatteryMonitoringEnabled = true
        if on, since == nil { since = (.now, device.batteryLevel) }
        guard !on, let was = since else { return }
        since = nil
        let minutes = Date.now.timeIntervalSince(was.date) / 60
        guard minutes > 5, was.level > 0 else { return } // too short to tell
        let used = Int(((was.level - device.batteryLevel) * 100).rounded())
        battery = "\(way.rawValue): \(used)% in \(Int(minutes)) min"
        UserDefaults.standard.set(battery, forKey: "battery")
    }
}

// MARK: Bluetooth

extension Remote: CBCentralManagerDelegate, CBPeripheralDelegate {
    private var service: CBUUID { CBUUID(string: Air.service) }

    private func look() {
        guard radio.state == .poweredOn else { return stage = .bluetoothOff }
        guard mac == nil else { return }
        stage = .looking
        radio.scanForPeripherals(withServices: [service])
    }

    func centralManagerDidUpdateState(_: CBCentralManager) {
        if radio.state != .poweredOn { (mac, toMac) = (nil, nil) }
        look()
        updateMotion()
    }

    func centralManager(_: CBCentralManager, didDiscover found: CBPeripheral, advertisementData _: [String: Any], rssi _: NSNumber) {
        radio.stopScan()
        mac = found
        found.delegate = self
        radio.connect(found)
    }

    func centralManager(_: CBCentralManager, didConnect found: CBPeripheral) { found.discoverServices([service]) }
    func centralManager(_: CBCentralManager, didFailToConnect _: CBPeripheral, error _: Error?) { lost() }
    func centralManager(_: CBCentralManager, didDisconnectPeripheral _: CBPeripheral, error _: Error?) { lost() }

    private func lost() {
        (mac, toMac) = (nil, nil)
        stage = .looking
        updateMotion()
        look()
    }

    func peripheral(_ mac: CBPeripheral, didDiscoverServices _: Error?) {
        guard let s = mac.services?.first(where: { $0.uuid == service }) else { return radio.cancelPeripheralConnection(mac) }
        mac.discoverCharacteristics(nil, for: s)
    }

    func peripheral(_ mac: CBPeripheral, didDiscoverCharacteristicsFor s: CBService, error _: Error?) {
        toMac = s.characteristics?.first { $0.uuid == CBUUID(string: Air.toMac) }
        guard toMac != nil, let answers = s.characteristics?.first(where: { $0.uuid == CBUUID(string: Air.toWatch) }) else { return radio.cancelPeripheralConnection(mac) }
        mac.setNotifyValue(true, for: answers)
    }

    func peripheral(_ mac: CBPeripheral, didUpdateNotificationStateFor c: CBCharacteristic, error _: Error?) {
        guard c.isNotifying, let toMac else { return }
        mac.writeValue(end.hello(), for: toMac, type: .withResponse)
    }

    func peripheral(_ mac: CBPeripheral, didUpdateValueFor c: CBCharacteristic, error _: Error?) {
        guard let data = c.value, let toMac else { return }
        if let back = end.receive(data) { mac.writeValue(back, for: toMac, type: .withResponse) }
        let before = stage
        stage = switch end.state {
        case .waiting: .looking
        case .comparing(let code): .comparing(code)
        case .refused: .refused
        case .ready: .ready
        }
        guard stage != before else { return }
        if stage == .ready {
            Keychain.write(end.shared, "key")
            WKInterfaceDevice.current().play(.success)
        }
        updateMotion()
    }
}
