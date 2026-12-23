import CoreFoundation
import CoreGraphics
import Darwin

nonisolated public enum DisplayBrightness {
    private typealias GetBrightness = @convention(c) (CGDirectDisplayID, UnsafeMutablePointer<Float>) -> Int32
    private typealias SetBrightness = @convention(c) (CGDirectDisplayID, Float) -> Int32
    private typealias Register = @convention(c) (CGDirectDisplayID, UnsafeRawPointer, CFNotificationCallback) -> Int32
    private typealias Unregister = @convention(c) (CGDirectDisplayID, UnsafeRawPointer) -> Int32

    nonisolated(unsafe) private static let framework = dlopen("/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices", RTLD_NOW)

    private static func load<T>(_ name: String, as type: T.Type) -> T? {
        guard let framework, let symbol = dlsym(framework, name) else { return nil }
        return unsafeBitCast(symbol, to: type)
    }

    public static func builtInDisplay() -> CGDirectDisplayID? {
        var displays = [CGDirectDisplayID](repeating: 0, count: 16)
        var count: UInt32 = 0
        guard CGGetOnlineDisplayList(16, &displays, &count) == .success else { return nil }
        return displays.prefix(Int(count)).first { CGDisplayIsBuiltin($0) != 0 }
    }

    public static func brightness(of display: CGDirectDisplayID) -> Double? {
        guard let get = load("DisplayServicesGetBrightness", as: GetBrightness.self) else { return nil }
        var value: Float = 0
        return get(display, &value) == 0 ? Double(value) : nil
    }

    /// Glides to the value, as macOS does. A backlight that jumps makes the whole screen flash red on some displays.
    public static func set(_ value: Double) {
        guard let display = builtInDisplay() else { return }
        let target = Float(min(max(value, 0), 1))
        // Takes a difference, counted from where the last glide ends: `brightness(of:)` already gives that.
        if let current = brightness(of: display), let glide = load("DisplayServicesSetBrightnessSmooth", as: SetBrightness.self) {
            let change = target - Float(current)
            if change == 0 || glide(display, change) == 0 { return }
        }
        guard let set = load("DisplayServicesSetBrightness", as: SetBrightness.self) else { return }
        _ = set(display, target)
    }

    public static func updates() -> AsyncStream<Double> {
        AsyncStream { continuation in
            guard let display = builtInDisplay(),
                  let register = load("DisplayServicesRegisterForBrightnessChangeNotifications", as: Register.self),
                  let unregister = load("DisplayServicesUnregisterForBrightnessChangeNotifications", as: Unregister.self)
            else {
                continuation.finish()
                return
            }

            let box = Unmanaged.passRetained(Box(display: display, continuation: continuation))
            let observer = UnsafeRawPointer(box.toOpaque())
            let status = register(display, observer) { _, observer, _, _, _ in
                guard let observer else { return }
                let box = Unmanaged<Box>.fromOpaque(observer).takeUnretainedValue()
                if let value = DisplayBrightness.brightness(of: box.display) {
                    box.continuation.yield(value)
                }
            }
            guard status == 0 else {
                box.release()
                continuation.finish()
                return
            }

            let registration = Registration(display: display, observer: observer, unregister: unregister, box: box)
            continuation.onTermination = { _ in registration.invalidate() }
        }
    }

    private final class Box: Sendable {
        let display: CGDirectDisplayID
        let continuation: AsyncStream<Double>.Continuation
        init(display: CGDirectDisplayID, continuation: AsyncStream<Double>.Continuation) {
            self.display = display
            self.continuation = continuation
        }
    }

    private final class Registration: @unchecked Sendable {
        let display: CGDirectDisplayID
        let observer: UnsafeRawPointer
        let unregister: Unregister
        let box: Unmanaged<Box>

        init(display: CGDirectDisplayID, observer: UnsafeRawPointer, unregister: @escaping Unregister, box: Unmanaged<Box>) {
            self.display = display
            self.observer = observer
            self.unregister = unregister
            self.box = box
        }

        func invalidate() {
            _ = unregister(display, observer)
            box.release()
        }
    }
}
