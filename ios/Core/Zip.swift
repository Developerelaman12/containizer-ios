import Foundation
import zlib

/// An archive with a game, as sites give it. Input is untrusted.
final class Zip {
    enum Trouble: Error, Equatable {
        /// Not an archive, or only a part of one.
        case broken
        case password
        /// Packed in a way that only some programs know.
        case unknownPacking
    }

    private struct Entry {
        /// Where the file goes, without anything that leads out of the folder.
        let path: [String]
        let isFolder: Bool
        let method, crc, packed, size, offset: Int
    }

    /// Of all files when they are unpacked.
    var size: Int { entries.reduce(0) { $0 + $1.size } }

    private let file: FileHandle
    private let length: Int
    private var entries: [Entry] = []

    init(_ url: URL) throws {
        file = try FileHandle(forReadingFrom: url)
        length = Int(try file.seekToEnd())
        try readList()
    }

    deinit { try? file.close() }

    /// `progress` is told how many bytes are ready. Stops when its task is cancelled.
    func unpack(to folder: URL, progress: (Int) -> Void = { _ in }) throws {
        guard !entries.contains(where: { ![0, 8].contains($0.method) }) else { throw Trouble.unknownPacking }
        let files = FileManager.default
        var ready = 0
        for entry in entries {
            let target = entry.path.reduce(folder) { $0.appendingPathComponent($1) }
            try files.createDirectory(at: entry.isFolder ? target : target.deletingLastPathComponent(), withIntermediateDirectories: true)
            guard !entry.isFolder else { continue }
            guard files.createFile(atPath: target.path, contents: nil) else { throw CocoaError(.fileWriteUnknown) }
            let output = try FileHandle(forWritingTo: target)
            defer { try? output.close() }
            try unpack(entry) { part in
                try Task.checkCancellation()
                try output.write(contentsOf: part)
                ready += part.count
                progress(ready)
            }
        }
    }

    // MARK: One file

    private func unpack(_ entry: Entry, _ write: (Data) throws -> Void) throws {
        let head = try bytes(entry.offset, 30)
        guard head.number(0, 4) == 0x0403_4b50 else { throw Trouble.broken }
        var from = entry.offset + 30 + head.number(26, 2) + head.number(28, 2), left = entry.packed
        var written = 0, sum = crc32(0, nil, 0)

        /// Nil at the end.
        func next() throws -> Data? {
            guard left > 0 else { return nil }
            let part = try bytes(from, min(left, 1 << 18))
            from += part.count
            left -= part.count
            return part
        }
        func give(_ part: Data) throws {
            guard !part.isEmpty else { return }
            written += part.count
            // More than was promised: such a file could fill the whole phone.
            guard written <= entry.size else { throw Trouble.broken }
            sum = part.withUnsafeBytes { crc32(sum, $0.bindMemory(to: UInt8.self).baseAddress, uInt(part.count)) }
            try write(part)
        }

        if entry.method == 0 {
            while let part = try next() { try give(part) }
        } else {
            try inflate(next, give)
        }
        guard written == entry.size, Int(sum) == entry.crc else { throw Trouble.broken }
    }

    private func inflate(_ next: () throws -> Data?, _ give: (Data) throws -> Void) throws {
        var stream = z_stream()
        // Below zero: without a header, as in every ZIP.
        guard inflateInit2_(&stream, -MAX_WBITS, ZLIB_VERSION, Int32(MemoryLayout<z_stream>.size)) == Z_OK else { throw Trouble.broken }
        defer { inflateEnd(&stream) }
        var room = Data(count: 1 << 20)
        var state = Z_OK
        while state != Z_STREAM_END {
            guard var part = try next() else { throw Trouble.broken }
            var taken = 0
            repeat {
                let wanted = part.count - taken, free = room.count
                state = part.withUnsafeMutableBytes { input in
                    room.withUnsafeMutableBytes { output in
                        stream.next_in = input.bindMemory(to: UInt8.self).baseAddress! + taken
                        stream.avail_in = uInt(wanted)
                        stream.next_out = output.bindMemory(to: UInt8.self).baseAddress
                        stream.avail_out = uInt(free)
                        return zlib.inflate(&stream, Z_NO_FLUSH)
                    }
                }
                guard state == Z_OK || state == Z_STREAM_END || state == Z_BUF_ERROR else { throw Trouble.broken }
                taken = part.count - Int(stream.avail_in)
                try give(room.prefix(free - Int(stream.avail_out)))
                // A full room means that there may be more to take out.
            } while state != Z_STREAM_END && (taken < part.count || stream.avail_out == 0)
        }
    }

    // MARK: The list at the end of the archive

