import AppKit
import SwiftUI

/// A small drawing that moves in a loop. Core Animation plays it on its own: unlike a
/// `TimelineView`, it costs the app nothing once it has started.
public struct LayerMotion: NSViewRepresentable {
    /// Changes when the drawing does.
    let key: AnyHashable
    let draw: (CGSize) -> [CALayer]

    /// `draw` gives the layers for a size, y pointing down. It is called again when `key` or the size changes.
    public init(key: some Hashable, draw: @escaping (CGSize) -> [CALayer]) {
        self.key = AnyHashable(key)
        self.draw = draw
    }

    public func makeNSView(context: Context) -> LayerMotionView { LayerMotionView() }

    public func updateNSView(_ view: LayerMotionView, context: Context) { view.show(key, draw) }

    public func sizeThatFits(_ proposal: ProposedViewSize, nsView: LayerMotionView, context: Context) -> CGSize? {
        proposal.replacingUnspecifiedDimensions()
    }
}

public final class LayerMotionView: NSView {
    private var key: AnyHashable?
    private var draw: ((CGSize) -> [CALayer])?
    private var drawnSize = CGSize.zero

    public override var isFlipped: Bool { true }

    public override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        setAccessibilityElement(false)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    func show(_ key: AnyHashable, _ draw: @escaping (CGSize) -> [CALayer]) {
        self.draw = draw
        guard key != self.key else { return }
        self.key = key
        if drawnSize != .zero {
            let fade = CATransition()
            fade.duration = 0.25
            layer?.add(fade, forKey: "fade")
        }
        redraw()
    }

    public override func setFrameSize(_ size: NSSize) {
        super.setFrameSize(size)
        if size != drawnSize { redraw() }
    }

    public override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        // Core Animation forgets the loops of a layer that leaves its window.
        if window != nil { redraw() }
    }

    public override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        redraw()
    }

    private func redraw() {
        guard let layer, let draw, bounds.width > 0, bounds.height > 0 else { return }
        drawnSize = bounds.size
        let scale = window?.backingScaleFactor ?? 2
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let layers = draw(bounds.size)
        for sublayer in layers { sublayer.contentsScale = scale }
        layer.sublayers = layers
        CATransaction.commit()
    }
}

public extension CAAnimation {
    /// Loops over `period` seconds. Copies started at different times stay in step.
    static func loop<Value>(
        _ keyPath: String, period: Double, frames: Int, value: (_ time: Double) -> Value
    ) -> CAKeyframeAnimation {
        let animation = CAKeyframeAnimation(keyPath: keyPath)
        animation.values = (0...frames).map { value(Double($0 % frames) / Double(frames) * period) }
        animation.calculationMode = .linear
        animation.duration = period
        animation.repeatCount = .infinity
        animation.isRemovedOnCompletion = false
        animation.timeOffset = CACurrentMediaTime().truncatingRemainder(dividingBy: period)
        // Enough for shapes this small, and easier on the battery than the 120 Hz of recent screens.
        let rate: Float = ProcessInfo.processInfo.isLowPowerModeEnabled ? 15 : 30
        animation.preferredFrameRateRange = CAFrameRateRange(minimum: rate / 2, maximum: rate, preferred: rate)
        return animation
    }

    /// A whole turn every `period` seconds.
    static func turn(period: Double) -> CAKeyframeAnimation {
        let animation = loop("transform.rotation.z", period: period, frames: 1) { _ in 0.0 }
        animation.values = [0, 2 * Double.pi]
        return animation
    }
}
