import AppKit
import ApplicationServices
import SnapCore

/// Remembers which windows are snapped together on each display and keeps their
/// shared edges together when any of them is resized (the "co-resize" feature).
final class SnapGroupManager {
    static let shared = SnapGroupManager()

    /// display -> (window -> last known frame)
    private(set) var groups: [CGDirectDisplayID: [AXWindow: CGRect]] = [:]
    private var observers: [pid_t: AXObserver] = [:]
    private var observedWindows: Set<AXWindow> = []
    /// Windows we are moving ourselves; their notifications only refresh the stored frame.
    private var suppressedUntil: [AXWindow: Date] = [:]
    private var pendingDetach: [AXWindow: DispatchWorkItem] = [:]

    /// Called whenever a group's geometry changes (used by divider handles).
    var onChange: (() -> Void)?

    /// Window-server id of each member, learned when it snapped. Used to tell which
    /// members are on the active Space (groups are per display, and a display can show
    /// a different desktop at any time).
    private var windowIDs: [AXWindow: UInt32] = [:]
    private var spaceGuard = SpaceChangeGuard(grace: 1.0)
    private var now: TimeInterval { ProcessInfo.processInfo.systemUptime }

    init() {
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.activeSpaceDidChangeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            guard let self else { return }
            self.spaceGuard.spaceDidChange(at: self.now)
            if DragLog.enabled { DragLog.write("space changed; groups: \(self.groups.mapValues { $0.count })") }
            // Handles for the desktop we arrived on, once the switch animation is over.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { self.onChange?() }
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.1) { self.onChange?() }
        }
    }

    // MARK: Active Space

    private func windowID(of w: AXWindow, frame: CGRect?, in list: [OnScreenWindow]) -> UInt32? {
        if let id = windowIDs[w] { return id }
        guard let f = frame ?? w.frame, let match = WindowMatching.match(pid: w.pid, frame: f, in: list) else { return nil }
        windowIDs[w] = match.windowID
        return match.windowID
    }

    /// Members of a display's group that are on the desktop currently shown there.
    /// Linked resize, divider handles, occupied slots and "replace what's in this zone"
    /// only ever use these.
    func visibleMembers(of display: CGDirectDisplayID, list: [OnScreenWindow]? = nil) -> [AXWindow: CGRect] {
        guard let group = groups[display], !group.isEmpty else { return [:] }
        let list = list ?? WindowList.onScreen()
        let onScreen = Set(list.map(\.windowID))
        return group.filter { w, frame in
            // A member we can't identify yet counts as visible (old behaviour).
            guard let id = windowID(of: w, frame: frame, in: list) else { return true }
            return onScreen.contains(id)
        }
    }

    // MARK: Membership

    func contains(_ w: AXWindow) -> Bool { groupID(of: w) != nil }

    func groupID(of w: AXWindow) -> CGDirectDisplayID? {
        groups.first { $0.value[w] != nil }?.key
    }

    func members(of display: CGDirectDisplayID) -> [AXWindow: CGRect] {
        groups[display] ?? [:]
    }

    func didSnap(_ w: AXWindow, frame: CGRect, display: CGDirectDisplayID) {
        removeSilently(w)
        let list = WindowList.onScreen()
        var group = groups[display] ?? [:]
        // A window dropped onto a zone replaces whatever was snapped there before, but
        // only on this desktop: windows snapped on another Space keep their group.
        for (other, otherFrame) in visibleMembers(of: display, list: list) where overlapRatio(frame, otherFrame) > 0.3 {
            group.removeValue(forKey: other)
            windowIDs.removeValue(forKey: other)
            if DragLog.enabled { DragLog.write("group \(display): \(other) replaced by \(w)") }
        }
        group[w] = frame
        groups[display] = group
        _ = windowID(of: w, frame: frame, in: list)
        observe(w)
        prune()
        onChange?()
    }

    func remove(_ w: AXWindow) {
        removeSilently(w)
        onChange?()
    }

    private func removeSilently(_ w: AXWindow) {
        for key in groups.keys { groups[key]?.removeValue(forKey: w) }
        windowIDs.removeValue(forKey: w)
        pendingDetach.removeValue(forKey: w)?.cancel()
    }

    /// Drops windows that were closed. Only a definite "element is invalid" counts:
    /// windows on another Space or minimised stay in their group.
    func prune() {
        for (display, group) in groups {
            for (w, _) in group where w.isGone {
                groups[display]?.removeValue(forKey: w)
                windowIDs.removeValue(forKey: w)
                if DragLog.enabled { DragLog.write("pruned closed window \(w)") }
            }
            if groups[display]?.isEmpty == true { groups.removeValue(forKey: display) }
        }
    }

    private func overlapRatio(_ a: CGRect, _ b: CGRect) -> CGFloat {
        let i = a.intersection(b)
        guard !i.isNull else { return 0 }
        let smaller = min(a.width * a.height, b.width * b.height)
        return smaller > 0 ? (i.width * i.height) / smaller : 0
    }

    // MARK: Moving windows

    func suppress(_ w: AXWindow, for seconds: TimeInterval = 0.35) {
        suppressedUntil[w] = Date().addingTimeInterval(seconds)
    }

    /// Sets frames for windows in a group, without triggering linked resizing loops.
    func apply(_ frames: [AXWindow: CGRect], display: CGDirectDisplayID) {
        for (w, f) in frames {
            suppress(w)
            w.setFrame(f)
            groups[display]?[w] = w.frame ?? f
        }
        onChange?()
    }

    /// Keyboard grow/shrink for the focused window; neighbours follow.
    func nudge(_ w: AXWindow, step: CGFloat) {
        guard let display = groupID(of: w) else { NSSound.beep(); return }
        let group = visibleMembers(of: display)
        let changes = LinkedResize.nudge(w, step: step, frames: group, config: Settings.shared.resizeConfig)
        if changes.isEmpty { NSSound.beep() }
        apply(changes, display: display)
    }

    // MARK: Accessibility notifications

    private func observe(_ w: AXWindow) {
        guard !observedWindows.contains(w) else { return }
        guard let observer = observer(for: w.pid) else { return }
        let refcon = Unmanaged.passUnretained(self).toOpaque()
        for name in [kAXMovedNotification, kAXResizedNotification, kAXUIElementDestroyedNotification] {
            AXObserverAddNotification(observer, w.element, name as CFString, refcon)
        }
        observedWindows.insert(w)
    }

    private func observer(for pid: pid_t) -> AXObserver? {
        if let existing = observers[pid] { return existing }
        var observer: AXObserver?
        let callback: AXObserverCallback = { _, element, notification, refcon in
            guard let refcon else { return }
            let manager = Unmanaged<SnapGroupManager>.fromOpaque(refcon).takeUnretainedValue()
            manager.handle(element: element, notification: notification as String)
        }
        guard AXObserverCreate(pid, callback, &observer) == .success, let observer else { return nil }
        CFRunLoopAddSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .defaultMode)
        observers[pid] = observer
        return observer
    }

    private func handle(element: AXUIElement, notification: String) {
        guard let w = AXWindow(element: element) else { return }

        if notification == kAXUIElementDestroyedNotification as String {
            observedWindows.remove(w)
            if DragLog.enabled { DragLog.write("window destroyed \(w)") }
            remove(w)
            return
        }
        guard let display = groupID(of: w), let old = groups[display]?[w] else { return }
        guard let new = w.frame else {
            if w.isGone { remove(w) }
            return
        }

        // Switching desktops makes some apps report moves that aren't real.
        if spaceGuard.isSettling(at: now) {
            if DragLog.enabled { DragLog.write("ignored \(notification) for \(w) during Space change: \(old) -> \(new)") }
            return
        }

        if let until = suppressedUntil[w], until > Date() {
            groups[display]?[w] = new
            return
        }

        if LinkedResize.isPlainMove(from: old, to: new) {
            let mouseDown = NSEvent.pressedMouseButtons & 1 != 0
            if spaceGuard.shouldDetach(isPlainMove: true, mouseButtonDown: mouseDown, now: now) {
                // Probably being dragged out of the group. Re-check shortly, because a
                // resize from the left/top edge also reports a move first.
                scheduleDetachCheck(w, display: display, old: old)
            } else {
                // Moved by the app or the system, not by the user: keep it in the group.
                if DragLog.enabled { DragLog.write("kept \(w) after a move nobody dragged: \(old) -> \(new)") }
                groups[display]?[w] = new
                onChange?()
            }
            return
        }

        pendingDetach.removeValue(forKey: w)?.cancel()
        let group = visibleMembers(of: display).merging([w: old]) { a, _ in a }
        if Settings.shared.linkedResize {
            let changes = LinkedResize.propagate(frames: group, changed: w, to: new,
                                                 config: Settings.shared.resizeConfig)
            groups[display]?[w] = new
            apply(changes, display: display)
        } else {
            groups[display]?[w] = new
            onChange?()
        }
    }

    private func scheduleDetachCheck(_ w: AXWindow, display: CGDirectDisplayID, old: CGRect) {
        pendingDetach[w]?.cancel()
        let item = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.pendingDetach.removeValue(forKey: w)
            guard let current = w.frame else {
                if w.isGone { self.remove(w) }
                return
            }
            if LinkedResize.isPlainMove(from: old, to: current), !self.spaceGuard.isSettling(at: self.now) {
                if DragLog.enabled { DragLog.write("detached \(w): dragged out of its group") }
                self.remove(w)
            }
        }
        pendingDetach[w] = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25, execute: item)
    }
}
