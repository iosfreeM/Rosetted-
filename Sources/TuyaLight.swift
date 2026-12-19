import Foundation
import Network
import CommonCrypto
import SwiftUI
import UIKit

/// Управление Tuya Wi-Fi LED-контроллером (WX300P) по локальной сети, протокол 3.3.
final class TuyaLight: ObservableObject {
    @Published var host: String { didSet { defaults.set(host, forKey: "tHost") } }
    @Published var devId: String { didSet { defaults.set(devId, forKey: "tId") } }
    @Published var localKey: String { didSet { defaults.set(localKey, forKey: "tKey") } }
    @Published var dpSwitch: String { didSet { defaults.set(dpSwitch, forKey: "tDpSw") } }
    @Published var dpMode: String { didSet { defaults.set(dpMode, forKey: "tDpMode") } }
    @Published var dpColor: String { didSet { defaults.set(dpColor, forKey: "tDpColor") } }

    @Published var isOn: Bool? = nil
    @Published var mode: String = "colour"
    @Published var hue: Double = 0.0
    @Published var sat: Double = 1.0
    @Published var val: Double = 1.0
    @Published var status: String = "Не настроено"
    @Published var log: [String] = []

    private let defaults = UserDefaults.standard
    private var colorFormat = 2
    private var work: DispatchWorkItem?

    init() {
        let d = UserDefaults.standard
        host = d.string(forKey: "tHost") ?? ""
        devId = d.string(forKey: "tId") ?? ""
        localKey = d.string(forKey: "tKey") ?? ""
        dpSwitch = d.string(forKey: "tDpSw") ?? "20"
        dpMode = d.string(forKey: "tDpMode") ?? "21"
        dpColor = d.string(forKey: "tDpColor") ?? "24"
    }

    var configured: Bool {
        !host.trimmingCharacters(in: .whitespaces).isEmpty
            && !devId.trimmingCharacters(in: .whitespaces).isEmpty
            && localKey.trimmingCharacters(in: .whitespaces).utf8.count == 16
    }

    var color: Color { Color(hue: hue, saturation: sat, brightness: val) }

    // MARK: действия
    func query() {
        guard configured else { return }
        let id = devId.trimmingCharacters(in: .whitespaces)
        transact(cmd: 0x0A, body: ["gwId": id, "devId": id, "uid": id, "t": ts()], withHeader: false) { [weak self] err, obj in
            guard let self else { return }
            if let err { self.status = err; return }
            self.status = "На связи"
            if let dps = obj?["dps"] as? [String: Any] { self.applyDps(dps) }
            else if let obj { self.addLog("← " + String(describing: obj)) }
        }
    }

    func setPower(_ on: Bool) {
        isOn = on
        setDps([dpSwitch: on])
    }

    func setMode(_ m: String) {
        mode = m
        setDps([dpSwitch: true, dpMode: m])
        isOn = true
    }

    func setHS(_ h: Double, _ s: Double) {
        hue = h; sat = s
        pushColor()
    }

    func setBrightness(_ v: Double) {
        val = v
        pushColor()
    }

    func setColor(_ c: Color) {
        var h: CGFloat = 0, s: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        UIColor(c).getHue(&h, saturation: &s, brightness: &b, alpha: &a)
        hue = Double(h); sat = Double(s); val = max(0.05, Double(b))
        pushColor()
    }

    func handle(_ url: URL) {
        switch (url.host ?? "").lowercased() {
        case "light-on": setPower(true)
        case "light-off": setPower(false)
        case "light-toggle": setPower(!(isOn ?? false))
        case "light-color":
            let hex = url.lastPathComponent
            if hex.count == 6, let n = Int(hex, radix: 16) {
                let c = Color(red: Double((n >> 16) & 255) / 255, green: Double((n >> 8) & 255) / 255, blue: Double(n & 255) / 255)
                setColor(c)
            }
        default: break
        }
    }

