import CoreFoundation
import IOKit.ps

nonisolated struct BatteryStatus: Equatable, Sendable {
    var level: Int
    var isCharging: Bool
    var isPluggedIn: Bool
    /// Until empty, or until full on a charger. Nil while macOS works it out.
    var minutesLeft: Int?
}

nonisolated enum BatteryMonitor {
    static func current() -> BatteryStatus? {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let sources = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef]
        else { return nil }

        for source in sources {
            guard let description = IOPSGetPowerSourceDescription(info, source)?.takeUnretainedValue() as? [String: Any],
                  description[kIOPSTypeKey] as? String == kIOPSInternalBatteryType,
                  let capacity = description[kIOPSCurrentCapacityKey] as? Int,
                  let maxCapacity = description[kIOPSMaxCapacityKey] as? Int, maxCapacity > 0
            else { continue }

            let isPluggedIn = description[kIOPSPowerSourceStateKey] as? String == kIOPSACPowerValue
            let minutes = description[isPluggedIn ? kIOPSTimeToFullChargeKey : kIOPSTimeToEmptyKey] as? Int
            return BatteryStatus(
                level: capacity * 100 / maxCapacity,
                isCharging: description[kIOPSIsChargingKey] as? Bool ?? false,
                isPluggedIn: isPluggedIn,
                minutesLeft: minutes.flatMap { $0 > 0 ? $0 : nil }
            )
        }
        return nil
    }

    static func updates() -> AsyncStream<BatteryStatus> {
        AsyncStream { continuation in
            guard let initial = current() else {
                continuation.finish()
                return
            }
            continuation.yield(initial)

            let box = Unmanaged.passRetained(ContinuationBox(continuation))
            guard let source = IOPSNotificationCreateRunLoopSource({ context in
                guard let context, let status = BatteryMonitor.current() else { return }
                Unmanaged<ContinuationBox>.fromOpaque(context).takeUnretainedValue().continuation.yield(status)
            }, box.toOpaque())?.takeRetainedValue() else {
                box.release()
                continuation.finish()
                return
            }

            let registration = RunLoopRegistration(source: source, box: box)
            CFRunLoopAddSource(CFRunLoopGetMain(), source, .defaultMode)
            continuation.onTermination = { _ in registration.invalidate() }
        }
    }
}

private nonisolated final class ContinuationBox: Sendable {
    let continuation: AsyncStream<BatteryStatus>.Continuation
    init(_ continuation: AsyncStream<BatteryStatus>.Continuation) { self.continuation = continuation }
}

private nonisolated final class RunLoopRegistration: @unchecked Sendable {
    private let source: CFRunLoopSource
    private let box: Unmanaged<ContinuationBox>

    init(source: CFRunLoopSource, box: Unmanaged<ContinuationBox>) {
        self.source = source
        self.box = box
    }

    func invalidate() {
        CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .defaultMode)
        box.release()
    }
}
