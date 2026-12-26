import Metal
import UIKit

extension Phone {
    @MainActor static func read() -> Phone {
        let metal = MTLCreateSystemDefaultDevice()
        let system = UIDevice.current.systemVersion
        return Phone(
            // "Apple A15 GPU"
            chip: metal?.name.replacingOccurrences(of: "Apple ", with: "").replacingOccurrences(of: " GPU", with: "") ?? "",
            system: system,
            version: Int(system.prefix { $0 != "." }) ?? 0,
            // iOS keeps a part for itself and tells about the rest.
            ramGb: Int((Double(ProcessInfo.processInfo.physicalMemory) / 1_073_741_824).rounded(.up)),
            addressesGb: addresses(),
            strongGraphics: metal?.supportsFamily(.apple7) ?? false
        )
    }

    private static func addresses() -> Int {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count) }
        }
        return result == KERN_SUCCESS ? Int((info.max_address - info.min_address) >> 30) : 0
    }

    /// Free space, for a game that is going to be copied.
    static func freeGb(_ places: Places) -> Int? {
        let values = try? places.documents.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
        return values?.volumeAvailableCapacityForImportantUsage.map { Int($0 / 1_000_000_000) }
    }
}
