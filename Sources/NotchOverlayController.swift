import Cocoa
import QuartzCore

@MainActor
private final class OverlayWindow: NSWindow {
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect {
        return frameRect
    }
}

@MainActor
final class NotchOverlayController {
    private static let barOverlap: CGFloat = 1.0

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
    private final class BottomCornerBox {
        let window: OverlayWindow
        let shapeLayer: CAShapeLayer
        var renderedRadius: CGFloat = -1

        init(window: OverlayWindow, shapeLayer: CAShapeLayer) {
            self.window = window
            self.shapeLayer = shapeLayer
        }

        func tearDown() {
            window.orderOut(nil)
        }
    }

    @MainActor
    private final class ScreenOverlay {
        let window: OverlayWindow
        let shapeLayer: CAShapeLayer
        var renderedWidth: CGFloat = -1
        var renderedBarHeight: CGFloat = -1
        var renderedCornerRadius: CGFloat = -1
        var renderedRoundedCorners: Bool = false

        var bottomLeftCorner: BottomCornerBox?
        var bottomRightCorner: BottomCornerBox?

        init(window: OverlayWindow, shapeLayer: CAShapeLayer) {
            self.window = window
            self.shapeLayer = shapeLayer
        }

        func removeBottomCorners() {
            bottomLeftCorner?.tearDown()
            bottomLeftCorner = nil
            bottomRightCorner?.tearDown()
            bottomRightCorner = nil
        }

        func tearDown() {
            removeBottomCorners()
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
        let roundedCorners = Preferences.roundedCornersEnabled
        let cornerRadius = Preferences.cornerSize.radius
        let baseBarHeight = max(screen.safeAreaInsets.top, screen.frame.maxY - screen.visibleFrame.maxY)

        // 1pt dikey taşma ile menü çubuğu alt sınırında ya da köşe birleşiminde boşluk (seam) kalmasını önle.
        let effectiveBarHeight = roundedCorners ? (baseBarHeight + Self.barOverlap) : baseBarHeight
        let extraCornerHeight = roundedCorners ? cornerRadius : 0.0
        let totalHeight = effectiveBarHeight + extraCornerHeight
        let y = screen.frame.maxY - totalHeight
        let width = screen.frame.width

        let rect = NSRect(
            x: screen.frame.minX,
            y: y,
            width: width,
            height: totalHeight
        )

        let overlay: ScreenOverlay
        if let existing = overlays[displayID] {
            overlay = existing
            if overlay.window.level != Self.overlayWindowLevel {
                overlay.window.level = Self.overlayWindowLevel
            }
            if overlay.window.frame != rect {
                overlay.window.setFrame(rect, display: true)
            }
            if !overlay.window.isVisible {
                overlay.window.orderFrontRegardless()
                overlay.window.setFrame(rect, display: true)
            }
        } else {
            overlay = Self.makeTopOverlay(frame: rect)
            overlays[displayID] = overlay
        }

        let needsPathUpdate =
            overlay.renderedWidth != width ||
            overlay.renderedBarHeight != effectiveBarHeight ||
            overlay.renderedCornerRadius != cornerRadius ||
            overlay.renderedRoundedCorners != roundedCorners

        if needsPathUpdate {
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            overlay.shapeLayer.contentsScale = screen.backingScaleFactor
            overlay.shapeLayer.frame = CGRect(origin: .zero, size: rect.size)
            overlay.shapeLayer.path = Self.makeTopOverlayPath(
                width: width,
                effectiveBarHeight: effectiveBarHeight,
                cornerRadius: cornerRadius,
                roundedCorners: roundedCorners
            )
            CATransaction.commit()

            overlay.renderedWidth = width
            overlay.renderedBarHeight = effectiveBarHeight
            overlay.renderedCornerRadius = cornerRadius
            overlay.renderedRoundedCorners = roundedCorners
        }

        if roundedCorners {
            configureBottomCorners(for: overlay, screen: screen, cornerRadius: cornerRadius)
        } else {
            overlay.removeBottomCorners()
        }
    }

    private func configureBottomCorners(
        for overlay: ScreenOverlay,
        screen: NSScreen,
        cornerRadius: CGFloat
    ) {
        let screenFrame = screen.frame
        let scale = screen.backingScaleFactor

        let leftRect = NSRect(
            x: screenFrame.minX,
            y: screenFrame.minY,
            width: cornerRadius,
            height: cornerRadius
        )
        let rightRect = NSRect(
            x: screenFrame.maxX - cornerRadius,
            y: screenFrame.minY,
            width: cornerRadius,
            height: cornerRadius
        )

        if let leftBox = overlay.bottomLeftCorner {
            Self.updateBottomCornerBox(
                leftBox,
                frame: leftRect,
                cornerRadius: cornerRadius,
                scale: scale,
                isLeft: true
            )
        } else {
            let leftBox = Self.makeBottomCornerBox(
                frame: leftRect,
                cornerRadius: cornerRadius,
                scale: scale,
                isLeft: true
            )
            overlay.bottomLeftCorner = leftBox
        }

        if let rightBox = overlay.bottomRightCorner {
            Self.updateBottomCornerBox(
                rightBox,
                frame: rightRect,
                cornerRadius: cornerRadius,
                scale: scale,
                isLeft: false
            )
        } else {
            let rightBox = Self.makeBottomCornerBox(
                frame: rightRect,
                cornerRadius: cornerRadius,
                scale: scale,
                isLeft: false
            )
            overlay.bottomRightCorner = rightBox
        }
    }

