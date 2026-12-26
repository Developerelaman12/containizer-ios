import Foundation

struct PeError: Error, Equatable {
    let text: String
    init(_ text: String) { self.text = text }
}

/// The parts of a Windows program that tell how to run it.
struct PeFile: Equatable {
    static let i386 = 0x014c, amd64 = 0x8664, arm64 = 0xaa64

    let machine: Int
    let isDll: Bool
    /// Lower-case DLL names, in file order.
    let imports: [String]
    let delayImports: [String]
    /// CLR header flags, or nil for a native program.
    let clrFlags: Int?
    /// The first bytes after the last section: some engines keep the whole game there.
    let tail: [UInt8]

    static func read(_ url: URL) throws -> PeFile { try PeReader(url).read() }

    /// The biggest picture of the program's icon, a PNG or an .ico file, or nil if there is none.
    static func icon(_ url: URL) throws -> Data? { try PeReader(url).icon() }
}

/// Reads only headers and tables, so huge files are cheap. Input is untrusted.
private final class PeReader {
    private struct Section { let rva, rawSize, rawOffset: Int }
    private struct Resource { let id, offset: Int; let isFolder: Bool }

    private let file: FileHandle
    private let length: Int
    private var sections: [Section] = []
    private var headerSize = 0
    private var resources = 0

    init(_ url: URL) throws {
        file = try FileHandle(forReadingFrom: url)
        length = Int(try file.seekToEnd())
    }

    deinit { try? file.close() }

    func read() throws -> PeFile {
        guard length >= 64, try bytes(0, 2).u16(0) == 0x5a4d else { throw PeError("no MZ header") }
        let pe = try u32(0x3c)
        guard try u32(pe) == 0x4550 else { throw PeError("no PE header") }

        let coff = try bytes(pe + 4, 20)
        let optional = pe + 24, optionalSize = coff.u16(16)
        let plus: Bool
        switch try bytes(optional, 2).u16(0) {
        case 0x10b: plus = false
        case 0x20b: plus = true
        case let magic: throw PeError("unknown optional header \(magic)")
        }
        let directories = plus ? 112 : 96
        guard optionalSize >= directories else { throw PeError("optional header too small") }
        let header = try bytes(optional, optionalSize)
        let base = plus ? header.u32(24) | header.u32(28) << 32 : header.u32(28)
        headerSize = header.u32(60)
        let count = min(header.u32(directories - 4), (optionalSize - directories) / 8)
        func directory(_ index: Int) -> Int { index < count ? header.u32(directories + index * 8) : 0 }

        let table = try bytes(optional + optionalSize, coff.u16(2) * 40)
        sections = (0..<coff.u16(2)).map {
            Section(rva: table.u32($0 * 40 + 12), rawSize: table.u32($0 * 40 + 16), rawOffset: table.u32($0 * 40 + 20))
        }
        resources = directory(2)
        let end = sections.map { $0.rawOffset + $0.rawSize }.max() ?? length

        return PeFile(
            machine: coff.u16(0),
            isDll: coff.u16(18) & 0x2000 != 0,
            imports: try names(directory(1), size: 20, field: 12) { _, name in name },
            // Old linkers stored absolute addresses; bit 0 of the attributes marks relative ones.
            delayImports: try names(directory(13), size: 32, field: 4) { entry, name in entry.u32(0) & 1 != 0 ? name : name - base },
            clrFlags: directory(14) == 0 ? nil : try bytes(offset(directory(14)), 20).u32(16),
            tail: end < length ? [UInt8](try bytes(end, min(8, length - end))) : []
        )
    }

    func icon() throws -> Data? {
        _ = try read()
        // Windows shows the first icon group of a program.
        guard resources != 0, let first = try children(0, id: 14)?.first, let group = try contents(first), group.count >= 6 else { return nil }
        func width(_ at: Int) -> Int { let w = Int(group[at]); return w == 0 ? 256 : w }
        let entries = (0..<min(group.u16(4), (group.count - 6) / 14)).map { 6 + $0 * 14 }
        guard let best = entries.max(by: { (width($0), group.u16($0 + 6)) < (width($1), group.u16($1 + 6)) }),
              let icon = try children(0, id: 3)?.first(where: { $0.id == group.u16(best + 12) }),
              let image = try contents(icon) else { return nil }
        if image.starts(with: [0x89, 0x50, 0x4e, 0x47]) { return image }
        // The same entry as in the group, but pointing into this file instead of naming a resource.
        var ico = Data([0, 0, 1, 0, 1, 0]) + group[best..<best + 8]
        for number in [image.count, 22] { ico += withUnsafeBytes(of: UInt32(number).littleEndian) { Data($0) } }
        return ico + image
    }

    private func children(_ folder: Int) throws -> [Resource] {
        let at = try offset(resources + folder)
        let counts = try bytes(at, 16)
        let count = counts.u16(12) + counts.u16(14)
        let entries = try bytes(at + 16, count * 8)
        return (0..<count).map {
            let to = entries.u32($0 * 8 + 4)
            return Resource(id: entries.u32($0 * 8), offset: to & 0x7fff_ffff, isFolder: to >= 0x8000_0000)
        }
    }

    private func children(_ folder: Int, id: Int) throws -> [Resource]? {
        try children(folder).first { $0.id == id && $0.isFolder }.map { try children($0.offset) }
    }

    /// A resource in its first language.
    private func contents(_ item: Resource) throws -> Data? {
        guard let data = item.isFolder ? try children(item.offset).first : item, !data.isFolder else { return nil }
        let entry = try bytes(offset(resources + data.offset), 8)
        guard entry.u32(4) <= 4 << 20 else { throw PeError("icon is too big") }
        return try bytes(offset(entry.u32(0)), entry.u32(4))
    }

    private func names(_ rva: Int, size: Int, field: Int, address: (Data, Int) -> Int) throws -> [String] {
        guard rva != 0 else { return [] }
        var found: [String] = []
        for i in 0..<4096 {
            let entry = try bytes(offset(rva + i * size), size)
            let name = entry.u32(field)
            if name == 0 { return found }
            let text = try string(offset(address(entry, name))).lowercased()
            if !found.contains(text) { found.append(text) }
        }
        throw PeError("import table is not terminated")
    }

    private func offset(_ rva: Int) throws -> Int {
        if let s = sections.first(where: { rva >= $0.rva && rva - $0.rva < $0.rawSize }) { return rva - s.rva + s.rawOffset }
        guard rva >= 0, rva < headerSize else { throw PeError("address \(rva) is outside the file") }
        return rva
    }

    private func string(_ offset: Int) throws -> String {
        let data = try bytes(offset, min(260, max(0, length - offset)))
        guard let end = data.firstIndex(of: 0) else { throw PeError("DLL name is not terminated") }
        return String(decoding: data[..<end], as: UTF8.self)
    }

    /// Always starts at index 0.
    private func bytes(_ offset: Int, _ size: Int) throws -> Data {
        guard offset >= 0, size >= 0, offset <= length - size else { throw PeError("truncated file") }
        if size == 0 { return Data() }
        try file.seek(toOffset: UInt64(offset))
        guard let data = try file.read(upToCount: size), data.count == size else { throw PeError("truncated file") }
        return Data(data)
    }

    private func u32(_ offset: Int) throws -> Int { try bytes(offset, 4).u32(0) }
}

extension Data {
    fileprivate func u16(_ at: Int) -> Int { Int(self[at]) | Int(self[at + 1]) << 8 }
    fileprivate func u32(_ at: Int) -> Int { u16(at) | u16(at + 2) << 16 }
}
