import Cocoa
import QuartzCore

@MainActor
private final class OverlayWindow: NSWindow {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    func align(to rect: NSRect, at target: NSWindow.Level) {
        level = target
        if frame != rect { setFrame(rect, display: true) }
        orderFrontRegardless()
        if frame != rect { setFrame(rect, display: true) }
    }

    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect {
        return frameRect
    }
}

@MainActor
final class NotchOverlayController {
    // Şerit uygulama pencerelerinin ve sistem menülerinin altında kalır.
    private static let barLevel = NSWindow.Level(
        rawValue: Int(CGWindowLevelForKey(.desktopIconWindow)) + 1
    )

    private static let overlayWindowLevel = NSWindow.Level(
        rawValue: Int(CGWindowLevelForKey(.mainMenuWindow)) - 1
    )

    private static let overlayCollectionBehavior: NSWindow.CollectionBehavior = [
        .canJoinAllSpaces,
        .stationary,
        .ignoresCycle
    ]

    private static let disabledLayerActions: [String: CAAction] = [
        "position": NSNull(),
        "bounds": NSNull(),
        "frame": NSNull(),
        "path": NSNull(),
        "hidden": NSNull(),
        "sublayers": NSNull(),
        "contents": NSNull(),
        "onOrderIn": NSNull(),
        "onOrderOut": NSNull()
    ]

    @MainActor
    private final class ScreenOverlay {
        let window: OverlayWindow
        var corners: [OverlayWindow] = []

        init(window: OverlayWindow) {
            self.window = window
        }

        func removeCorners() {
            for corner in corners { corner.orderOut(nil) }
            corners.removeAll()
        }

        func tearDown() {
            removeCorners()
            window.orderOut(nil)
        }
    }

    private var overlays: [CGDirectDisplayID: ScreenOverlay] = [:]

    func update() {
        guard Preferences.isEnabled else {
            tearDownAll()
            return
        }

        let notchedScreens = NSScreen.screens.filter { $0.safeAreaInsets.top > 0 }
        guard !notchedScreens.isEmpty else {
            tearDownAll()
            return
        }

        var activeDisplayIDs = Set<CGDirectDisplayID>()
        activeDisplayIDs.reserveCapacity(notchedScreens.count)

        for screen in notchedScreens {
            let id = Self.displayID(for: screen)
            guard id != 0 else { continue }
            activeDisplayIDs.insert(id)
            configureOverlay(for: screen, displayID: id)
        }

        let staleIDs = overlays.keys.filter { !activeDisplayIDs.contains($0) }
        for staleID in staleIDs {
            overlays.removeValue(forKey: staleID)?.tearDown()
        }
    }

    func tearDownAll() {
        guard !overlays.isEmpty else { return }
        for overlay in overlays.values {
            overlay.tearDown()
        }
        overlays.removeAll(keepingCapacity: false)
    }

    private func configureOverlay(for screen: NSScreen, displayID: CGDirectDisplayID) {
        let bounds = screen.frame
        let inset = screen.safeAreaInsets.top
        let height = inset > 0 ? inset : NSStatusBar.system.thickness
        let rect = NSRect(x: bounds.minX, y: bounds.maxY - height,
                          width: bounds.width, height: height)
        let overlay = overlays[displayID] ?? ScreenOverlay(window: Self.makeWindow(frame: rect))
        overlays[displayID] = overlay
        overlay.window.align(to: rect, at: Self.barLevel)

        guard Preferences.roundedCornersEnabled else {
            overlay.removeCorners()
            return
        }

        // Her köşe ayrı ve saydamdır. Üst köşeler şeridin altından başlar.
        let radius = Preferences.cornerSize.radius
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        for index in 0..<4 {
            let left = index.isMultiple(of: 2)
            let top = index >= 2
            let frame = NSRect(x: left ? bounds.minX : bounds.maxX - radius,
                               y: top ? rect.minY - radius : bounds.minY,
                               width: radius, height: radius)
            if overlay.corners.count == index {
                overlay.corners.append(Self.makeWindow(frame: frame, corner: true))
            }
            let corner = overlay.corners[index]
            let shape = CAShapeLayer()
            shape.actions = Self.disabledLayerActions
            shape.contentsScale = screen.backingScaleFactor
            shape.frame = CGRect(origin: .zero, size: frame.size)
            shape.fillColor = NSColor.black.cgColor
            let path = Self.makeBottomCornerPath(cornerRadius: radius, isLeft: left)
            var flip = CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: 0, ty: radius)
            shape.path = top ? path.copy(using: &flip) : path
            corner.contentView?.layer?.sublayers = [shape]
            corner.align(to: frame, at: Self.overlayWindowLevel)
        }
    }

    private static func makeWindow(frame: NSRect, corner: Bool = false) -> OverlayWindow {
        let window = OverlayWindow(
            contentRect: frame,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.isOpaque = !corner
        window.backgroundColor = corner ? .clear : .black
        window.hasShadow = false
        window.ignoresMouseEvents = true
        window.collectionBehavior = overlayCollectionBehavior
        window.canHide = false
        window.hidesOnDeactivate = false
        window.isReleasedWhenClosed = false
        window.animationBehavior = .none

        if corner {
            window.contentView?.wantsLayer = true
        }
        return window
    }

    private static func makeBottomCornerPath(cornerRadius: CGFloat, isLeft: Bool) -> CGPath {
        let r = cornerRadius
        let path = CGMutablePath()

        if isLeft {
            // Sol alt köşe: (0, 0) noktasını doldurur, yay merkezi (r, r)
            path.move(to: CGPoint(x: 0, y: r))
            path.addLine(to: CGPoint(x: 0, y: 0))
            path.addLine(to: CGPoint(x: r, y: 0))
            path.addArc(
                center: CGPoint(x: r, y: r),
                radius: r,
                startAngle: 1.5 * .pi,
                endAngle: .pi,
                clockwise: true
            )
            path.closeSubpath()
        } else {
            // Sağ alt köşe: (r, 0) noktasını doldurur, yay merkezi (0, r)
            path.move(to: CGPoint(x: 0, y: 0))
            path.addLine(to: CGPoint(x: r, y: 0))
            path.addLine(to: CGPoint(x: r, y: r))
            path.addArc(
                center: CGPoint(x: 0, y: r),
                radius: r,
                startAngle: 0,
                endAngle: -0.5 * .pi,
                clockwise: true
            )
            path.closeSubpath()
        }

        return path
    }

    private static func displayID(for screen: NSScreen) -> CGDirectDisplayID {
        (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value ?? 0
    }
}
