import CoreGraphics
import IOKit.ps

nonisolated public enum ExternalDisplay {
    /// Besides the screen of a laptop, or the first one of another Mac. A mirrored projector counts.
    public static var isConnected: Bool {
        var count: UInt32 = 0
        var displays = [CGDirectDisplayID](repeating: 0, count: 16)
        guard CGGetOnlineDisplayList(16, &displays, &count) == .success else { return false }
        let external = displays.prefix(Int(count)).filter { CGDisplayIsBuiltin($0) == 0 }
        return external.count > (isLaptop ? 0 : 1)
    }

    /// Only a laptop has a battery inside.
    private static let isLaptop: Bool = {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let sources = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef] else { return false }
        return sources.contains {
            let description = IOPSGetPowerSourceDescription(info, $0)?.takeUnretainedValue() as? [String: Any]
            return description?[kIOPSTypeKey] as? String == kIOPSInternalBatteryType
        }
    }()
}
