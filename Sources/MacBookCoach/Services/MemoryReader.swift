import Darwin
import Foundation

struct MemoryStatus {
    let total: UInt64
    let free: UInt64

    var totalGB: Double { Double(total) / 1_073_741_824 }
    var freeGB: Double { Double(free) / 1_073_741_824 }
    var usedGB: Double { max(0, totalGB - freeGB) }

    static func read() -> MemoryStatus? {
        var stats = vm_statistics64()
        var count = mach_msg_type_number_t(
            MemoryLayout<vm_statistics64>.stride / MemoryLayout<integer_t>.stride
        )

        let result = withUnsafeMutablePointer(to: &stats) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { rebound in
                host_statistics64(mach_host_self(), HOST_VM_INFO64, rebound, &count)
            }
        }
        guard result == KERN_SUCCESS else { return nil }

        let pageSize = UInt64(vm_kernel_page_size)
        let freePages = UInt64(stats.free_count)
            + UInt64(stats.inactive_count)
            + UInt64(stats.speculative_count)
        return MemoryStatus(
            total: ProcessInfo.processInfo.physicalMemory,
            free: freePages * pageSize
        )
    }
}
