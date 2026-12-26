import Foundation
import zlib

/// Makes an archive, also a wrong one.
struct ZipBuilder {
    private var data: Data
    private var list = Data()
    private var count = 0

    /// `before` lies in front of the archive.
    init(before: Data = Data()) { data = before }

    /// `size` is what the archive says about the file, if not the truth.
    mutating func add(
        _ name: Data, _ body: Data = Data(), packed: Bool = false, flags: Int = 0, method: Int? = nil, mode: Int = 0, size: Int? = nil, big: Bool = false,
        extra: Data = Data()
    ) {
        let start = data.count, content = packed ? deflated(body) : body, size = size ?? body.count, method = method ?? (packed ? 8 : 0)
        let sum = body.withUnsafeBytes { Int(crc32(0, $0.bindMemory(to: UInt8.self).baseAddress, uInt(body.count))) }
        data += numbers((0x0403_4b50, 4), (20, 2), (flags, 2), (method, 2), (0, 4), (sum, 4), (content.count, 4), (size, 4), (name.count, 2), (3, 2))
        data += name
        // What follows the name may differ from the list at the end.
        data += Data([1, 2, 3])
        data += content
        var extra = extra
        if big { extra += numbers((1, 2), (24, 2), (size, 8), (content.count, 8), (start, 8)) }
        list += numbers((0x0201_4b50, 4), (0x0314, 2), (20, 2), (flags, 2), (method, 2), (0, 4), (sum, 4))
        list += numbers((big ? 0xffff_ffff : content.count, 4), (big ? 0xffff_ffff : size, 4), (name.count, 2), (extra.count, 2), (0, 2), (0, 2), (0, 2))
        list += numbers((mode << 16, 4), (big ? 0xffff_ffff : start, 4))
        list += name
        list += extra
        count += 1
    }

    mutating func add(_ name: String, _ body: Data = Data(), packed: Bool = false) { add(Data(name.utf8), body, packed: packed, flags: 0x800) }

    func done(big: Bool = false, comment: String = "") -> Data {
        let none = 0xffff_ffff
        var end = data + list
        if big {
            end += numbers((0x0606_4b50, 4), (44, 8), (45, 2), (45, 2), (0, 4), (0, 4), (count, 8), (count, 8), (list.count, 8), (data.count, 8))
            end += numbers((0x0706_4b50, 4), (0, 4), (data.count + list.count, 8), (1, 4))
        }
        let few = big ? 0xffff : count
        end += numbers((0x0605_4b50, 4), (0, 2), (0, 2), (few, 2), (few, 2), (big ? none : list.count, 4), (big ? none : data.count, 4))
        end += numbers((comment.utf8.count, 2))
        return end + Data(comment.utf8)
    }

    private func deflated(_ body: Data) -> Data {
        var stream = z_stream()
        deflateInit2_(&stream, 9, Z_DEFLATED, -MAX_WBITS, 8, Z_DEFAULT_STRATEGY, ZLIB_VERSION, Int32(MemoryLayout<z_stream>.size))
        defer { deflateEnd(&stream) }
        var result = Data(count: Int(deflateBound(&stream, uLong(body.count))) + 16), body = body
        let (from, room) = (uInt(body.count), uInt(result.count))
        body.withUnsafeMutableBytes { input in
            result.withUnsafeMutableBytes { output in
                stream.next_in = input.bindMemory(to: UInt8.self).baseAddress
                stream.avail_in = from
                stream.next_out = output.bindMemory(to: UInt8.self).baseAddress
                stream.avail_out = room
                deflate(&stream, Z_FINISH)
            }
        }
        return result.prefix(result.count - Int(stream.avail_out))
    }
}
