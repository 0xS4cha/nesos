import AppKit
import NesosKit

public struct NotchGeometry: Hashable, Sendable {
    public let notchSize: CGSize
    public let hasNotch: Bool
    public let isFloating: Bool
    public let expandedContentSize: CGSize

    public init(
        notchSize: CGSize,
        hasNotch: Bool,
        isFloating: Bool,
        expandedContentSize: CGSize = CGSize(width: 480, height: 176)
    ) {
        self.notchSize = notchSize
        self.hasNotch = hasNotch
        self.isFloating = isFloating
        self.expandedContentSize = expandedContentSize
    }

    public init(screen: NSScreen, style: IslandStyle) {
        let hasNotch = screen.safeAreaInsets.top > 0
        let menuBarHeight = screen.frame.maxY - screen.visibleFrame.maxY
        var notchSize: CGSize
        if hasNotch, let left = screen.auxiliaryTopLeftArea, let right = screen.auxiliaryTopRightArea {
            notchSize = CGSize(
                width: screen.frame.width - left.width - right.width,
                height: max(screen.safeAreaInsets.top, menuBarHeight)
            )
        } else {
            notchSize = CGSize(width: 180, height: max(menuBarHeight, 24))
        }
        notchSize.width += IslandSettings.notchWidthOffset.value
        notchSize.height += IslandSettings.notchHeightOffset.value

        let isFloating = switch style {
        case .automatic: !hasNotch
        case .notch: false
        case .floating: true
        }
        self.init(
            notchSize: notchSize,
            hasNotch: hasNotch,
            isFloating: isFloating,
            expandedContentSize: CGSize(
                width: IslandSettings.expandedWidth.value,
                height: IslandSettings.expandedHeight.value
            )
        )
    }

    public static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.notchSize.equalTo(rhs.notchSize) && lhs.hasNotch == rhs.hasNotch && lhs.isFloating == rhs.isFloating
            && lhs.expandedContentSize.equalTo(rhs.expandedContentSize)
    }

    public func hash(into hasher: inout Hasher) {
        for value in [notchSize.width, notchSize.height, expandedContentSize.width, expandedContentSize.height] {
            hasher.combine(value)
        }
        hasher.combine(hasNotch)
        hasher.combine(isFloating)
    }

    public var centerGap: CGFloat { isFloating ? 64 : notchSize.width }

    public var barHeight: CGFloat { isFloating ? 34 : notchSize.height }

    public var topInset: CGFloat { isFloating ? (hasNotch ? notchSize.height : 0) + 6 : 0 }

    public var headerHeight: CGFloat { isFloating ? 30 : notchSize.height }

    public static func preferredScreen(choice: String = IslandSettings.display.value) -> NSScreen? {
        let menuBarScreen = NSScreen.screens.first
        switch choice {
        case "automatic":
            return NSScreen.screens.first { $0.safeAreaInsets.top > 0 } ?? menuBarScreen
        case "main":
            return menuBarScreen
        default:
            return NSScreen.screens.first { $0.displayID.map(String.init) == choice }
                ?? preferredScreen(choice: "automatic")
        }
    }
}

public extension NSScreen {
    var displayID: CGDirectDisplayID? {
        (deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value
    }
}
