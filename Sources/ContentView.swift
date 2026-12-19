import SwiftUI

private let homeOrange = Color(red: 1.0, green: 0.62, blue: 0.04)

enum HomeTab { case home, automation, overview }

struct ContentView: View {
    @StateObject private var ble = PlugBLE()
    @State private var tab: HomeTab = .home
    @State private var showPicker = false

    var body: some View {
        ZStack(alignment: .bottom) {
            HomeBackground()

            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    header
                    switch tab {
                    case .home: HomeTabView(ble: ble, showPicker: $showPicker)
                    case .automation: AutomationTabView(ble: ble)
                    case .overview: OverviewTabView(ble: ble)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 8)
                .padding(.bottom, 120)
            }

            TabBar(tab: $tab)
        }
        .sheet(isPresented: $showPicker) { PickerSheet(ble: ble, isPresented: $showPicker) }
        .onOpenURL { ble.handle($0) }
    }

    private var title: String {
        switch tab {
        case .home: return "Мой дом"
        case .automation: return "Автоматизация"
        case .overview: return "Обзор"
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Spacer()
                if tab == .home {
                    HStack(spacing: 0) {
                        Button { showPicker = true } label: {
                            Image(systemName: "plus").font(.system(size: 20, weight: .medium))
                                .frame(width: 56, height: 46)
                        }
                        Menu {
                            Button("Искать заново") { showPicker = true }
                            Button("Забыть розетку", role: .destructive) { ble.forget() }
                        } label: {
                            Image(systemName: "ellipsis").font(.system(size: 20, weight: .medium))
                                .frame(width: 56, height: 46)
                        }
                    }
                    .foregroundStyle(.white)
                    .background(.ultraThinMaterial, in: Capsule())
                    .background(Capsule().fill(Color.black.opacity(0.18)))
                } else {
                    Color.clear.frame(height: 46)
                }
            }
            Text(title)
                .font(.system(size: 36, weight: .bold))
                .foregroundStyle(.white)
        }
    }
}

// MARK: - фон
struct HomeBackground: View {
    var body: some View {
        ZStack {
            LinearGradient(stops: [
                .init(color: Color(red: 0.44, green: 0.58, blue: 0.80), location: 0.0),
                .init(color: Color(red: 0.68, green: 0.75, blue: 0.85), location: 0.25),
                .init(color: Color(red: 0.84, green: 0.82, blue: 0.80), location: 0.45),
                .init(color: Color(red: 0.62, green: 0.52, blue: 0.32), location: 0.62),
                .init(color: Color(red: 0.45, green: 0.40, blue: 0.24), location: 0.76),
                .init(color: Color(red: 0.82, green: 0.62, blue: 0.34), location: 1.0)
            ], startPoint: .top, endPoint: .bottom)
            Circle().fill(Color.white.opacity(0.6)).frame(width: 330)
                .blur(radius: 70).offset(x: 120, y: 40)
        }
        .ignoresSafeArea()
    }
}

// MARK: - нижнее меню
struct TabBar: View {
    @Binding var tab: HomeTab

    var body: some View {
        HStack(spacing: 4) {
            item(.home, "house.fill", "Дом")
            item(.automation, "checkmark.circle.fill", "Автоматизация")
            item(.overview, "star.fill", "Обзор")
        }
        .padding(6)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 36, style: .continuous))
        .background(RoundedRectangle(cornerRadius: 36, style: .continuous).fill(Color.black.opacity(0.25)))
        .padding(.horizontal, 16)
        .padding(.bottom, 6)
    }

    private func item(_ t: HomeTab, _ icon: String, _ label: String) -> some View {
        let selected = tab == t
        return Button { tab = t } label: {
            VStack(spacing: 4) {
                Image(systemName: icon).font(.system(size: 24))
                Text(label).font(.system(size: 12, weight: .medium)).lineLimit(1).minimumScaleFactor(0.7)
            }
            .foregroundStyle(selected ? homeOrange : Color.white)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)
            .background(
                RoundedRectangle(cornerRadius: 30, style: .continuous)
                    .fill(selected ? Color(red: 0.32, green: 0.18, blue: 0.06).opacity(0.85) : Color.clear)
            )
        }
    }
}

// MARK: - вкладка «Дом»
struct HomeTabView: View {
    @ObservedObject var ble: PlugBLE
    @Binding var showPicker: Bool

    var body: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 14), GridItem(.flexible(), spacing: 14)], spacing: 14) {
            if ble.hasSaved { PlugTile(ble: ble) }
            AddTile { showPicker = true }
        }
    }
}

struct PlugTile: View {
    @ObservedObject var ble: PlugBLE
    private var on: Bool { ble.isOn == true }

    private var statusText: String {
        if !ble.connected { return "Нет связи" }
        if !ble.ready { return "Подключение…" }
        switch ble.isOn {
        case .some(true): return "Вкл"
        case .some(false): return "Выкл"
        case .none: return "Готова"
        }
    }

    var body: some View {
        Button { ble.toggle() } label: {
            VStack(alignment: .leading) {
                ZStack {
                    Circle().fill(on ? homeOrange.opacity(0.18) : Color.white.opacity(0.2))
                        .frame(width: 44, height: 44)
                    Image(systemName: "powerplug.fill")
                        .font(.system(size: 20))
                        .foregroundStyle(on ? homeOrange : Color.white)
                }
                Spacer()
                Text("Розетка").font(.system(size: 16, weight: .semibold))
                Text(statusText).font(.system(size: 14))
                    .opacity(0.7)
            }
            .foregroundStyle(on ? Color.black.opacity(0.85) : Color.white)
            .padding(14)
            .frame(maxWidth: .infinity, minHeight: 150, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 28, style: .continuous)
                    .fill(on ? Color.white.opacity(0.92) : Color.black.opacity(0.22))
            )
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
        }
        .buttonStyle(.plain)
        .disabled(!ble.connected)
        .opacity(ble.connected ? 1 : 0.65)
        .contextMenu {
            Button("Включить") { ble.setPower(true) }
            Button("Выключить") { ble.setPower(false) }
            Button("Забыть розетку", role: .destructive) { ble.forget() }
        }
    }
}