    private static func makeBottomCornerBox(
        frame: NSRect,
        cornerRadius: CGFloat,
        scale: CGFloat,
        isLeft: Bool
    ) -> BottomCornerBox {
        let (window, shapeLayer) = makeLayerWindow(frame: frame)

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        shapeLayer.contentsScale = scale
        shapeLayer.frame = CGRect(origin: .zero, size: frame.size)
        shapeLayer.path = makeBottomCornerPath(cornerRadius: cornerRadius, isLeft: isLeft)
        CATransaction.commit()

        window.setFrame(frame, display: true)
        window.orderFrontRegardless()
        window.setFrame(frame, display: true)

        let box = BottomCornerBox(window: window, shapeLayer: shapeLayer)
        box.renderedRadius = cornerRadius
        return box
    }

    private static func updateBottomCornerBox(
        _ box: BottomCornerBox,
        frame: NSRect,
        cornerRadius: CGFloat,
        scale: CGFloat,
        isLeft: Bool
    ) {
        if box.window.level != overlayWindowLevel {
            box.window.level = overlayWindowLevel
        }
        if box.window.frame != frame {
            box.window.setFrame(frame, display: true)
        }
        if box.renderedRadius != cornerRadius {
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            box.shapeLayer.contentsScale = scale
            box.shapeLayer.frame = CGRect(origin: .zero, size: frame.size)
            box.shapeLayer.path = makeBottomCornerPath(cornerRadius: cornerRadius, isLeft: isLeft)
            CATransaction.commit()
            box.renderedRadius = cornerRadius
        }
        if !box.window.isVisible {
            box.window.orderFrontRegardless()
            box.window.setFrame(frame, display: true)
        }
    }

    private static func makeTopOverlay(frame: NSRect) -> ScreenOverlay {
        let (window, shapeLayer) = makeLayerWindow(frame: frame)
        window.setFrame(frame, display: true)
        window.orderFrontRegardless()
        window.setFrame(frame, display: true)
        return ScreenOverlay(window: window, shapeLayer: shapeLayer)
    }

    private static func makeLayerWindow(frame: NSRect) -> (OverlayWindow, CAShapeLayer) {
        let window = OverlayWindow(
            contentRect: frame,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.ignoresMouseEvents = true
        window.level = overlayWindowLevel
        window.collectionBehavior = overlayCollectionBehavior
        window.canHide = false
        window.hidesOnDeactivate = false
        window.isReleasedWhenClosed = false
        window.animationBehavior = .none

        let contentView = NSView(frame: NSRect(origin: .zero, size: frame.size))
        contentView.autoresizingMask = [.width, .height]
        contentView.wantsLayer = true
        window.contentView = contentView
        contentView.wantsLayer = true

        let shapeLayer = CAShapeLayer()
        shapeLayer.actions = disabledLayerActions
        shapeLayer.fillColor = NSColor.black.cgColor
        shapeLayer.frame = CGRect(origin: .zero, size: frame.size)
        contentView.layer?.actions = disabledLayerActions
        contentView.layer?.addSublayer(shapeLayer)

        return (window, shapeLayer)
    }

    private static func makeTopOverlayPath(
        width: CGFloat,
        effectiveBarHeight: CGFloat,
        cornerRadius: CGFloat,
        roundedCorners: Bool
    ) -> CGPath {
        guard roundedCorners else {
            return CGPath(
                rect: CGRect(x: 0, y: 0, width: width, height: effectiveBarHeight),
                transform: nil
            )
        }

        let r = cornerRadius
        let topY = r + effectiveBarHeight
        let path = CGMutablePath()

        path.move(to: CGPoint(x: 0, y: 0))
        path.addLine(to: CGPoint(x: 0, y: topY))
        path.addLine(to: CGPoint(x: width, y: topY))
        path.addLine(to: CGPoint(x: width, y: 0))
        path.addArc(
            center: CGPoint(x: width - r, y: 0),
            radius: r,
            startAngle: 0,
            endAngle: .pi / 2,
            clockwise: false
        )
        path.addLine(to: CGPoint(x: r, y: r))
        path.addArc(
            center: CGPoint(x: r, y: 0),
            radius: r,
            startAngle: .pi / 2,
            endAngle: .pi,
            clockwise: false
        )
        path.closeSubpath()

        return path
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
