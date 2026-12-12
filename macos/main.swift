import AppKit

let mint = NSColor(srgbRed: 0.32, green: 0.90, blue: 0.78, alpha: 1)
let violet = NSColor(srgbRed: 0.70, green: 0.63, blue: 1, alpha: 1)
let muted = NSColor(srgbRed: 0.66, green: 0.73, blue: 0.82, alpha: 1)

final class PanelView: NSView {
    let meter = Meter()
    var expanded = false
    var pinned = true
    var startMouse = NSPoint.zero
    var original = NSPoint.zero
    var dragged = false
    override var isFlipped: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) {
        startMouse = NSEvent.mouseLocation
        original = window?.frame.origin ?? .zero
        dragged = false
    }
    override func mouseDragged(with event: NSEvent) {
        let p = NSEvent.mouseLocation
        let dx = p.x - startMouse.x, dy = p.y - startMouse.y
        if abs(dx) + abs(dy) > 4 { dragged = true }
        if dragged { window?.setFrameOrigin(NSPoint(x: original.x + dx, y: original.y + dy)) }
    }
    override func mouseUp(with event: NSEvent) {
        if !dragged { toggle() } else { clampFrame() }
    }
    override func rightMouseDown(with event: NSEvent) {
        NSMenu.popUpContextMenu(makeMenu(), with: event, for: self)
    }
    func clampFrame() {
        guard let w = window, let area = (w.screen ?? NSScreen.main)?.visibleFrame else { return }
        let x = max(area.minX, min(w.frame.minX, area.maxX - w.frame.width))
        let y = max(area.minY, min(w.frame.minY, area.maxY - w.frame.height))
        w.setFrameOrigin(NSPoint(x: x, y: y))
    }
    func sample() {
        meter.update(readCounters(), at: ProcessInfo.processInfo.systemUptime)
        needsDisplay = true
    }
    @objc func toggle() {
        guard let w = window else { return }
        expanded.toggle()
        let size = expanded ? NSSize(width: 314, height: 246) : NSSize(width: 254, height: 42)
        w.setFrame(NSRect(x: w.frame.maxX - size.width, y: w.frame.minY, width: size.width, height: size.height), display: true)
        clampFrame()
        needsDisplay = true
    }
    @objc func selectAdapter(_ sender: NSMenuItem) {
        let id = sender.representedObject as? String ?? ""
        if meter.selected != id { meter.selected = id; resetTotals() }
    }
    @objc func resetTotals() { meter.reset(); sample() }
    @objc func toggleBits() { meter.bits.toggle(); needsDisplay = true }
    @objc func togglePin() { pinned.toggle(); window?.level = pinned ? .floating : .normal }
    @objc func restorePanel() {
        guard let w = window, let a = NSScreen.main?.visibleFrame else { return }
        w.setFrameOrigin(NSPoint(x: a.maxX - w.frame.width - 16, y: a.minY + 16))
        w.orderFrontRegardless()
    }
    @objc func quit() { NSApplication.shared.terminate(nil) }
    func makeMenu() -> NSMenu {
        let menu = NSMenu()
        func item(_ title: String, _ action: Selector, _ checked: Bool = false) -> NSMenuItem {
            let entry = NSMenuItem(title: title, action: action, keyEquivalent: "")
            entry.target = self
            entry.state = checked ? .on : .off
            return entry
        }
        menu.addItem(item(expanded ? "收起详情" : "展开详情", #selector(toggle)))
        let options = NSMenu()
        for id in [""] + meter.interfaces {
            let entry = item(id.isEmpty ? "自动 · en 系列接口" : id, #selector(selectAdapter(_:)), id == meter.selected)
            entry.representedObject = id
            options.addItem(entry)
        }
        let parent = NSMenuItem(title: "选择网卡", action: nil, keyEquivalent: "")
        parent.submenu = options
        menu.addItem(parent)
        menu.addItem(item("以比特显示速率 (Mbps)", #selector(toggleBits), meter.bits))
        menu.addItem(item("窗口置顶", #selector(togglePin), pinned))
        menu.addItem(item("移回右下角", #selector(restorePanel)))
        menu.addItem(.separator())
        menu.addItem(item("清零本次统计", #selector(resetTotals)))
        menu.addItem(item("退出 NetFloat", #selector(quit)))
        return menu
    }
    override func draw(_ dirtyRect: NSRect) {
        let box = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: 14, yRadius: 14)
        NSColor(srgbRed: 0.08, green: 0.12, blue: 0.17, alpha: 0.98).setFill()
        box.fill()
        muted.withAlphaComponent(0.32).setStroke()
        box.stroke()
        func label(_ text: String, _ x: CGFloat, _ y: CGFloat, _ size: CGFloat, _ color: NSColor) {
            (text as NSString).draw(at: NSPoint(x: x, y: y), withAttributes: [
                .font: NSFont.monospacedDigitSystemFont(ofSize: size, weight: .medium), .foregroundColor: color])
        }
        let rates = meter.rates.map { meter.ready ? meter.format($0) : (meter.previous.isEmpty ? "离线" : "···") }
        if !expanded {
            label("↓", 12, 9, 18, mint); label(rates[0], 32, 12, 13, .white)
            label("↑", 125, 9, 18, violet); label(rates[1], 145, 12, 13, .white)
            label("⌃", 232, 13, 14, muted)
            return
        }
        label("●", 18, 15, 12, meter.previous.isEmpty ? .orange : mint)
        label(meter.label, 35, 12, 14, .white)
        label("⌄", 282, 9, 18, muted)
        let colors = [mint, violet]
        let peak = max(meter.history.flatMap { $0 }.max() ?? 0, 1)
        for y in [102, 137, 172] {
            muted.withAlphaComponent(0.15).setFill()
            NSRect(x: 18, y: CGFloat(y), width: 278, height: 1).fill()
        }
        for i in 0...1 {
            let x = CGFloat(18 + 145 * i)
            label(i == 0 ? "↓  下载" : "↑  上传", x, 42, 13, colors[i])
            label(rates[i], x, 62, 20, .white)
            let path = NSBezierPath()
            for (index, record) in meter.history.enumerated() {
                let px = 18.0 + 278.0 * Double(60 - meter.history.count + index) / 59.0
                let point = NSPoint(x: px, y: 172.0 - 68.0 * record[i] / peak)
                if index == 0 { path.move(to: point) } else { path.line(to: point) }
            }
            colors[i].setStroke()
            path.lineWidth = 1.8; path.lineJoinStyle = .round; path.stroke()
        }
        label("最近 \(meter.history.count) 秒", 18, 178, 11, muted)
        label("现在", 272, 178, 11, muted)
        let sec = Int((meter.last ?? 0) - (meter.start ?? 0))
        label(String(format: "本次 %02d:%02d:%02d", sec/3600, (sec/60)%60, sec%60), 18, 212, 11, muted)
        label("↓ " + meter.format(meter.totals[0], rate: false), 120, 211, 12, mint)
        label("↑ " + meter.format(meter.totals[1], rate: false), 212, 211, 12, violet)
    }
}

final class Controller: NSObject, NSApplicationDelegate, NSMenuDelegate {
    var panel: NSPanel!
    var widget: PanelView!
    var status: NSStatusItem!
    var timer: Timer?
    func menuNeedsUpdate(_ menu: NSMenu) {
        let fresh = widget.makeMenu()
        menu.removeAllItems()
        for entry in fresh.items { fresh.removeItem(entry); menu.addItem(entry) }
    }
    func applicationDidFinishLaunching(_ notification: Notification) {
        panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 254, height: 42),
                        styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.hidesOnDeactivate = false
        panel.isOpaque = false; panel.backgroundColor = .clear
        panel.hasShadow = true; panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        widget = PanelView(frame: NSRect(origin: .zero, size: panel.frame.size))
        widget.autoresizingMask = [.width, .height]
        widget.toolTip = "单击展开或收起，拖动移位，右键设置"
        panel.contentView = widget
        widget.restorePanel(); widget.sample()
        status = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        status.button?.image = NSImage(systemSymbolName: "arrow.up.arrow.down", accessibilityDescription: "NetFloat")
        let menu = NSMenu(); menu.delegate = self; status.menu = menu
        let tick = Timer(timeInterval: 1, repeats: true) { [weak self] _ in self?.widget.sample() }
        RunLoop.main.add(tick, forMode: .common); timer = tick
        if CommandLine.arguments.contains("--ui-check") {
            widget.toggle(); widget.display(); widget.toggle(); widget.display()
            precondition(widget.makeMenu().items.count >= 7)
            print("PASS: launch, menu and both panel layouts")
            DispatchQueue.main.async { NSApp.terminate(nil) }
        }
    }
}

if CommandLine.arguments.contains("--check") {
    selfTest()
} else {
    let app = NSApplication.shared
    let controller = Controller()
    app.setActivationPolicy(.accessory)
    app.delegate = controller
    withExtendedLifetime(controller) { app.run() }
}
