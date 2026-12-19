import Foundation
import CoreBluetooth

struct FoundDevice: Identifiable {
    let id: UUID
    let peripheral: CBPeripheral
    var name: String
    var rssi: Int
}

enum PlugAction { case on, off, toggle }

final class PlugBLE: NSObject, ObservableObject {
    // Nordic UART — на нём работает протокол Ready for Sky (R4S)
    static let service = CBUUID(string: "6E400001-B5A3-F393-E0A9-E50E24DCCA9E")
    static let txUUID  = CBUUID(string: "6E400002-B5A3-F393-E0A9-E50E24DCCA9E")
    static let rxUUID  = CBUUID(string: "6E400003-B5A3-F393-E0A9-E50E24DCCA9E")

    @Published var found: [FoundDevice] = []
    @Published var status = "Запуск…"
    @Published var connected = false
    @Published var ready = false
    @Published var isOn: Bool? = nil
    @Published var log: [String] = []
    @Published var hasSaved: Bool
    @Published var timerEnd: Date? = nil

    @Published var onHex: String { didSet { defaults.set(onHex, forKey: "onHex") } }
    @Published var offHex: String { didSet { defaults.set(offHex, forKey: "offHex") } }

    // Расписание (минуты от полуночи)
    @Published var schedOnEnabled: Bool { didSet { defaults.set(schedOnEnabled, forKey: "sOnE") } }
    @Published var schedOffEnabled: Bool { didSet { defaults.set(schedOffEnabled, forKey: "sOffE") } }
    @Published var schedOnMinutes: Int { didSet { defaults.set(schedOnMinutes, forKey: "sOnM") } }
    @Published var schedOffMinutes: Int { didSet { defaults.set(schedOffMinutes, forKey: "sOffM") } }

    private let defaults = UserDefaults.standard
    private var central: CBCentralManager!
    private var peripheral: CBPeripheral?
    private var tx: CBCharacteristic?
    private var rx: CBCharacteristic?
    private var counter: UInt8 = 0
    private var lastCmd: UInt8?
    private var pendingState: Bool?
    private var pendingAction: PlugAction?
    private var ticker: Timer?
    private var lastMinute = -1

    override init() {
        let d = UserDefaults.standard
        hasSaved = d.string(forKey: "periph") != nil
        onHex = d.string(forKey: "onHex") ?? "03"
        offHex = d.string(forKey: "offHex") ?? "04"
        schedOnEnabled = d.bool(forKey: "sOnE")
        schedOffEnabled = d.bool(forKey: "sOffE")
        schedOnMinutes = d.object(forKey: "sOnM") as? Int ?? 8 * 60
        schedOffMinutes = d.object(forKey: "sOffM") as? Int ?? 23 * 60
        super.init()
        central = CBCentralManager(delegate: self, queue: .main)
        ticker = Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { [weak self] _ in self?.tick() }
    }

    // MARK: ключ авторизации (8 байт), генерируется один раз
    private var keyBytes: [UInt8] {
        if let s = defaults.string(forKey: "key"), let b = Self.bytes(fromHex: s), b.count == 8 { return b }
        let b = (0..<8).map { _ in UInt8.random(in: 0...255) }
        defaults.set(Self.hex(b, sep: ""), forKey: "key")
        return b
    }

    // MARK: публичные действия
    func setPower(_ on: Bool) {
        let hex = on ? onHex : offHex
        guard let b = Self.bytes(fromHex: hex), let cmd = b.first else {
            addLog("Неверный hex-код команды"); return
        }
        pendingState = on
        send(cmd, Array(b.dropFirst()))
    }

    func toggle() { setPower(!(isOn ?? false)) }
    func requestStatus() { send(0x06) }
    func authorize() { send(0xFF, keyBytes) }

    /// Выполнить действие; если ещё нет соединения — выполнится, как только оно появится
    func perform(_ a: PlugAction) {
        guard connected, ready else { pendingAction = a; return }
        switch a {
        case .on: setPower(true)
        case .off: setPower(false)
        case .toggle: toggle()
        }
    }

    func handle(_ url: URL) {
        guard url.scheme?.lowercased() == "skyplug" else { return }
        let word = (url.host ?? url.path).lowercased().replacingOccurrences(of: "/", with: "")
        switch word {
        case "on": perform(.on)
        case "off": perform(.off)
        case "toggle": perform(.toggle)
        default: break
        }
    }

    func startTimer(minutes: Int) {
        perform(.on)
        timerEnd = Date().addingTimeInterval(Double(minutes) * 60)
    }

    func cancelTimer() { timerEnd = nil }

    func select(_ d: FoundDevice) {
        if let old = peripheral, old.identifier != d.id { central.cancelPeripheralConnection(old) }
        defaults.set(d.id.uuidString, forKey: "periph")
        hasSaved = true
        connect(d.peripheral)
    }

    func forget() {
        let p = peripheral
        peripheral = nil
        if let p { central.cancelPeripheralConnection(p) }
        defaults.removeObject(forKey: "periph")
        hasSaved = false
        connected = false
        ready = false
        isOn = nil
        found = []
        startScan()
    }

    func rescan() { found = []; startScan() }

    // MARK: таймер и расписание
    private func tick() {
        let now = Date()
        if let end = timerEnd, now >= end {
            timerEnd = nil
            perform(.off)
        }
        let c = Calendar.current.dateComponents([.hour, .minute], from: now)
        let m = (c.hour ?? 0) * 60 + (c.minute ?? 0)
        if m != lastMinute {
            lastMinute = m
            if schedOnEnabled && m == schedOnMinutes { perform(.on) }
            if schedOffEnabled && m == schedOffMinutes { perform(.off) }
        }
    }

