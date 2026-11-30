import Foundation

/// Reads the files in a zip archive, as fonts are often downloaded: stored or deflated entries, from the central
/// directory. Foundation has no unzip on iOS, and this needs no more than that.
nonisolated struct ZipArchive {
    enum Failure: Error {
        /// Not a zip archive, or a broken one.
        case unreadable
        /// A zip64 archive, which only archives over 4 GB, or of more than 65,535 files, need.
        case tooLarge
    }

    struct Entry {
        /// Its path in the archive, like "Inter/Inter-Regular.ttf".
        let path: String
        fileprivate let method: Int
        fileprivate let flags: Int
        fileprivate let compressedSize: Int
        fileprivate let size: Int
        fileprivate let localHeader: Int

        var name: String { path.split(separator: "/").last.map(String.init) ?? path }
        var isDirectory: Bool { path.hasSuffix("/") }
        var isEncrypted: Bool { flags & 1 != 0 }
    }

    private let data: Data
    let entries: [Entry]

    /// Whether the data starts as a zip archive does, whatever its file is called.
    static func isArchive(_ data: Data) -> Bool {
        data.starts(with: [0x50, 0x4B, 0x03, 0x04]) || data.starts(with: [0x50, 0x4B, 0x05, 0x06])
    }

    init(_ data: Data) throws(Failure) {
        self.data = data
        let reader = Reader(data: data)
        // The end of central directory record, its last 22 bytes but for a comment of up to 65,535.
        let earliest = max(0, data.count - 22 - 0xFFFF)
        guard data.count >= 22,
              let end = stride(from: data.count - 22, through: earliest, by: -1)
                .first(where: { reader.u32($0) == 0x0605_4B50 }),
              let count = reader.u16(end + 10), let start = reader.u32(end + 16) else { throw .unreadable }
        guard count != 0xFFFF, start != 0xFFFF_FFFF else { throw .tooLarge }
        var entries: [Entry] = []
        var offset = start
        for _ in 0..<count {
            guard reader.u32(offset) == 0x0201_4B50, let flags = reader.u16(offset + 8),
                  let method = reader.u16(offset + 10), let compressedSize = reader.u32(offset + 20),
                  let size = reader.u32(offset + 24), let nameLength = reader.u16(offset + 28),
                  let extraLength = reader.u16(offset + 30), let commentLength = reader.u16(offset + 32),
                  let localHeader = reader.u32(offset + 42),
                  let nameBytes = reader.bytes(offset + 46, nameLength) else { throw .unreadable }
            guard compressedSize != 0xFFFF_FFFF, size != 0xFFFF_FFFF, localHeader != 0xFFFF_FFFF else {
                throw .tooLarge
            }
            // UTF-8 when the archiver says so; otherwise code page 437, which agrees with it for ASCII names.
            let path = String(bytes: nameBytes, encoding: flags & 0x800 != 0 ? .utf8 : .isoLatin1)
                ?? String(bytes: nameBytes, encoding: .isoLatin1) ?? ""
            entries.append(Entry(path: path, method: method, flags: flags, compressedSize: compressedSize,
                                 size: size, localHeader: localHeader))
            offset += 46 + nameLength + extraLength + commentLength
        }
        self.entries = entries
    }

    /// The entry's contents, or nil for one that's encrypted, compressed some way other than deflate, or broken.
    func contents(of entry: Entry) -> Data? {
        let reader = Reader(data: data)
        guard !entry.isEncrypted, reader.u32(entry.localHeader) == 0x0403_4B50,
              let nameLength = reader.u16(entry.localHeader + 26),
              let extraLength = reader.u16(entry.localHeader + 28) else { return nil }
        let start = data.startIndex + entry.localHeader + 30 + nameLength + extraLength
        guard start + entry.compressedSize <= data.endIndex else { return nil }
        let stored = data[start..<start + entry.compressedSize]
        let contents: Data?
        switch entry.method {
        case 0:
            contents = Data(stored)
        case 8:
            // Compression's zlib is raw deflate, as zip stores it.
            contents = try? (Data(stored) as NSData).decompressed(using: .zlib) as Data
        default:
            contents = nil
        }
        return contents?.count == entry.size ? contents : nil
    }

    /// Little-endian reads that return nil past the end, rather than trapping on a broken archive.
    private struct Reader {
        let data: Data

        func u16(_ offset: Int) -> Int? {
            bytes(offset, 2).map { Int($0[0]) | Int($0[1]) << 8 }
        }

        func u32(_ offset: Int) -> Int? {
            bytes(offset, 4).map { Int($0[0]) | Int($0[1]) << 8 | Int($0[2]) << 16 | Int($0[3]) << 24 }
        }

        func bytes(_ offset: Int, _ count: Int) -> [UInt8]? {
            guard offset >= 0, count >= 0, offset + count <= data.count else { return nil }
            let start = data.startIndex + offset
            return Array(data[start..<start + count])
        }
    }
}
