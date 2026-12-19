import SwiftUI

// MARK: - плитка подсветки
struct LightTile: View {
    @ObservedObject var light: TuyaLight
    @Binding var sheet: ActiveSheet?
    private var on: Bool { light.isOn == true }

    private var statusText: String {
        if !light.configured { return "Настроить" }
        switch light.isOn {
        case .some(true): return "Вкл"
        case .some(false): return "Выкл"
        case .none: return light.status
        }
    }

    var body: some View {
        Button {
            if light.configured { light.setPower(!on) } else { sheet = .lightSetup }
        } label: {
            VStack(alignment: .leading) {
                ZStack {
                    Circle().fill(on ? light.color.opacity(0.25) : Color.white.opacity(0.2))
                        .frame(width: 44, height: 44)
                    Image(systemName: "lightbulb.fill")
                        .font(.system(size: 20))
                        .foregroundStyle(on ? light.color : Color.white)
                }
                Spacer()
                Text("Подсветка").font(.system(size: 16, weight: .semibold))
                Text(statusText).font(.system(size: 14)).opacity(0.7).lineLimit(1)
            }
            .foregroundStyle(on ? Color.black.opacity(0.85) : Color.white)
            .padding(14)
            .frame(maxWidth: .infinity, minHeight: 150, alignment: .leading)
            .liquidGlass(RoundedRectangle(cornerRadius: 28, style: .continuous),
                         tint: on ? Color.white.opacity(0.7) : nil, interactive: true)
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button("Цвет и режимы") { sheet = .light }
            Button("Настройки подключения") { sheet = .lightSetup }
            Button("Включить") { light.setPower(true) }
            Button("Выключить") { light.setPower(false) }
        }
    }
}

// MARK: - цвет и режимы
struct LightSheet: View {
    @ObservedObject var light: TuyaLight
    var openSetup: () -> Void
    var dismiss: () -> Void

    private let swatches: [(Double, Double)] = [
        (0.0, 1), (0.07, 1), (0.15, 1), (0.33, 1), (0.5, 1), (0.62, 1), (0.75, 1), (0.9, 1), (0.0, 0)
    ]

    var body: some View {
        ZStack {
            HomeBackground()
            ScrollView {
                VStack(spacing: 16) {
                    HStack {
                        Text("Подсветка").font(.system(size: 30, weight: .bold))
                        Spacer()
                        Button(action: dismiss) {
                            Image(systemName: "xmark.circle.fill").font(.system(size: 28))
                                .symbolRenderingMode(.hierarchical)
                        }
                    }

                    Button { light.setPower(!(light.isOn ?? false)) } label: {
                        HStack {
                            Image(systemName: "power")
                            Text(light.isOn == true ? "Выключить" : "Включить").fontWeight(.semibold)
                        }
                        .frame(maxWidth: .infinity).padding(.vertical, 16)
                    }
                    .buttonStyle(.plain)
                    .liquidGlass(Capsule(), tint: light.isOn == true ? homeOrange.opacity(0.45) : nil, interactive: true)

                    VStack(alignment: .leading, spacing: 12) {
                        Text("Цвет").font(.headline)
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 12) {
                                ForEach(0..<swatches.count, id: \.self) { i in
                                    let sw = swatches[i]
                                    Button { light.setHS(sw.0, sw.1) } label: {
                                        Circle()
                                            .fill(Color(hue: sw.0, saturation: sw.1, brightness: 1))
                                            .frame(width: 44, height: 44)
                                            .overlay(Circle().strokeBorder(Color.white.opacity(0.8), lineWidth: 1.5))
                                    }
                                }
                            }
                            .padding(.vertical, 4)
                        }
                        ColorPicker("Свой цвет", selection: Binding(
                            get: { light.color },
                            set: { light.setColor($0) }
                        ), supportsOpacity: false)
                        HStack {
                            Image(systemName: "sun.min.fill")
                            Slider(value: Binding(get: { light.val }, set: { light.setBrightness($0) }), in: 0.05...1)
                                .tint(homeOrange)
                            Image(systemName: "sun.max.fill")
                        }
                    }
                    .glassCard()

                    VStack(alignment: .leading, spacing: 12) {
                        Text("Режим").font(.headline)
                        HStack(spacing: 8) {
                            modeButton("Цвет", "colour")
                            modeButton("Музыка", "music")
                            modeButton("Сцены", "scene")
                        }
                    }
                    .glassCard()

                    Text(light.status).font(.footnote).opacity(0.8)
                    Button("Настройки подключения", action: openSetup)
                        .buttonStyle(.bordered).tint(homeOrange)
                }
                .foregroundStyle(.white)
                .padding(20)
            }
        }
        .onAppear { light.query() }
    }

    @ViewBuilder
    private func modeButton(_ title: String, _ value: String) -> some View {
        if light.mode == value {
            Button(title) { light.setMode(value) }
                .buttonStyle(.borderedProminent).tint(homeOrange).frame(maxWidth: .infinity)
        } else {
            Button(title) { light.setMode(value) }
                .buttonStyle(.bordered).tint(homeOrange).frame(maxWidth: .infinity)
        }
    }
}

// MARK: - настройка подключения
struct LightSetupSheet: View {
    @ObservedObject var light: TuyaLight
    var dismiss: () -> Void

    var body: some View {
        ZStack {
            HomeBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    HStack {
                        Text("Подсветка").font(.system(size: 30, weight: .bold))
                        Spacer()
                        Button(action: dismiss) {
                            Image(systemName: "xmark.circle.fill").font(.system(size: 28))
                                .symbolRenderingMode(.hierarchical)
                        }
                    }

                    VStack(alignment: .leading, spacing: 12) {
                        field("IP-адрес подсветки", "192.168.1.50", $light.host)
                        field("Device ID", "bf12ab…", $light.devId)
                        field("Local Key (16 символов)", "a1b2c3d4e5f6g7h8", $light.localKey)
                        HStack {
                            Button("Проверить связь") { light.query() }
                                .buttonStyle(.borderedProminent).tint(homeOrange)
                            Text(light.status).font(.footnote).opacity(0.85)
                        }
                    }
                    .glassCard()

                    VStack(alignment: .leading, spacing: 8) {
                        Text("Где взять данные").font(.headline)
                        Text("1. В приложении Smart Life добавьте подсветку (индикатор должен быстро мигать).\n2. IP смотрите в списке клиентов роутера и лучше закрепите его за подсветкой.\n3. Device ID и Local Key: на iot.tuya.com создайте Cloud-проект, привяжите аккаунт Smart Life по QR (Devices → Link App Account), затем в API Explorer откройте «Get Device Details» или запустите `tinytuya wizard`.")
                            .font(.footnote).opacity(0.85)
                    }
                    .glassCard()

                    DisclosureGroup("Для опытных: номера DP и журнал") {
                        VStack(alignment: .leading, spacing: 10) {
                            field("DP включения", "20", $light.dpSwitch)
                            field("DP режима", "21", $light.dpMode)
                            field("DP цвета", "24", $light.dpColor)
                            Text(light.log.suffix(20).joined(separator: "\n"))
                                .font(.system(size: 11, design: .monospaced))
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .textSelection(.enabled)
                        }
                        .padding(.top, 8)
                    }
                    .tint(.white)
                    .glassCard()
                }
                .foregroundStyle(.white)
                .padding(20)
            }
        }
    }

    private func field(_ title: String, _ placeholder: String, _ text: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.caption).opacity(0.75)
            TextField(placeholder, text: text)
                .textFieldStyle(.roundedBorder)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
        }
    }
}
