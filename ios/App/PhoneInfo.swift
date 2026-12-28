import os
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

    private static func addresses() -> Int { own().map { Int(($0.max_address - $0.min_address) >> 30) } ?? 0 }

    /// What iOS lets this app take, in bytes. It tells only how much is left.
    private static func memory() -> Int {
        let left = os_proc_available_memory()
        guard left > 0, let own = own() else { return 4 << 30 }
        return left + Int(own.phys_footprint)
    }

    private static func own() -> task_vm_info_data_t? {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count) }
        }
        return result == KERN_SUCCESS ? info : nil
    }

    static func room(for game: Game, _ places: Places) async -> Room {
        let size = await Task.detached { Library.size(of: game, places) }.value
        return Room(game: size, free: free(places) ?? 0, readsPacked: MTLCreateSystemDefaultDevice()?.supportsBCTextureCompression ?? false, memory: memory())
    }

    /// Free space in bytes, for a game that is going to be added.
    static func free(_ places: Places) -> Int? {
        let values = try? places.documents.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
        return values?.volumeAvailableCapacityForImportantUsage.map(Int.init)
    }
}
