import AppKit
import SwiftUI

/// The text on its way up. Core Animation moves it alone; only the lines in sight, or nearly, are drawn.
struct PromptLines: NSViewRepresentable {
    let text: String
    let fontSize: CGFloat
    let scroll: PromptScroll

    static func lineHeight(_ fontSize: CGFloat) -> CGFloat { (fontSize * 1.32).rounded() }

    func makeNSView(context: Context) -> PromptLinesView { PromptLinesView() }

    func updateNSView(_ view: PromptLinesView, context: Context) {
        view.show(text: text, fontSize: fontSize, scroll: scroll)
    }

    static func dismantleNSView(_ view: PromptLinesView, coordinator: ()) { view.stop() }
}

final class PromptLinesView: NSView {
    private let page = CALayer()
    private var lines: [Line] = []
    private var drawn: [Int: CATextLayer] = [:]
    private var text = ""
    private var fontSize: CGFloat = 0
    private var scroll = PromptScroll(duration: 1)
    private var laidOutWidth: CGFloat = 0
    private var refresh: Timer?

    struct Line: Equatable {
        let text: String
        let top: CGFloat
    }

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        page.masksToBounds = true
        layer?.addSublayer(page)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override var isFlipped: Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    private var travel: CGFloat { lines.last?.top ?? 0 }
    private func offset(at now: Date) -> CGFloat { travel * scroll.fraction(at: now) }

    func show(text: String, fontSize: CGFloat, scroll: PromptScroll) {
        let isSameText = text == self.text && fontSize == self.fontSize
        guard !isSameText || scroll != self.scroll else { return }
        self.text = text
        self.fontSize = fontSize
        self.scroll = scroll
        if !isSameText { laidOutWidth = 0 }
        needsLayout = true
        move()
    }

    func stop() {
        refresh?.invalidate()
        refresh = nil
    }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        page.frame = bounds
        CATransaction.commit()
        guard bounds.width > 0, bounds.width != laidOutWidth else { return }
        laidOutWidth = bounds.width
        lines = Self.lines(of: text, font: font, width: bounds.width, lineHeight: PromptLines.lineHeight(fontSize))
        drawn.values.forEach { $0.removeFromSuperlayer() }
        drawn = [:]
        move()
    }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        drawn.values.forEach { $0.contentsScale = window?.backingScaleFactor ?? 2 }
    }

    private var font: NSFont { .systemFont(ofSize: fontSize, weight: .semibold) }

    /// An empty line takes half the height: a pause, not a hole.
    static func lines(of text: String, font: NSFont, width: CGFloat, lineHeight: CGFloat) -> [Line] {
        var result: [Line] = []
        var top: CGFloat = 0
        let normalized = text.replacing("\r\n", with: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
        for paragraph in normalized.components(separatedBy: .newlines) {
            let paragraph = paragraph.trimmingCharacters(in: .whitespaces)
            guard !paragraph.isEmpty else {
                top += lineHeight / 2
                continue
            }
            let typesetter = CTTypesetterCreateWithAttributedString(NSAttributedString(string: paragraph, attributes: [.font: font]))
            let string = paragraph as NSString
            var start = 0
            while start < string.length {
                let count = max(CTTypesetterSuggestLineBreak(typesetter, start, width), 1)
                let line = string.substring(with: NSRange(location: start, length: count)).trimmingCharacters(in: .whitespaces)
                if !line.isEmpty {
                    result.append(Line(text: line, top: top))
                    top += lineHeight
                }
                start += count
            }
        }
        return result
    }

    private func move() {
        let now = Date.now
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        page.removeAnimation(forKey: "scroll")
        page.bounds.origin.y = offset(at: now)
        if scroll.isMoving, travel > 0 {
            let animation = CABasicAnimation(keyPath: "bounds.origin.y")
            animation.fromValue = page.bounds.origin.y
            animation.toValue = travel
            animation.duration = max(scroll.remaining(at: now), 0.01)
            animation.timingFunction = CAMediaTimingFunction(name: .linear)
            animation.isRemovedOnCompletion = false
            animation.fillMode = .forwards
            page.add(animation, forKey: "scroll")
        }
        CATransaction.commit()
        drawNearby()
        stop()
        guard scroll.isMoving else { return }
        refresh = .scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.drawNearby() }
        }
    }

    private func drawNearby() {
        let height = PromptLines.lineHeight(fontSize)
        let top = offset(at: .now) - height
        // Two seconds ahead is enough, even at the fastest pace.
        let bottom = top + bounds.height + 5 * height
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for (index, layer) in drawn where lines[index].top < top - height || lines[index].top > bottom {
            layer.removeFromSuperlayer()
            drawn[index] = nil
        }
        // Lines are in order: skip to the first in sight.
        var index = lines.partitioningIndex { $0.top >= top - height }
        while index < lines.count, lines[index].top <= bottom {
            if drawn[index] == nil {
                let layer = CATextLayer()
                layer.string = NSAttributedString(string: lines[index].text, attributes: [.font: font, .foregroundColor: NSColor.white])
                layer.alignmentMode = .center
                layer.contentsScale = window?.backingScaleFactor ?? 2
                layer.frame = CGRect(x: 0, y: lines[index].top, width: bounds.width, height: height)
                page.addSublayer(layer)
                drawn[index] = layer
            }
            index += 1
        }
        CATransaction.commit()
    }
}

private extension Array {
    func partitioningIndex(where belongsAfter: (Element) -> Bool) -> Int {
        var low = 0, high = count
        while low < high {
            let middle = (low + high) / 2
            if belongsAfter(self[middle]) { high = middle } else { low = middle + 1 }
        }
        return low
    }
}
