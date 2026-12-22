import Darwin

/// Tells whether something records or shares the screen.
public enum ScreenWatch {
    private typealias IsWatched = @convention(c) () -> Bool

    private static let check: IsWatched? = {
        guard let skyLight = dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight", RTLD_NOW),
              let symbol = dlsym(skyLight, "SLSIsScreenWatcherPresent") ?? dlsym(skyLight, "CGSIsScreenWatcherPresent")
        else { return nil }
        return unsafeBitCast(symbol, to: IsWatched.self)
    }()

    /// Nil when this macOS does not tell.
    public static var isWatched: Bool? { check?() }
}
