import AppKit
import SwiftUI
import CoreGraphics

final class FocusStore: ObservableObject {
    @Published var state: FocusState
    @Published var now = Date()
    private let defaults: UserDefaults
    private let key = "FocusState.v1"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.state = defaults.data(forKey: key).flatMap { try? JSONDecoder().decode(FocusState.self, from: $0) } ?? FocusState()
        refresh()
    }
    func save() {
        if let data = try? JSONEncoder().encode(state) { defaults.set(data, forKey: key) }
    }
    func refresh() {
        let today = Date()
        if state.tick(today) { save(); NSSound(named: "Glass")?.play() }
        now = today
    }
    func toggle() { refresh(); state.toggle(now); save() }
    func stop() { refresh(); state.stop(now); save() }
    @discardableResult
    func edit(_ entry: FocusState.Entry, seconds: Double) -> Bool {
        guard state.editEntry(entry, seconds: seconds) else { return false }
        save()
        return true
    }
    func remove(_ entry: FocusState.Entry) { state.removeEntry(entry); save() }
    func pick(_ mode: Mode) { state.select(mode); save() }

    var days: [(date: Date, seconds: Double)] {
        let calendar = Calendar.current
        return (0...6).reversed().compactMap { offset in
            guard let date = calendar.date(byAdding: .day, value: -offset, to: now),
                  let interval = calendar.dateInterval(of: .day, for: date)
            else { return nil }
            return (interval.start, state.work(in: interval, at: now))
        }
    }
    var today: Double { days.last?.seconds ?? 0 }
    var rounds: Int {
        let start = Calendar.current.startOfDay(for: now)
        return state.completed.filter { $0 >= start && $0 <= now }.count
    }
}

private let slate = Color(red: 0.075, green: 0.088, blue: 0.113)
private let muted = Color(red: 0.66, green: 0.71, blue: 0.77)
private let mint = Color(red: 0.64, green: 0.94, blue: 0.74)

func duration(_ number: Double) -> String {
    let mins = Int(max(0, number) / 60)
    if mins >= 60 { return "\(mins / 60) h \(mins % 60) min" }
    if mins == 0 && number > 0 { return "\(Int(number)) s" }
    return "\(mins) min"
}

enum WidgetTab: String, CaseIterable {
    case stopwatch, focus, dashboard
    var title: String {
        switch self { case .stopwatch: return "Stopwatch"; case .focus: return "Pomodoro"; case .dashboard: return "Dashboard" }
    }
}

struct TomatoIcon: View {
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 4.5).frame(width: 12, height: 9).offset(y: 2)
            Path { p in
                p.move(to: CGPoint(x: 4, y: 1.5))
                p.addLine(to: CGPoint(x: 7, y: 3.5))
                p.addLine(to: CGPoint(x: 10, y: 1.5))
                p.move(to: CGPoint(x: 7, y: 1))
                p.addLine(to: CGPoint(x: 7, y: 3.5))
            }.stroke(style: StrokeStyle(lineWidth: 1.2, lineCap: .round, lineJoin: .round))
        }.frame(width: 14, height: 14)
    }
}

struct WidgetView: View {
    @ObservedObject var s: FocusStore
    @State private var selected: WidgetTab?
    private let enableDragging: Bool
    private let openHistory: () -> Void
    init(s: FocusStore, initialTab: WidgetTab? = nil, enableDragging: Bool = true, openHistory: @escaping () -> Void = {}) {
        self.s = s
        self.enableDragging = enableDragging
        self.openHistory = openHistory
        _selected = State(initialValue: initialTab)
    }
    private var runningTab: WidgetTab { s.state.mode == .stopwatch ? .stopwatch : .focus }
    private var tab: WidgetTab { selected ?? runningTab }
    private var canControl: Bool { !s.state.active || tab == runningTab }
    var showsStop: Bool { s.state.active }
    private var dashboard: Bool { tab == .dashboard }

    var body: some View {
        VStack(spacing: 0) {
            header.frame(height: 32)
            Group { if dashboard { statsBody } else { timerBody } }.frame(width: 140, height: 77)
            Spacer(minLength: 0)
            Rectangle().fill(.white.opacity(0.09)).frame(height: 1)
            footer.frame(height: 23).padding(.top, 4)
        }
        .frame(width: 140, height: 140)
        .padding(12)
        .foregroundStyle(.white)
        .background(slate, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .strokeBorder(.white.opacity(0.12), lineWidth: 1).allowsHitTesting(false)
        }
        .preferredColorScheme(.dark)
    }

