import AppKit
import ApplicationServices
import NetChargeCore

/// Runs in the login session, independently of the privileged charging helper.
@MainActor
final class DockLockController: ObservableObject {
    @Published private(set) var displays: [DockDisplay] = []
    @Published private(set) var enabled: Bool
    @Published private(set) var targetID: String
    @Published private(set) var status = "程序坞锁定已关闭"
    @Published private(set) var needsAccessibility = false
    @Published private(set) var protecting = false

    private let defaults: UserDefaults
    private var eventTap: CFMachPort?
    private var eventSource: CFRunLoopSource?
    private var timer: Timer?
    private var observers: [(NotificationCenter, NSObjectProtocol)] = []

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        enabled = defaults.bool(forKey: "dockLock.enabled")
        targetID = defaults.string(forKey: "dockLock.displayUUID") ?? ""
        observe(NSApplication.didChangeScreenParametersNotification, in: .default)
        observe(NSWorkspace.didWakeNotification, in: NSWorkspace.shared.notificationCenter)
        observe(NSWorkspace.sessionDidBecomeActiveNotification, in: NSWorkspace.shared.notificationCenter)
        refreshDisplays()
        updateTimer()
    }

    func setEnabled(_ value: Bool) {
        enabled = value
        defaults.set(value, forKey: "dockLock.enabled")
        refreshProtection()
        updateTimer()
    }

    func selectDisplay(_ id: String) {
        guard displays.contains(where: { $0.id == id }) else { return }
        targetID = id
        defaults.set(id, forKey: "dockLock.displayUUID")
        refreshProtection()
    }

    func requestAccessibility() {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
        refreshProtection()
    }

    func refreshDisplays() {
        let newDisplays = NSScreen.screens.compactMap { screen -> DockDisplay? in
            guard let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber,
                  let uuid = CGDisplayCreateUUIDFromDisplayID(number.uint32Value)?.takeRetainedValue() else {
                return nil
            }
            let id = CFUUIDCreateString(nil, uuid) as String
            let suffix = number.uint32Value == CGMainDisplayID() ? " · 主显示器" : ""
            return DockDisplay(id: id, name: screen.localizedName + suffix, bounds: CGDisplayBounds(number.uint32Value))
        }
        if displays != newDisplays { displays = newDisplays }
        // An unplugged target stays selected so it can be restored when reconnected.
        if targetID.isEmpty, let first = displays.first {
            targetID = first.id
            defaults.set(first.id, forKey: "dockLock.displayUUID")
        }
        refreshProtection()
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        stopTap()
        for (center, token) in observers { center.removeObserver(token) }
        observers.removeAll()
    }

    private func observe(_ name: Notification.Name, in center: NotificationCenter) {
        let token = center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.refreshDisplays() }
        }
        observers.append((center, token))
    }

    private func updateTimer() {
        timer?.invalidate()
        timer = nil
        guard enabled else { return }
        // Check permission changes and recover after a disabled tap; no polling when off.
        let timer = Timer(timeInterval: 2, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.refreshProtection() }
        }
        timer.tolerance = 0.5
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    private func refreshProtection() {
        needsAccessibility = enabled && !AXIsProcessTrusted()
        guard enabled else {
            pause("程序坞锁定已关闭")
            return
        }
        guard displays.contains(where: { $0.id == targetID }) else {
            pause("已暂停：所选显示器未连接，接回后自动恢复")
            return
        }
        guard displays.count > 1 else {
            pause("已暂停：仅连接一个显示器")
            return
        }
        CFPreferencesAppSynchronize("com.apple.dock" as CFString)
        let orientation = CFPreferencesCopyAppValue("orientation" as CFString, "com.apple.dock" as CFString) as? String
        guard orientation == nil || orientation == "bottom" else {
            pause("已暂停：请先在系统设置中将程序坞放在底部")
            return
        }
        guard !needsAccessibility else {
            pause("等待辅助功能授权")
            return
        }
        if let eventTap, !CGEvent.tapIsEnabled(tap: eventTap) {
            stopTap()
        }
        if eventTap == nil, !startTap() {
            pause("未能启动锁定，请检查辅助功能授权并重新开启")
            return
        }
        protecting = true
        status = "防止程序坞移到其他屏幕 · 按住 ⌥ 临时放行"
    }

    private func pause(_ message: String) {
        stopTap()
        status = message
    }

    private func startTap() -> Bool {
        let mask = CGEventMask(1) << CGEventType.mouseMoved.rawValue
        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap, place: .headInsertEventTap,
            options: .defaultTap, eventsOfInterest: mask,
            callback: { _, type, event, context in
                guard let context else { return Unmanaged.passUnretained(event) }
                return MainActor.assumeIsolated {
                    let controller = Unmanaged<DockLockController>.fromOpaque(context).takeUnretainedValue()
                    return controller.filter(type: type, event: event)
                }
            }, userInfo: Unmanaged.passUnretained(self).toOpaque()
        ) else { return false }
        guard let source = CFMachPortCreateRunLoopSource(nil, tap, 0) else {
            CFMachPortInvalidate(tap)
            return false
        }
        eventTap = tap
        eventSource = source
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        return CGEvent.tapIsEnabled(tap: tap)
    }

    private func filter(type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            // Keep the callback free of permission IPC; the timer rechecks trust.
            if let eventTap, enabled {
                CGEvent.tapEnable(tap: eventTap, enable: true)
            }
            return Unmanaged.passUnretained(event)
        }
        guard type == .mouseMoved, !event.flags.contains(.maskAlternate),
              let point = DockLockPolicy.correctedLocation(
                for: event.location, displays: displays, targetID: targetID
              ) else { return Unmanaged.passUnretained(event) }

        // Move only a few points inward. Do not intercept clicks, scrolling, dragging,
        // or keyboard input. Warp avoids the physical cursor remaining in the trigger zone.
        CGWarpMouseCursorPosition(point)
        event.location = point
        return Unmanaged.passUnretained(event)
    }

    private func stopTap() {
        if let eventTap {
            CGEvent.tapEnable(tap: eventTap, enable: false)
            CFMachPortInvalidate(eventTap)
        }
        if let eventSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), eventSource, .commonModes)
        }
        eventSource = nil
        eventTap = nil
        protecting = false
    }
}
