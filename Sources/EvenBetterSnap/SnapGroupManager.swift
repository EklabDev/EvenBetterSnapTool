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
        var group = groups[display] ?? [:]
        // A window dropped onto a zone replaces whatever was snapped there before.
        for (other, otherFrame) in group where overlapRatio(frame, otherFrame) > 0.3 {
            group.removeValue(forKey: other)
        }
        group[w] = frame
        groups[display] = group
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
        pendingDetach.removeValue(forKey: w)?.cancel()
    }

    /// Drops windows that were closed.
    func prune() {
        for (display, group) in groups {
            for (w, _) in group where w.frame == nil { groups[display]?.removeValue(forKey: w) }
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
        guard let display = groupID(of: w), let group = groups[display] else { NSSound.beep(); return }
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
            remove(w)
            return
        }
        guard let display = groupID(of: w), let old = groups[display]?[w] else { return }
        guard let new = w.frame else { remove(w); return }

        if let until = suppressedUntil[w], until > Date() {
            groups[display]?[w] = new
            return
        }

        if LinkedResize.isPlainMove(from: old, to: new) {
            // Probably being dragged out of the group. Re-check shortly, because a
            // resize from the left/top edge also reports a move first.
            scheduleDetachCheck(w, display: display, old: old)
            return
        }

        pendingDetach.removeValue(forKey: w)?.cancel()
        guard let group = groups[display] else { return }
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
            guard let now = w.frame else { self.remove(w); return }
            if LinkedResize.isPlainMove(from: old, to: now) {
                self.remove(w)
            }
        }
        pendingDetach[w] = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25, execute: item)
    }
}