    // MARK: внутреннее
    private func pushColor() {
        work?.cancel()
        let w = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.mode = "colour"
            self.isOn = true
            self.setDps([self.dpSwitch: true, self.dpMode: "colour", self.dpColor: self.colorHex()])
        }
        work = w
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15, execute: w)
    }

    private func colorHex() -> String {
        let h = min(360, Int((hue * 360).rounded()))
        if colorFormat == 1 {
            let ui = UIColor(hue: CGFloat(hue), saturation: CGFloat(sat), brightness: CGFloat(val), alpha: 1)
            var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
            ui.getRed(&r, green: &g, blue: &b, alpha: &a)
            return String(format: "%02x%02x%02x%04x%02x%02x", Int(r * 255), Int(g * 255), Int(b * 255), h, Int(sat * 255), Int(val * 255))
        }
        return String(format: "%04x%04x%04x", h, Int(sat * 1000), Int(val * 1000))
    }

    private func applyDps(_ dps: [String: Any]) {
        addLog("DPS: " + String(describing: dps))
        if let on = dps[dpSwitch] as? Bool { isOn = on }
        if let m = dps[dpMode] as? String { mode = m }
        if let c = dps[dpColor] as? String {
            let a = Array(c)
            func hx(_ x: Int, _ y: Int) -> Double? {
                guard y <= a.count, let v = Int(String(a[x..<y]), radix: 16) else { return nil }
                return Double(v)
            }
            if a.count == 12, let h = hx(0, 4), let s = hx(4, 8), let v = hx(8, 12) {
                colorFormat = 2
                hue = min(1, h / 360); sat = min(1, s / 1000); val = max(0.05, min(1, v / 1000))
            } else if a.count == 14, let h = hx(6, 10), let s = hx(10, 12), let v = hx(12, 14) {
                colorFormat = 1
                hue = min(1, h / 360); sat = min(1, s / 255); val = max(0.05, min(1, v / 255))
            }
        }
    }

    private func setDps(_ dps: [String: Any]) {
        guard configured else { status = "Не настроено"; return }
        let id = devId.trimmingCharacters(in: .whitespaces)
        transact(cmd: 0x07, body: ["devId": id, "uid": id, "t": ts(), "dps": dps], withHeader: true) { [weak self] err, _ in
            self?.status = err ?? "Готово"
        }
    }

    private func ts() -> String { String(Int(Date().timeIntervalSince1970)) }

    private func addLog(_ s: String) {
        log.append(s)
        if log.count > 60 { log.removeFirst(log.count - 60) }
    }

    // MARK: протокол Tuya 3.3
    private enum Parsed { case incomplete, ok([String: Any]), fail(String) }

    private func transact(cmd: UInt32, body: [String: Any], withHeader: Bool,
                          completion: @escaping (String?, [String: Any]?) -> Void) {
        let ip = host.trimmingCharacters(in: .whitespaces)
        guard let plain = try? JSONSerialization.data(withJSONObject: body, options: []),
              let enc = aes(plain, encrypt: true) else {
            completion("Ошибка шифрования (Local Key должен быть 16 символов)", nil); return
        }
        addLog("→ " + (String(data: plain, encoding: .utf8) ?? ""))
        var payload = Data()
        if withHeader { payload.append(Data("3.3".utf8)); payload.append(Data(count: 12)) }
        payload.append(enc)

        var packet = Data()
        packet.append(be32(0x000055AA)); packet.append(be32(1)); packet.append(be32(cmd))
        packet.append(be32(UInt32(payload.count + 8)))
        packet.append(payload)
        packet.append(be32(crc32(packet)))
        packet.append(be32(0x0000AA55))

        let conn = NWConnection(host: NWEndpoint.Host(ip), port: 6668, using: .tcp)
        var finished = false
        var buf = Data()

        func finish(_ err: String?, _ obj: [String: Any]?) {
            if finished { return }
            finished = true
            conn.cancel()
            DispatchQueue.main.async { completion(err, obj) }
        }

        func recv() {
            conn.receive(minimumIncompleteLength: 1, maximumLength: 4096) { [weak self] data, _, isComplete, error in
                guard let self else { finish("Отменено", nil); return }
                if let data { buf.append(data) }
                switch self.parse(buf) {
                case .ok(let o): finish(nil, o); return
                case .fail(let m): finish(m, nil); return
                case .incomplete: break
                }
                if error != nil || isComplete { finish("Соединение закрыто", nil); return }
                recv()
            }
        }

        conn.stateUpdateHandler = { state in
            switch state {
            case .ready:
                conn.send(content: packet, completion: .contentProcessed { e in
                    if e != nil { finish("Не удалось отправить", nil) }
                })
                recv()
            case .failed:
                finish("Нет связи с подсветкой (проверьте IP и Wi-Fi)", nil)
            case .waiting:
                finish("Нет связи с подсветкой (проверьте IP, Wi-Fi и доступ к локальной сети)", nil)
            default: break
            }
        }
        conn.start(queue: .global())
        DispatchQueue.global().asyncAfter(deadline: .now() + 4) { finish("Таймаут: подсветка не отвечает", nil) }
    }

    private func parse(_ buf: Data) -> Parsed {
        let b = [UInt8](buf)
        guard b.count >= 16 else { return .incomplete }
        let len = Int(rd32(b, 12))
        guard len >= 12 else { return .fail("Неверный ответ устройства") }
        guard b.count >= 16 + len else { return .incomplete }
        var payload = Array(b[(16 + 4)..<(16 + len - 8)])
        if payload.isEmpty { return .ok([:]) }
        if payload.count > 15, payload[0] == 0x33, payload[1] == 0x2E, payload[2] == 0x33 {
            payload = Array(payload[15...])
        }
        guard let dec = aes(Data(payload), encrypt: false) else {
            return .fail("Не удалось расшифровать ответ: проверьте Local Key")
        }
        if let obj = try? JSONSerialization.jsonObject(with: dec) as? [String: Any] { return .ok(obj) }
        return .fail("Ответ: " + String(decoding: dec, as: UTF8.self))
    }

    private func aes(_ data: Data, encrypt: Bool) -> Data? {
        let key = Array(localKey.trimmingCharacters(in: .whitespaces).utf8)
        guard key.count == 16 else { return nil }
        var out = Data(count: data.count + kCCBlockSizeAES128)
        var moved = 0
        let outCount = out.count
        let status: CCCryptorStatus = out.withUnsafeMutableBytes { outPtr in
            data.withUnsafeBytes { inPtr in
                key.withUnsafeBytes { keyPtr in
                    CCCrypt(CCOperation(encrypt ? kCCEncrypt : kCCDecrypt),
                            CCAlgorithm(kCCAlgorithmAES),
                            CCOptions(kCCOptionPKCS7Padding | kCCOptionECBMode),
                            keyPtr.baseAddress, 16, nil,
                            inPtr.baseAddress, data.count,
                            outPtr.baseAddress, outCount, &moved)
                }
            }
        }
        guard status == CCCryptorStatus(kCCSuccess) else { return nil }
        out.removeSubrange(moved..<out.count)
        return out
    }

    private func be32(_ v: UInt32) -> Data {
        Data([UInt8((v >> 24) & 0xFF), UInt8((v >> 16) & 0xFF), UInt8((v >> 8) & 0xFF), UInt8(v & 0xFF)])
    }

    private func rd32(_ b: [UInt8], _ o: Int) -> UInt32 {
        UInt32(b[o]) << 24 | UInt32(b[o + 1]) << 16 | UInt32(b[o + 2]) << 8 | UInt32(b[o + 3])
    }

    private func crc32(_ data: Data) -> UInt32 {
        var table = [UInt32](repeating: 0, count: 256)
        for i in 0..<256 {
            var c = UInt32(i)
            for _ in 0..<8 { c = (c & 1) != 0 ? (0xEDB88320 ^ (c >> 1)) : (c >> 1) }
            table[i] = c
        }
        var crc: UInt32 = 0xFFFFFFFF
        for b in data { crc = table[Int((crc ^ UInt32(b)) & 0xFF)] ^ (crc >> 8) }
        return crc ^ 0xFFFFFFFF
    }
}
