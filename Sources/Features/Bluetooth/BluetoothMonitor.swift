import Foundation
import IOBluetooth

struct BluetoothDeviceInfo: Equatable, Sendable {
    enum Kind: Sendable {
        case airpods, airpodsPro, airpodsMax, headphones, speaker, keyboard, mouse, gameController, other

        /// The ones that can be let go in a click. Without its mouse, a Mac may not be able to undo it.
        var isAudio: Bool {
            switch self {
            case .airpods, .airpodsPro, .airpodsMax, .headphones, .speaker: true
            case .keyboard, .mouse, .gameController, .other: false
            }
        }
    }

    let address: String
    let name: String
    let kind: Kind
    var left: Double?
    var right: Double?
    var caseLevel: Double?
    var single: Double?

    var hasBattery: Bool { [left, right, caseLevel, single].contains { $0 != nil } }

    var lowest: Double? { [left, right, single].compactMap(\.self).min() ?? caseLevel }

    var systemImage: String {
        switch kind {
        case .airpods: "airpods"
        case .airpodsPro: "airpods.pro"
        case .airpodsMax: "airpods.max"
        case .headphones: "headphones"
        case .speaker: "hifispeaker"
        case .keyboard: "keyboard"
        case .mouse: "computermouse"
        case .gameController: "gamecontroller"
        case .other: "dot.radiowaves.left.and.right"
        }
    }
}

enum BluetoothEvent: Sendable {
    case connected(BluetoothDeviceInfo)
    case disconnected(BluetoothDeviceInfo)
}

@MainActor
final class BluetoothMonitor: NSObject {
    private var continuation: AsyncStream<BluetoothEvent>.Continuation?
    private var connectNotification: IOBluetoothUserNotification?
    private var startedAt = Date.now

    func events() -> AsyncStream<BluetoothEvent> {
        AsyncStream { continuation in
            self.continuation = continuation
            startedAt = .now
            connectNotification = IOBluetoothDevice.register(forConnectNotifications: self, selector: #selector(connected(_:device:)))
            continuation.onTermination = { [weak self] _ in
                Task { @MainActor in self?.stop() }
            }
        }
    }

    private func stop() {
        connectNotification?.unregister()
        connectNotification = nil
        continuation = nil
    }

    @objc private func connected(_ notification: IOBluetoothUserNotification, device: IOBluetoothDevice) {
        device.register(forDisconnectNotification: self, selector: #selector(disconnected(_:device:)))
        guard Date.now.timeIntervalSince(startedAt) > 2 else { return }
        Task {
            try? await Task.sleep(for: .seconds(2))
            continuation?.yield(.connected(Self.info(for: device)))
        }
    }

    @objc private func disconnected(_ notification: IOBluetoothUserNotification, device: IOBluetoothDevice) {
        notification.unregister()
        continuation?.yield(.disconnected(Self.info(for: device)))
    }

    /// Closing the connection waits for the device, so it stays off the main thread.
    static func disconnect(_ address: String) {
        Task.detached { _ = IOBluetoothDevice(addressString: address)?.closeConnection() }
    }

    static func info(for device: IOBluetoothDevice) -> BluetoothDeviceInfo {
        func level(_ key: String) -> Double? {
            guard device.responds(to: NSSelectorFromString(key)),
                  let value = (device.value(forKey: key) as? NSNumber)?.intValue,
                  value > 0 else { return nil }
            return Double(value) / 100
        }
        let name = device.name ?? "Bluetooth device"
        return BluetoothDeviceInfo(
            address: device.addressString ?? name,
            name: name,
            kind: kind(of: device, name: name),
            left: level("batteryPercentLeft"),
            right: level("batteryPercentRight"),
            caseLevel: level("batteryPercentCase"),
            single: level("batteryPercentSingle")
        )
    }

    private static func kind(of device: IOBluetoothDevice, name: String) -> BluetoothDeviceInfo.Kind {
        let lowered = name.lowercased()
        if lowered.contains("airpods max") { return .airpodsMax }
        if lowered.contains("airpods pro") { return .airpodsPro }
        if lowered.contains("airpods") { return .airpods }
        switch Int(device.deviceClassMajor) {
        case kBluetoothDeviceClassMajorAudio:
            let minor = Int(device.deviceClassMinor)
            return minor == kBluetoothDeviceClassMinorAudioLoudspeaker ? .speaker : .headphones
        case kBluetoothDeviceClassMajorPeripheral:
            if lowered.contains("controller") || lowered.contains("dualsense") || lowered.contains("xbox") { return .gameController }
            let minor = Int(device.deviceClassMinor)
            if minor & 0x10 != 0 { return .keyboard }
            if minor & 0x20 != 0 { return .mouse }
            return .gameController
        default:
            return .other
        }
    }
}
