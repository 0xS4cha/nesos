import Darwin
import Foundation

nonisolated struct StatsSample: Sendable, Equatable {
    var cpu: Double
    var memoryUsed: UInt64
    var memoryTotal: UInt64
    var download: Double
    var upload: Double
    var diskFree: Int64
    var diskTotal: Int64

    var memory: Double { memoryTotal > 0 ? Double(memoryUsed) / Double(memoryTotal) : 0 }
    var disk: Double { diskTotal > 0 ? 1 - Double(diskFree) / Double(diskTotal) : 0 }
}

nonisolated struct StatsSampler {
    private var previousTicks: [UInt32]?
    private var previousBytes: (received: UInt64, sent: UInt64, date: Date)?

    mutating func sample() -> StatsSample {
        let (free, total) = Self.disk()
        let (download, upload) = network()
        return StatsSample(
            cpu: cpu(),
            memoryUsed: Self.memoryUsed(),
            memoryTotal: ProcessInfo.processInfo.physicalMemory,
            download: download,
            upload: upload,
            diskFree: free,
            diskTotal: total
        )
    }

    private mutating func cpu() -> Double {
        var count: natural_t = 0
        var info: processor_info_array_t?
        var infoCount: mach_msg_type_number_t = 0
        guard host_processor_info(mach_host_self(), PROCESSOR_CPU_LOAD_INFO, &count, &info, &infoCount) == KERN_SUCCESS,
              let info else { return 0 }
        defer {
            vm_deallocate(mach_task_self_, vm_address_t(bitPattern: info), vm_size_t(Int(infoCount) * MemoryLayout<integer_t>.stride))
        }
        let ticks = (0..<Int(infoCount)).map { UInt32(bitPattern: info[$0]) }
        defer { previousTicks = ticks }
        guard let previous = previousTicks, previous.count == ticks.count else { return 0 }
        var busy: UInt64 = 0
        var all: UInt64 = 0
        let states = Int(CPU_STATE_MAX)
        for core in 0..<Int(count) {
            for state in 0..<states {
                let delta = UInt64(ticks[core * states + state] &- previous[core * states + state])
                all += delta
                if state != Int(CPU_STATE_IDLE) { busy += delta }
            }
        }
        return all > 0 ? Double(busy) / Double(all) : 0
    }

    private static func memoryUsed() -> UInt64 {
        var stats = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64>.size / MemoryLayout<integer_t>.size)
        let status = withUnsafeMutablePointer(to: &stats) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &count)
            }
        }
        guard status == KERN_SUCCESS else { return 0 }
        let page = UInt64(sysconf(_SC_PAGESIZE))
        let app = UInt64(stats.internal_page_count) - min(UInt64(stats.purgeable_count), UInt64(stats.internal_page_count))
        return (app + UInt64(stats.wire_count) + UInt64(stats.compressor_page_count)) * page
    }

    private mutating func network() -> (Double, Double) {
        var received: UInt64 = 0
        var sent: UInt64 = 0
        var list: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&list) == 0, let first = list else { return (0, 0) }
        defer { freeifaddrs(list) }
        for pointer in sequence(first: first, next: { $0.pointee.ifa_next }) {
            let entry = pointer.pointee
            guard let address = entry.ifa_addr, address.pointee.sa_family == UInt8(AF_LINK),
                  entry.ifa_flags & UInt32(IFF_LOOPBACK) == 0,
                  let data = entry.ifa_data?.assumingMemoryBound(to: if_data.self) else { continue }
            received += UInt64(data.pointee.ifi_ibytes)
            sent += UInt64(data.pointee.ifi_obytes)
        }
        let now = Date.now
        defer { previousBytes = (received, sent, now) }
        guard let previous = previousBytes else { return (0, 0) }
        let seconds = max(now.timeIntervalSince(previous.date), 0.001)
        let down = received >= previous.received ? Double(received - previous.received) / seconds : 0
        let up = sent >= previous.sent ? Double(sent - previous.sent) / seconds : 0
        return (down, up)
    }

    private static func disk() -> (Int64, Int64) {
        let values = try? URL(filePath: "/").resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey, .volumeTotalCapacityKey])
        return (values?.volumeAvailableCapacityForImportantUsage ?? 0, Int64(values?.volumeTotalCapacity ?? 0))
    }
}
