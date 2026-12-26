import Foundation

/// Makes the smallest Windows program with the given imports.
func program(
    machine: Int = PeFile.amd64, imports: [String] = [], text: String = "", icon: Data? = nil, tail: [UInt8] = [], dll: Bool = false
) -> Data {
    let plus = machine != PeFile.i386, directories = plus ? 112 : 96
    let rva = 0x1000, raw = 0x400

    var section = Data(count: (imports.count + 1) * 20)
    for (i, name) in imports.enumerated() {
        section.replaceSubrange(i * 20 + 12..<i * 20 + 16, with: numbers((rva + section.count, 4)))
        section += Data(name.utf8)
        section.append(0)
    }
    section += Data(text.utf8)
    var resources = 0
    if let icon {
        while section.count % 16 != 0 { section.append(0) }
        resources = rva + section.count
        func folder(_ id: Int, _ to: Int, last: Bool = false) -> Data {
            numbers((0, 12), (0, 2), (1, 2), (id, 4), (last ? to : to | 1 << 31, 4))
        }
        // Two types, then two folders with names, then two with languages, then where the two pieces of data are.
        let group = numbers((0, 2), (1, 2), (1, 2), (32, 1), (32, 1), (0, 2), (1, 2), (32, 2), (icon.count, 4), (7, 2))
        let data = resources + 160
        section += numbers((0, 12), (0, 2), (2, 2), (3, 4), (32 | 1 << 31, 4), (14, 4), (56 | 1 << 31, 4))
        section += folder(7, 80)
        section += folder(1, 104)
        section += folder(1033, 128, last: true)
        section += folder(1033, 144, last: true)
        section += numbers((data + group.count, 4), (icon.count, 4), (0, 8), (data, 4), (group.count, 4), (0, 8))
        section += group
        section += icon
    }

    var optional = Data(count: directories + 16 * 8)
    optional.replaceSubrange(0..<2, with: numbers((plus ? 0x20b : 0x10b, 2)))
    optional.replaceSubrange(60..<64, with: numbers((raw, 4)))
    optional.replaceSubrange(directories - 4..<directories, with: numbers((16, 4)))
    if !imports.isEmpty { optional.replaceSubrange(directories + 8..<directories + 12, with: numbers((rva, 4))) }
    optional.replaceSubrange(directories + 16..<directories + 20, with: numbers((resources, 4)))

    var file = Data("MZ".utf8)
    file += numbers((0, 0x3a), (0x40, 4))
    file += Data("PE\0\0".utf8)
    file += numbers((machine, 2), (1, 2), (0, 12), (optional.count, 2), (dll ? 0x2000 : 2, 2))
    file += optional
    file += numbers((0, 8), (section.count, 4), (rva, 4), (section.count, 4), (raw, 4), (0, 16))
    file += Data(count: raw - file.count)
    file += section
    file += Data(tail)
    return file
}

/// Numbers one after another, each in so many bytes, the lowest byte first.
private func numbers(_ list: (value: Int, size: Int)...) -> Data {
    var data = Data()
    for (value, size) in list {
        for i in 0..<size { data.append(i < 8 ? UInt8(truncatingIfNeeded: value >> (i * 8)) : 0) }
    }
    return data
}
