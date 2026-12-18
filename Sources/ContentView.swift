import SwiftUI

struct ContentView: View {
    @StateObject private var ble = PlugBLE()

    var body: some View {
        NavigationStack {
            Group {
                if ble.hasSaved { controlView } else { pickerView }
            }
            .navigationTitle("SkyPlug")
        }
    }

    // Выбор устройства
    private var pickerView: some View {
        List {
            Section {
                Text("Воткните розетку в сеть и подойдите к ней. Если она раньше была привязана к другому телефону — зажмите кнопку на корпусе, пока не замигает индикатор.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            Section("Найденные устройства") {
                if ble.found.isEmpty {
                    HStack { ProgressView(); Text(ble.status).foregroundStyle(.secondary) }
                }
                ForEach(ble.found) { d in
                    Button { ble.select(d) } label: {
                        HStack {
                            Text(d.name)
                            Spacer()
                            Text("\(d.rssi) dBm").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
            }
            Section {
                Button("Искать заново") { ble.rescan() }
            }
        }
    }

    // Управление
    private var controlView: some View {
        ScrollView {
            VStack(spacing: 24) {
                Button { ble.toggle() } label: {
                    ZStack {
                        Circle()
                            .fill(ble.isOn == true ? Color.green : Color(white: 0.2))
                            .frame(width: 180, height: 180)
                            .shadow(color: ble.isOn == true ? .green.opacity(0.6) : .clear, radius: 24)
                        Image(systemName: "power")
                            .font(.system(size: 70, weight: .medium))
                            .foregroundStyle(.white)
                    }
                }
                .disabled(!ble.connected)
                .padding(.top, 30)

                Text(ble.status)
                    .font(.footnote).foregroundStyle(.secondary)
                    .multilineTextAlignment(.center).padding(.horizontal)

                HStack(spacing: 12) {
                    Button("Включить") { ble.setPower(true) }
                    Button("Выключить") { ble.setPower(false) }
                }
                .buttonStyle(.bordered).disabled(!ble.connected)

                HStack(spacing: 12) {
                    Button("Авторизоваться") { ble.authorize() }
                    Button("Статус") { ble.requestStatus() }
                }
                .buttonStyle(.bordered).disabled(!ble.connected)

                DisclosureGroup("Отладка") {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text("Код ВКЛ (hex)"); Spacer()
                            TextField("03", text: $ble.onHex)
                                .textFieldStyle(.roundedBorder).frame(width: 90)
                                .textInputAutocapitalization(.characters).autocorrectionDisabled()
                        }
                        HStack {
                            Text("Код ВЫКЛ (hex)"); Spacer()
                            TextField("04", text: $ble.offHex)
                                .textFieldStyle(.roundedBorder).frame(width: 90)
                                .textInputAutocapitalization(.characters).autocorrectionDisabled()
                        }
                        Text(ble.log.suffix(30).joined(separator: "\n"))
                            .font(.system(size: 11, design: .monospaced))
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .textSelection(.enabled)
                        Button("Забыть розетку", role: .destructive) { ble.forget() }
                    }
                    .padding(.top, 8)
                }
                .padding(.horizontal)
            }
        }
    }
}