    private var header: some View {
        HStack(spacing: 4) {
            if !dashboard {
                let running = s.state.anchor != nil && canControl
                let breaking = canControl && s.state.next == .rest && tab == .focus
                let label = !canControl ? "Finish the other session first" : running ? "Pause" : breaking ? "Start break" : s.state.active ? "Resume" : "Start"
                Button {
                    if !s.state.active && tab != runningTab { s.pick(tab == .stopwatch ? .stopwatch : .focus) }
                    s.toggle()
                } label: {
                    Image(systemName: running ? "pause.fill" : breaking ? "cup.and.saucer.fill" : "play.fill")
                        .font(.system(size: 12, weight: .semibold)).foregroundStyle(slate)
                        .frame(width: 29, height: 29)
                        .background(mint.opacity(canControl ? 1 : 0.4), in: RoundedRectangle(cornerRadius: 9))
                        .contentShape(Rectangle())
                }.buttonStyle(.plain)
                    .disabled(!canControl)
                    .help(label).accessibilityLabel(label)
            }
            let label = showsStop ? "End session" : "History"
            Button {
                if showsStop { s.stop() } else { openHistory() }
            } label: {
                Image(systemName: showsStop ? "stop.fill" : "clock.arrow.circlepath")
                    .font(.system(size: showsStop ? 8 : 12, weight: .semibold))
                    .foregroundStyle(showsStop ? Color.white : muted)
                    .frame(width: 23, height: 24).background(.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 7))
                    .contentShape(Rectangle())
            }.buttonStyle(.plain)
                .help(label).accessibilityLabel(label)
            Spacer(minLength: 0)
            HStack(spacing: 3) {
                ForEach(WidgetTab.allCases, id: \.self) { item in
                    Button {
                        selected = item
                        if !s.state.active && item != .dashboard && item != runningTab { s.pick(item == .stopwatch ? .stopwatch : .focus) }
                    } label: {
                        Group {
                            switch item {
                            case .stopwatch: Image(systemName: "stopwatch")
                            case .focus: TomatoIcon()
                            case .dashboard: Image(systemName: "chart.bar.xaxis")
                            }
                        }.font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(tab == item ? mint : muted)
                            .frame(width: 23, height: 26)
                            .background(tab == item ? mint.opacity(0.12) : .white.opacity(0.045), in: RoundedRectangle(cornerRadius: 7))
                            .contentShape(Rectangle())
                    }.buttonStyle(.plain).help(item.title).accessibilityLabel(item.title)
                        .accessibilityAddTraits(tab == item ? .isSelected : [])
                }
            }
        }
    }

    private var timerBody: some View {
        let sameTimer = tab == runningTab
        let elapsed = sameTimer ? s.state.elapsed(at: s.now) : 0
        let countDown = sameTimer ? s.state.mode.seconds : (tab == .focus ? Mode.focus.seconds : nil)
        let shown = countDown.map { Int(ceil(max(0,$0 - elapsed))) } ?? Int(elapsed)
        return VStack(spacing: 3) {
            Text(shown >= 3600 ? String(format: "%d:%02d:%02d", shown/3600, shown/60%60, shown%60) : String(format: "%02d:%02d", shown / 60, shown % 60))
                .font(.system(size: 37, weight: .semibold, design: .rounded)).monospacedDigit()
                .lineLimit(1).minimumScaleFactor(0.60)
            if let countDown, sameTimer, s.state.active {
                Capsule().fill(.white.opacity(0.08)).overlay(alignment: .leading) {
                    Capsule().fill(mint).frame(width: 56 * min(1, elapsed / countDown))
                }.frame(width: 56, height: 2)
            }
        }.frame(maxWidth: .infinity, maxHeight: .infinity).overlay { if enableDragging { PanelDragHandle() } }
    }

    private var footer: some View {
        let value = dashboard ? dailyAverage(s.days.map(\.seconds)) : s.today
        return HStack(spacing: 5) {
            Text(dashboard ? "Average" : "Today").foregroundStyle(muted)
            Spacer(minLength: 2)
            Text(duration(value)).fontWeight(.semibold).monospacedDigit().lineLimit(1).minimumScaleFactor(0.75)
        }.font(.system(size: 12))
    }

    private var statsBody: some View {
        let values = s.days
        let peak = max(60, values.map(\.seconds).max() ?? 60)
        return VStack(alignment: .leading, spacing: 2) {
            Text(duration(values.reduce(0) { $0 + $1.seconds }))
                .font(.system(size: 19, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.7)
                .frame(maxWidth: .infinity, minHeight: 28, alignment: .leading).overlay { if enableDragging { PanelDragHandle() } }
            HStack(alignment: .bottom, spacing: 5) {
                ForEach(Array(values.enumerated()), id: \.offset) { pair in
                    VStack(spacing: 3) {
                        RoundedRectangle(cornerRadius: 3)
                            .fill(pair.offset == values.count - 1 ? mint : mint.opacity(0.39))
                            .frame(height: max(3, pair.element.seconds / peak * 28))
                        Text(pair.element.date.formatted(.dateTime.day())).font(.system(size: 9)).foregroundStyle(muted)
                    }.frame(maxWidth: .infinity)
                        .help(duration(pair.element.seconds))
                        .accessibilityLabel("\(pair.element.date.formatted(.dateTime.month(.abbreviated).day().locale(Locale(identifier: "en_US")))): \(duration(pair.element.seconds))")
                }
            }.frame(height: 45, alignment: .bottom)
        }
    }
}