    private func readList() throws {
        // A comment may follow the last record.
        let most = min(length, 22 + 0xffff)
        let tail = try bytes(length - most, most)
        guard let at = stride(from: tail.count - 22, through: 0, by: -1).first(where: { tail.number($0, 4) == 0x0605_4b50 }) else { throw Trouble.broken }
        var end = length - most + at
        var count = tail.number(at + 10, 2), size = tail.number(at + 12, 4), start = tail.number(at + 16, 4)
        if count == 0xffff || size == 0xffff_ffff || start == 0xffff_ffff, end >= 20 {
            let link = try bytes(end - 20, 20)
            if link.number(0, 4) == 0x0706_4b50 {
                end = link.number(8, 8)
                let big = try bytes(end, 56)
                guard big.number(0, 4) == 0x0606_4b50 else { throw Trouble.broken }
                (count, size, start) = (big.number(32, 8), big.number(40, 8), big.number(48, 8))
            }
        }
        // Something may lie before the archive, a program that unpacks it for example.
        guard size <= 1 << 28, size <= end, start <= end - size else { throw Trouble.broken }
        let shift = end - size - start
        let list = try bytes(end - size, size)

        var found: [(name: Data, isText: Bool, entry: (String) -> Entry?)] = []
        var next = 0
        for _ in 0..<count {
            guard next + 46 <= list.count, list.number(next, 4) == 0x0201_4b50 else { throw Trouble.broken }
            let flags = list.number(next + 8, 2), method = list.number(next + 10, 2), crc = list.number(next + 16, 4)
            var packed = list.number(next + 20, 4), size = list.number(next + 24, 4), offset = list.number(next + 42, 4)
            let nameEnd = next + 46 + list.number(next + 28, 2), extraEnd = nameEnd + list.number(next + 30, 2)
            let mode = list.number(next + 38, 4) >> 16
            guard extraEnd <= list.count else { throw Trouble.broken }
            guard flags & 1 == 0 else { throw Trouble.password }
            var name = Data(list[next + 46..<nameEnd]), isText = flags & 0x800 != 0
            next = extraEnd + list.number(next + 32, 2)

            var extra = nameEnd
            while extra + 4 <= extraEnd {
                let kind = list.number(extra, 2), length = list.number(extra + 2, 2), body = extra + 4
                extra = body + length
                guard extra <= extraEnd else { break }
                if kind == 1 {
                    // Only the numbers that had no room before are here.
                    var at = body
                    func big(_ value: inout Int) throws {
                        guard value == 0xffff_ffff else { return }
                        guard at + 8 <= extra else { throw Trouble.broken }
                        value = list.number(at, 8)
                        at += 8
                    }
                    try big(&size)
                    try big(&packed)
                    try big(&offset)
                } else if kind == 0x7075, length > 5 {
                    // The same name once more, in Unicode.
                    name = Data(list[body + 5..<extra])
                    isText = true
                }
            }
            guard packed <= length, offset <= length, size <= 1 << 40 else { throw Trouble.broken }
            // A link could lead out of the folder, and Windows games have none.
            guard mode & 0xf000 != 0xa000 else { continue }
            found.append((name, isText, { name in
                // Some programs for Windows write the path their own way.
                let whole = name.replacingOccurrences(of: "\\", with: "/")
                let path = whole.split(separator: "/").map(String.init).filter { $0 != "." }
                guard !path.isEmpty, !path.contains(".."), !path.contains(where: { $0.contains("\0") }), path[0] != "__MACOSX" else { return nil }
                return Entry(path: path, isFolder: whole.hasSuffix("/"), method: method, crc: crc, packed: packed, size: size, offset: offset + shift)
            }))
        }
        let old = OldNames(found.filter { !$0.isText }.map(\.name))
        entries = found.compactMap { $0.entry($0.isText ? String(decoding: $0.name, as: UTF8.self) : old.read($0.name)) }
    }

    private func bytes(_ from: Int, _ count: Int) throws -> Data {
        guard from >= 0, count >= 0, from <= length - count else { throw Trouble.broken }
        guard count > 0 else { return Data() }
        try file.seek(toOffset: UInt64(from))
        guard let data = try file.read(upToCount: count), data.count == count else { throw Trouble.broken }
        return data
    }
}

/// Old programs wrote names in the letters of their own country and did not say which.
struct OldNames {
    private enum Letters { case unicode, russian, japanese }
    private let letters: Letters

    /// Decides by all names of an archive together.
    init(_ names: [Data]) {
        let high = Set(names.joined().filter { $0 >= 0x80 })
        let small = high.filter { (0xa0...0xaf).contains($0) || (0xe0...0xf1).contains($0) }
        if names.allSatisfy({ String(data: $0, encoding: .utf8) != nil }) {
            letters = .unicode
        } else if !small.isEmpty, small.count + high.filter({ $0 < 0xa0 }).count == high.count {
            // Russian words have small letters, and nothing but letters.
            letters = .russian
        } else {
            letters = names.allSatisfy { String(data: $0, encoding: .shiftJIS) != nil } ? .japanese : .russian
        }
    }

    func read(_ name: Data) -> String {
        switch letters {
        case .unicode: return String(decoding: name, as: UTF8.self)
        case .japanese: return String(data: name, encoding: .shiftJIS) ?? ""
        case .russian: return String(name.map { $0 < 0x80 ? Character(UnicodeScalar($0)) : Self.dos[Int($0) - 0x80] })
        }
    }

    /// The upper half of code page 866.
    private static let dos = Array(
        "АБВГДЕЖЗИЙКЛМНОПРСТУФХЦЧШЩЪЫЬЭЮЯабвгдежзийклмноп░▒▓│┤╡╢╖╕╣║╗╝╜╛┐└┴┬├─┼╞╟╚╔╩╦╠═╬╧╨╤╥╙╘╒╓╫╪┘┌█▄▌▐▀рстуфхцчшщъыьэюяЁёЄєЇїЎў°∙·√№¤■\u{a0}")
}

private extension Data {
    /// A little-endian number. Those that would not fit are taken for a very large one.
    func number(_ at: Int, _ count: Int) -> Int {
        let start = startIndex + at
        return Int(clamping: (0..<count).reversed().reduce(UInt64(0)) { $0 << 8 | UInt64(self[start + $1]) })
    }
}