    // MARK: внутреннее
    private func startScan() {
        guard central.state == .poweredOn else { return }
        if !hasSaved { status = "Поиск устройств…" }
        central.scanForPeripherals(withServices: nil, options: nil)
    }

    func stopScan() { central?.stopScan() }

    private func connect(_ p: CBPeripheral) {
        central.stopScan()
        peripheral = p
        p.delegate = self
        status = "Подключение…"
        central.connect(p, options: nil)
    }

    private func send(_ cmd: UInt8, _ data: [UInt8] = []) {
        guard let p = peripheral, let tx, connected else { addLog("Нет соединения"); return }
        counter = counter &+ 1
        if counter == 0 { counter = 1 }
        let bytes: [UInt8] = [0x55, counter, cmd] + data + [0xAA]
        let type: CBCharacteristicWriteType = tx.properties.contains(.writeWithoutResponse) ? .withoutResponse : .withResponse
        lastCmd = cmd
        p.writeValue(Data(bytes), for: tx, type: type)
        addLog("→ " + Self.hex(bytes))
    }

    private func addLog(_ s: String) {
        log.append(s)
        if log.count > 80 { log.removeFirst(log.count - 80) }
    }

    static func hex(_ b: [UInt8], sep: String = " ") -> String {
        b.map { String(format: "%02X", $0) }.joined(separator: sep)
    }

    static func bytes(fromHex s: String) -> [UInt8]? {
        let clean = s.filter { $0.isHexDigit }
        guard !clean.isEmpty, clean.count % 2 == 0 else { return nil }
        var out: [UInt8] = []
        var i = clean.startIndex
        while i < clean.endIndex {
            let j = clean.index(i, offsetBy: 2)
            guard let v = UInt8(clean[i..<j], radix: 16) else { return nil }
            out.append(v); i = j
        }
        return out
    }

    private func score(_ n: String) -> Int {
        let l = n.lowercased()
        return ["rsp", "r4s", "redmond", "sky"].contains(where: { l.contains($0) }) ? 1 : 0
    }
}

// MARK: - CBCentralManagerDelegate
extension PlugBLE: CBCentralManagerDelegate {
    func centralManagerDidUpdateState(_ c: CBCentralManager) {
        guard c.state == .poweredOn else {
            status = "Включите Bluetooth"; connected = false; ready = false; return
        }
        if let s = defaults.string(forKey: "periph"), let uuid = UUID(uuidString: s),
           let p = c.retrievePeripherals(withIdentifiers: [uuid]).first {
            connect(p)
        } else {
            defaults.removeObject(forKey: "periph")
            hasSaved = false
            startScan()
        }
    }

    func centralManager(_ c: CBCentralManager, didDiscover p: CBPeripheral,
                        advertisementData: [String: Any], rssi RSSI: NSNumber) {
        let name = (advertisementData[CBAdvertisementDataLocalNameKey] as? String) ?? p.name ?? ""
        guard !name.isEmpty else { return }
        if let i = found.firstIndex(where: { $0.id == p.identifier }) {
            found[i].rssi = RSSI.intValue
        } else {
            found.append(FoundDevice(id: p.identifier, peripheral: p, name: name, rssi: RSSI.intValue))
            found.sort { score($0.name) != score($1.name) ? score($0.name) > score($1.name) : $0.rssi > $1.rssi }
        }
    }

    func centralManager(_ c: CBCentralManager, didConnect p: CBPeripheral) {
        status = "Подключено…"
        p.discoverServices([Self.service])
    }

    func centralManager(_ c: CBCentralManager, didFailToConnect p: CBPeripheral, error: Error?) {
        status = "Не удалось подключиться"
        if peripheral === p { c.connect(p, options: nil) }
    }

    func centralManager(_ c: CBCentralManager, didDisconnectPeripheral p: CBPeripheral, error: Error?) {
        connected = false
        ready = false
        tx = nil; rx = nil
        if peripheral === p {
            status = "Отключено, переподключаюсь…"
            c.connect(p, options: nil)
        }
    }
}

// MARK: - CBPeripheralDelegate
extension PlugBLE: CBPeripheralDelegate {
    func peripheral(_ p: CBPeripheral, didDiscoverServices error: Error?) {
        guard let s = p.services?.first(where: { $0.uuid == Self.service }) else {
            status = "Сервис не найден — возможно, это не та розетка"; return
        }
        p.discoverCharacteristics([Self.txUUID, Self.rxUUID], for: s)
    }

    func peripheral(_ p: CBPeripheral, didDiscoverCharacteristicsFor s: CBService, error: Error?) {
        for ch in s.characteristics ?? [] {
            if ch.uuid == Self.txUUID { tx = ch }
            if ch.uuid == Self.rxUUID { rx = ch; p.setNotifyValue(true, for: ch) }
        }
        guard tx != nil, rx != nil else { status = "Нет нужных характеристик"; return }
        connected = true
        ready = false
        status = "Авторизация…"
        authorize()
    }

    func peripheral(_ p: CBPeripheral, didUpdateValueFor ch: CBCharacteristic, error: Error?) {
        guard let d = ch.value else { return }
        let b = [UInt8](d)
        addLog("← " + Self.hex(b))
        guard b.count >= 4, b.first == 0x55 else { return }
        let cmd = b[2]
        let ok = b[3] == 1
        if cmd == 0xFF {
            ready = true
            if ok {
                status = "Готово"
                send(0x06)
            } else {
                status = "Розетка не приняла ключ. Сбросьте её (зажать кнопку до мигания) и нажмите «Авторизоваться»"
            }
            if let a = pendingAction {
                pendingAction = nil
                perform(a)
            }
        } else if cmd == lastCmd, let ps = pendingState {
            if ok { isOn = ps }
            pendingState = nil
        }
    }
}