struct HistoryView: View {
    @ObservedObject var s: FocusStore
    @State private var editID: Int?
    @State private var durationInput = ""
    @State private var error: String?
    @State private var deleteID: Int?

    static func time(_ seconds: Double) -> String {
        let n = Int(max(0, seconds).rounded(.down))
        return String(format: "%d:%02d:%02d", n / 3600, n / 60 % 60, n % 60)
    }

    static func parse(_ value: String) -> Double? {
        let fields = value.trimmingCharacters(in: .whitespacesAndNewlines).split(separator: ":", omittingEmptySubsequences: false)
        guard fields.count == 3, let h = Int(fields[0]), let m = Int(fields[1]), let sec = Int(fields[2]),
              (0...99999).contains(h), (0...59).contains(m), (0...59).contains(sec) else { return nil }
        let total = h * 3600 + m * 60 + sec
        return total > 0 ? Double(total) : nil
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("History").font(.title2.bold())
            if s.state.active {
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(s.state.mode == .rest ? "Break" : "Current session").fontWeight(.semibold)
                        Text(Self.time(s.state.elapsed(at: s.now)))
                            .monospacedDigit().foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button(s.state.mode == .rest ? "End break" : "Finish & edit") {
                        let count = s.state.history.count
                        s.stop()
                        if s.state.history.count > count, let entry = s.state.entries.first { beginEdit(entry) }
                    }
                }
            }
            if s.state.entries.isEmpty {
                Spacer()
                Text("No saved sessions").foregroundStyle(.secondary).frame(maxWidth: .infinity)
                Spacer()
            } else {
                List(s.state.entries) { e in
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 10) {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(e.from.formatted(.dateTime.month(.abbreviated).day().year().locale(Locale(identifier: "en_US"))))
                                Text(e.from.formatted(date: .omitted, time: .shortened))
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Text(Self.time(e.seconds)).monospacedDigit()
                            Button { beginEdit(e) } label: { Image(systemName: "pencil") }
                                .accessibilityLabel("Edit duration").help("Edit duration")
                            Button { deleteID = e.id } label: { Image(systemName: "trash") }
                                .accessibilityLabel("Delete session").help("Delete session")
                        }
                        if editID == e.id {
                            HStack {
                                TextField("H:MM:SS", text: $durationInput)
                                    .textFieldStyle(.roundedBorder).onSubmit { save(e) }
                                Button("Save") { save(e) }
                                Button("Cancel") { editID = nil; error = nil }
                            }
                            if let error { Text(error).font(.caption).foregroundStyle(.red) }
                        }
                    }.padding(.vertical, 4)
                }.listStyle(.plain)
            }
        }
        .padding(18).frame(width: 420, height: 390)
        .alert("Delete this session?", isPresented: Binding(get: { deleteID != nil },
            set: { if !$0 { deleteID = nil } })) {
                Button("Delete", role: .destructive) {
                    if let id = deleteID, let entry = s.state.entries.first(where: { $0.id == id }) {
                        s.remove(entry); editID = nil; error = nil
                    }
                    deleteID = nil
                }
                Button("Cancel", role: .cancel) { deleteID = nil }
            } message: { Text("Its time will be removed from your statistics.") }
    }

    private func beginEdit(_ entry: FocusState.Entry) {
        durationInput = Self.time(entry.seconds)
        error = nil
        editID = entry.id
    }

    private func save(_ entry: FocusState.Entry) {
        guard let seconds = Self.parse(durationInput) else {
            error = "Enter a duration like 0:25:00."
            return
        }
        if durationInput.trimmingCharacters(in: .whitespacesAndNewlines) == Self.time(entry.seconds) ||
            s.edit(entry, seconds: seconds) { editID = nil; error = nil }
        else { error = "Could not save this duration." }
    }
}