struct AddTile: View {
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading) {
                ZStack {
                    Circle().fill(Color.black.opacity(0.25)).frame(width: 44, height: 44)
                    Image(systemName: "plus").font(.system(size: 22, weight: .regular))
                }
                Spacer()
                Text("Добавить аксессуар").font(.system(size: 16, weight: .semibold))
                    .multilineTextAlignment(.leading)
            }
            .foregroundStyle(.white)
            .padding(14)
            .frame(maxWidth: .infinity, minHeight: 150, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 28, style: .continuous).fill(Color.black.opacity(0.22))
            )
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}

// MARK: - вкладка «Автоматизация»
struct AutomationTabView: View {
    @ObservedObject var ble: PlugBLE

    var body: some View {
        VStack(spacing: 14) {
            timerCard
            scheduleCard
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
                            .buttonStyle(.bordered).tint(homeOrange).frame(maxWidth: .infinity)
                    }
                }
                .disabled(!ble.connected)
            }
            Text("Работает, пока приложение запущено (в том числе свёрнуто) и розетка на связи.")
                .font(.caption).opacity(0.7)
        }
        .glassCard()
    }

    private var scheduleCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("Расписание (каждый день)", systemImage: "calendar.badge.clock").font(.headline)
            Toggle(isOn: $ble.schedOnEnabled) {
                HStack {
                    Text("Включать в")
                    DatePicker("", selection: timeBinding($ble.schedOnMinutes), displayedComponents: .hourAndMinute).labelsHidden()
                }
            }.tint(homeOrange)
            Toggle(isOn: $ble.schedOffEnabled) {
                HStack {
                    Text("Выключать в")
                    DatePicker("", selection: timeBinding($ble.schedOffMinutes), displayedComponents: .hourAndMinute).labelsHidden()
                }
            }.tint(homeOrange)
            Text("Срабатывает, пока приложение запущено. Закрытое iOS не запускает.")
                .font(.caption).opacity(0.7)
        }
        .glassCard()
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

// MARK: - вкладка «Обзор»
struct OverviewTabView: View {
    @ObservedObject var ble: PlugBLE

    var body: some View {
        VStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 8) {
                Label("Команды iOS и Siri", systemImage: "wand.and.stars").font(.headline)
                Text("В приложении «Команды» создайте команду с действием «Открыть URL» и одной из ссылок. Её можно повесить на Siri, кнопку действия, Back Tap или иконку на экране.")
                    .font(.footnote).opacity(0.8)
                ForEach(["skyplug://on", "skyplug://off", "skyplug://toggle"], id: \.self) { u in
                    Text(u).font(.system(.footnote, design: .monospaced)).textSelection(.enabled)
                }
            }
            .glassCard()

            VStack(alignment: .leading, spacing: 10) {
                Label("Состояние", systemImage: "antenna.radiowaves.left.and.right").font(.headline)
                Text(ble.status).font(.footnote).opacity(0.8)
                HStack {
                    Button("Авторизоваться") { ble.authorize() }
                    Button("Статус") { ble.requestStatus() }
                }
                .buttonStyle(.bordered).tint(homeOrange).disabled(!ble.connected)
            }
            .glassCard()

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
                }
                .padding(.top, 8)
            }
            .tint(.white)
            .glassCard()
        }
    }
}

// MARK: - выбор розетки
struct PickerSheet: View {
    @ObservedObject var ble: PlugBLE
    @Binding var isPresented: Bool

    var body: some View {
        ZStack {
            HomeBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    HStack {
                        Text("Добавить аксессуар").font(.system(size: 28, weight: .bold))
                        Spacer()
                        Button { isPresented = false } label: {
                            Image(systemName: "xmark.circle.fill").font(.system(size: 28))
                                .symbolRenderingMode(.hierarchical)
                        }
                    }
                    Text("Воткните розетку в сеть и подойдите к ней. Если она была привязана к другому телефону, зажмите кнопку на корпусе, пока не замигает индикатор.")
                        .font(.footnote).opacity(0.85)

                    VStack(spacing: 0) {
                        if ble.found.isEmpty {
                            HStack(spacing: 10) {
                                ProgressView().tint(.white)
                                Text("Поиск устройств…").opacity(0.8)
                                Spacer()
                            }.padding(16)
                        }
                        ForEach(ble.found) { d in
                            Button {
                                ble.select(d)
                                isPresented = false
                            } label: {
                                HStack {
                                    Image(systemName: "powerplug.fill").foregroundStyle(homeOrange)
                                    Text(d.name)
                                    Spacer()
                                    Text("\(d.rssi) dBm").font(.caption).opacity(0.7)
                                }
                                .padding(16)
                            }
                            .buttonStyle(.plain)
                            Divider().opacity(0.3)
                        }
                    }
                    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
                    .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(Color.black.opacity(0.2)))
                }
                .foregroundStyle(.white)
                .padding(20)
            }
        }
        .onAppear { ble.rescan() }
        .onDisappear { ble.stopScan() }
    }
}

extension View {
    func glassCard() -> some View {
        self
            .foregroundStyle(.white)
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
            .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(Color.black.opacity(0.2)))
    }
}
