import SwiftUI

private let accent = Color(red: 0.20, green: 0.90, blue: 0.50)

struct ContentView: View {
    @StateObject private var ble = PlugBLE()

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [Color(red: 0.03, green: 0.04, blue: 0.06), Color(red: 0.02, green: 0.13, blue: 0.09)],
                startPoint: .top, endPoint: .bottom
            ).ignoresSafeArea()

            if ble.hasSaved { ControlView(ble: ble) } else { PickerView(ble: ble) }
        }
        .onOpenURL { ble.handle($0) }
    }
}

// MARK: - выбор розетки
struct PickerView: View {
    @ObservedObject var ble: PlugBLE

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("SkyPlug").font(.system(size: 34, weight: .bold))
                Text("Воткните розетку в сеть и подойдите к ней. Если она была привязана к другому телефону, зажмите кнопку на корпусе, пока не замигает индикатор.")
                    .font(.footnote).foregroundStyle(.secondary)

                VStack(spacing: 0) {
                    if ble.found.isEmpty {
                        HStack(spacing: 10) {
                            ProgressView()
                            Text(ble.status).foregroundStyle(.secondary)
                            Spacer()
                        }.padding()
                    }
                    ForEach(ble.found) { d in
                        Button { ble.select(d) } label: {
                            HStack {
                                Image(systemName: "powerplug.fill").foregroundStyle(accent)
                                Text(d.name)
                                Spacer()
                                Text("\(d.rssi) dBm").font(.caption).foregroundStyle(.secondary)
                            }.padding()
                        }
                        Divider().opacity(0.3)
                    }
                }
                .card()

                Button("Искать заново") { ble.rescan() }
                    .buttonStyle(.bordered).tint(accent)
            }
            .padding(20)
        }
    }
}

// MARK: - управление
struct ControlView: View {
    @ObservedObject var ble: PlugBLE

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                header
                powerButton
                timerCard
                scheduleCard
                shortcutsCard
                debugCard
            }
            .padding(20)
        }
    }

    private var header: some View {
        HStack {
            Text("SkyPlug").font(.system(size: 34, weight: .bold))
            Spacer()
            HStack(spacing: 6) {
                Circle().fill(ble.ready ? accent : (ble.connected ? .orange : .red)).frame(width: 9, height: 9)
                Text(ble.ready ? "На связи" : (ble.connected ? "Авторизация" : "Нет связи"))
                    .font(.footnote).foregroundStyle(.secondary)
            }
            .padding(.horizontal, 12).padding(.vertical, 7)
            .background(.ultraThinMaterial, in: Capsule())
        }
    }

    private var powerButton: some View {
        VStack(spacing: 14) {
            Button { ble.toggle() } label: {
                ZStack {
                    Circle()
                        .fill(ble.isOn == true
                              ? LinearGradient(colors: [accent, Color(red: 0.05, green: 0.6, blue: 0.3)], startPoint: .top, endPoint: .bottom)
                              : LinearGradient(colors: [Color(white: 0.22), Color(white: 0.12)], startPoint: .top, endPoint: .bottom))
                        .frame(width: 190, height: 190)
                        .shadow(color: ble.isOn == true ? accent.opacity(0.55) : .clear, radius: 30)
                    Image(systemName: "power")
                        .font(.system(size: 74, weight: .medium))
                        .foregroundStyle(ble.isOn == true ? Color.black.opacity(0.75) : Color.white.opacity(0.85))
                }
            }
            .disabled(!ble.connected)
            .padding(.top, 8)

            HStack(spacing: 12) {
                Button { ble.setPower(true) } label: { Label("Вкл", systemImage: "bolt.fill").frame(maxWidth: .infinity) }
                Button { ble.setPower(false) } label: { Label("Выкл", systemImage: "bolt.slash.fill").frame(maxWidth: .infinity) }
            }
            .buttonStyle(.bordered).tint(accent).disabled(!ble.connected)

            Text(ble.status)
                .font(.footnote).foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
    }

    private var timerCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("Включить на время", systemImage: "timer").font(.headline)
            if let end = ble.timerEnd {
                TimelineView(.periodic(from: .now, by: 1)) { ctx in
                    let left = max(0, Int(end.timeIntervalSince(ctx.date)))
                    HStack {
                        Text(String(format: "Выключится через %02d:%02d:%02d", left / 3600, (left % 3600) / 60, left % 60))
                            .monospacedDigit()
                        Spacer()
                        Button("Отмена") { ble.cancelTimer() }.tint(.red)
                    }
                }
            } else {
                HStack(spacing: 8) {
                    ForEach([(15, "15 мин"), (30, "30 мин"), (60, "1 час"), (120, "2 часа")], id: \.0) { m, t in
                        Button(t) { ble.startTimer(minutes: m) }
                            .buttonStyle(.bordered).tint(accent).frame(maxWidth: .infinity)
                    }
                }
                .disabled(!ble.connected)
            }
            Text("Таймер работает, пока приложение открыто или свёрнуто и розетка на связи.")
                .font(.caption2).foregroundStyle(.secondary)
        }
        .padding(16).card()
    }

    private var scheduleCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("Расписание (каждый день)", systemImage: "calendar.badge.clock").font(.headline)
            Toggle(isOn: $ble.schedOnEnabled) {
                HStack {
                    Text("Включать в")
                    DatePicker("", selection: timeBinding($ble.schedOnMinutes), displayedComponents: .hourAndMinute).labelsHidden()
                }
            }.tint(accent)
            Toggle(isOn: $ble.schedOffEnabled) {
                HStack {
                    Text("Выключать в")
                    DatePicker("", selection: timeBinding($ble.schedOffMinutes), displayedComponents: .hourAndMinute).labelsHidden()
                }
            }.tint(accent)
            Text("Расписание срабатывает, пока приложение запущено. Закрытое iOS не запускает.")
                .font(.caption2).foregroundStyle(.secondary)
        }
        .padding(16).card()
    }

    private var shortcutsCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Команды iOS и Siri", systemImage: "wand.and.stars").font(.headline)
            Text("В приложении «Команды» создайте команду с действием «Открыть URL» и одной из ссылок. Её можно повесить на Siri, кнопку действия, Back Tap или иконку на экране.")
                .font(.footnote).foregroundStyle(.secondary)
            ForEach(["skyplug://on", "skyplug://off", "skyplug://toggle"], id: \.self) { u in
                Text(u).font(.system(.footnote, design: .monospaced)).textSelection(.enabled)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16).card()
    }

    private var debugCard: some View {
        DisclosureGroup("Отладка") {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Button("Авторизоваться") { ble.authorize() }
                    Button("Статус") { ble.requestStatus() }
                }
                .buttonStyle(.bordered).tint(accent).disabled(!ble.connected)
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
        .padding(16).card()
    }

    private func timeBinding(_ minutes: Binding<Int>) -> Binding<Date> {
        Binding(
            get: {
                Calendar.current.date(bySettingHour: minutes.wrappedValue / 60,
                                      minute: minutes.wrappedValue % 60, second: 0, of: Date()) ?? Date()
            },
            set: {
                let c = Calendar.current.dateComponents([.hour, .minute], from: $0)
                minutes.wrappedValue = (c.hour ?? 0) * 60 + (c.minute ?? 0)
            }
        )
    }
}

extension View {
    func card() -> some View {
        self.background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }
}