struct PanelDragHandle: NSViewRepresentable {
    func makeNSView(context: Context) -> DragHandleView { DragHandleView() }
    func updateNSView(_ nsView: DragHandleView, context: Context) {}
}

final class DragHandleView: NSView {
    private var start: (pointer: NSPoint, window: NSPoint)?
    override var mouseDownCanMoveWindow: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func resetCursorRects() { addCursorRect(bounds, cursor: .openHand) }

    override func mouseDown(with event: NSEvent) {
        guard let window else { return }
        start = (NSEvent.mouseLocation, window.frame.origin)
    }

    override func mouseDragged(with event: NSEvent) {
        guard let window, let start else { return }
        let current = NSEvent.mouseLocation
        let newOrigin = NSPoint(x: start.window.x + current.x - start.pointer.x,
                                y: start.window.y + current.y - start.pointer.y)
        window.setFrameOrigin(newOrigin)
    }

    override func mouseUp(with event: NSEvent) {
        if start != nil { window?.saveFrame(usingName: "FocusPetalPosition") }
        start = nil
    }
}

final class FirstHosting: NSHostingView<WidgetView> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

final class DesktopPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

}

final class FocusDelegate: NSObject, NSApplicationDelegate {
    private let s = FocusStore(defaults: CommandLine.arguments.contains("--history-smoke")
        ? UserDefaults(suiteName: "app.focuspetal.desktop.smoke." + UUID().uuidString)!
        : .standard)
    private var panel: DesktopPanel!
    private var item: NSStatusItem!
    private var timer: Timer?
    private var historyWindow: NSWindow?
    func applicationDidFinishLaunching(_ notification: Notification) {
        if CommandLine.arguments.contains("--history-smoke") {
            historySmoke()
            return
        }
        let size = NSSize(width: 164, height: 164)
        panel = DesktopPanel(contentRect: NSRect(origin: .zero, size: size),
                             styleMask: [.borderless, .nonactivatingPanel],
                             backing: .buffered, defer: false)
        panel.title = "Focus"
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.becomesKeyOnlyIfNeeded = true
        panel.hidesOnDeactivate = false
        panel.isFloatingPanel = false
        panel.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopIconWindow)) + 1)
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        let bounds = NSRect(origin: .zero, size: size)
        let container = NSView(frame: bounds)
        let hosting = FirstHosting(rootView: WidgetView(s: s, openHistory: { [weak self] in self?.showHistory() }))
        hosting.sizingOptions = []
        hosting.frame = bounds
        hosting.autoresizingMask = [.width, .height]
        container.addSubview(hosting)
        panel.contentView = container
        panel.minSize = size
        panel.maxSize = size
        let screen = NSScreen.main?.visibleFrame ?? NSRect(x: 0,y: 0,width: 1024,height: 768)
        let saved = panel.setFrameUsingName("FocusPetalPosition")
        let proposed = NSRect(origin: panel.frame.origin, size: size)
        let area = saved ? NSScreen.screens.first(where: { $0.visibleFrame.intersects(proposed) })?.visibleFrame : nil
        let placement = area ?? screen
        let origin = saved && area != nil
            ? NSPoint(x: min(max(proposed.minX, placement.minX + 4), placement.maxX - size.width - 4),
                      y: min(max(proposed.minY, placement.minY + 4), placement.maxY - size.height - 4))
            : NSPoint(x: screen.maxX - size.width - 31, y: screen.minY + 27)
        panel.setFrame(NSRect(origin: origin, size: size), display: false)
        panel.setFrameAutosaveName("FocusPetalPosition")
        panel.orderFrontRegardless()
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.button?.image = NSImage(systemSymbolName: "timer", accessibilityDescription: "Focus")
        let menu = NSMenu()
        for (title, action, key) in [
            ("Show / Hide Widget", #selector(switchPanel), ""),
            ("Start / Pause", #selector(toggle), ""),
            ("History", #selector(showHistory), ""),
            ("End session", #selector(stop), ""),
            ("Quit Focus", #selector(quit), "q")
        ] {
            let entry = NSMenuItem(title: title, action: action, keyEquivalent: key)
            entry.target = self
            menu.addItem(entry)
        }
        item.menu = menu
        let t = Timer(timeInterval: 1, repeats: true) { [weak self] _ in self?.s.refresh() }
        timer = t
        RunLoop.main.add(t, forMode: .common)
        if CommandLine.arguments.contains("--ui-smoke") {
            precondition(panel.isVisible && panel.frame.size == size)
            precondition(panel.level.rawValue < NSWindow.Level.normal.rawValue)
            hosting.layoutSubtreeIfNeeded()
            func dragHandles(in view: NSView) -> [DragHandleView] {
                (view as? DragHandleView).map { [$0] } ?? view.subviews.flatMap { dragHandles(in: $0) }
            }
            let handle = dragHandles(in: hosting).first
            precondition(handle != nil && handle!.bounds.width >= 130 && handle!.bounds.height >= 28)
            precondition(handle!.acceptsFirstMouse(for: nil))
            precondition(hosting.frame.size == size)
            precondition(panel.frame.size == size)
            let corners = hosting.convert(hosting.bounds, to: nil)
            precondition(corners == bounds)
            precondition(panel.contentRect(forFrameRect: panel.frame).size == size)
            if let screen = panel.screen { precondition(screen.visibleFrame.contains(panel.frame)) }
            for tab in WidgetTab.allCases {
                let renderer = ImageRenderer(content: WidgetView(s: s, initialTab: tab, enableDragging: false))
                renderer.scale = panel.backingScaleFactor
                guard let image = renderer.cgImage else { preconditionFailure("Unable to render widget") }
                precondition(image.width == Int(size.width * renderer.scale) && image.height == Int(size.height * renderer.scale))
                let bitmap = NSBitmapImageRep(cgImage: image)
                let file = "build/focus-\(tab.rawValue)-check.png"
                try! bitmap.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: file))
            }
            print("UI smoke: visible content 164 × 164 pt, no titlebar inset; full panel inside screen")
            NSApp.terminate(nil)
        }
    }
    @MainActor private func historySmoke() {
        let start = Date().addingTimeInterval(-6800)
        s.state.select(.stopwatch)
        precondition(!WidgetView(s: s).showsStop)
        s.state.toggle(start); s.refresh()
        precondition(WidgetView(s: s).showsStop)
        s.state.toggle(start.addingTimeInterval(6200))
        precondition(s.state.anchor == nil && WidgetView(s: s).showsStop)
        func render<V: View>(_ view: V, width: Int, height: Int) {
            let renderer = ImageRenderer(content: view)
            guard let image = renderer.cgImage else { preconditionFailure("Missing render") }
            precondition(image.width == width && image.height == height)
        }
        render(WidgetView(s: s, enableDragging: false), width: 164, height: 164)
        render(HistoryView(s: s), width: 420, height: 390)
        s.stop()
        precondition(!WidgetView(s: s).showsStop)
        render(WidgetView(s: s, enableDragging: false), width: 164, height: 164)
        guard let entry = s.state.entries.first else { preconditionFailure("Missing current session") }
        precondition(HistoryView.parse("0:14:30") == 870 && HistoryView.parse("0:70:30") == nil)
        precondition(s.edit(entry, seconds: 18_003) && s.state.entries.first?.seconds == 18_003)
        render(HistoryView(s: s), width: 420, height: 390)
        s.remove(s.state.entries[0])
        precondition(s.state.entries.isEmpty)
        print("PASS: widget shows Stop when running and paused, History when idle; edit and delete tested in isolated storage")
        NSApp.terminate(nil)
    }
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        panel.orderFrontRegardless(); return true
    }
    @objc func switchPanel() { if panel.isVisible { panel.orderOut(nil) } else { panel.orderFrontRegardless() } }
    @objc func toggle() { s.toggle() }
    @objc func stop() { s.stop() }
    @objc func showHistory() {
        if historyWindow == nil {
            let window = NSWindow(contentViewController: NSHostingController(rootView: HistoryView(s: s)))
            window.styleMask = [.titled, .closable, .miniaturizable]
            window.title = "Focus History"
            window.isReleasedWhenClosed = false
            window.setContentSize(NSSize(width: 420, height: 390))
            window.center()
            historyWindow = window
        }
        NSApp.activate(ignoringOtherApps: true)
        historyWindow?.makeKeyAndOrderFront(nil)
    }
    @objc func quit() { NSApp.terminate(nil) }
}

@main
struct FocusApp {
    static func main() {
        let app = NSApplication.shared
        let delegate = FocusDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        app.run()
        withExtendedLifetime(delegate) {}
    }
}

