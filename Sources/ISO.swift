import AppKit
import CryptoKit
import UniformTypeIdentifiers

struct Failure: LocalizedError {
    let message: String
    var errorDescription: String? { message }
    init(_ message: String) { self.message = message }
}
struct Entry { let path: String; let offset: UInt64; let size: UInt64 }
struct Expected: Codable { let sha256: String; let size: UInt64 }
let fm = FileManager.default
func digest(_ data: Data) -> String { SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined() }

// Read-only XDVDFS reader. Partition and all directory/file extents are bounded.
final class ISO {
    let handle: FileHandle
    let size: UInt64
    var partition: UInt64 = 0
    var files: [Entry] = []
    var directoryIDs = Set<UInt64>()
    var names = Set<String>()
    init(_ url: URL) throws {
        handle = try FileHandle(forReadingFrom: url)
        size = try handle.seekToEnd()
        var descriptor: Data?
        for offset: UInt64 in [0xFD90000, 0x18300000, 0x2080000, 0] {
            guard offset + 32 * 2048 + 2048 <= size else { continue }
            let d = try read(offset + 32 * 2048, 2048)
            if String(data: d.prefix(20), encoding: .ascii) == "MICROSOFT*XBOX*MEDIA" {
                partition = offset; descriptor = d; break
            }
        }
        guard let d = descriptor else { throw Failure("No compatible Xbox partition was found in this ISO.") }
        try directory(sector: u32(d, 20), length: u32(d, 24), prefix: "", depth: 0)
        guard !files.isEmpty else { throw Failure("The ISO contains no files.") }
    }
    deinit { try? handle.close() }
    func read(_ offset: UInt64, _ count: Int) throws -> Data {
        guard count >= 0, offset <= size, UInt64(count) <= size - offset else { throw Failure("A file extends beyond the bounds of the ISO.") }
        try handle.seek(toOffset: offset)
        guard let d = try handle.read(upToCount: count), d.count == count else { throw Failure("The ISO could not be read completely.") }
        return d
    }
    func u16(_ d: Data, _ p: Int) -> UInt32 { UInt32(d[p]) | UInt32(d[p+1]) << 8 }
    func u32(_ d: Data, _ p: Int) -> UInt32 { u16(d,p) | u16(d,p+2) << 16 }
    func directory(sector: UInt32, length: UInt32, prefix: String, depth: Int) throws {
        if length == 0 { return }
        let offset = partition + UInt64(sector) * 2048
        guard depth <= 32, length <= 64 * 1024 * 1024, directoryIDs.insert(offset).inserted else { throw Failure("Invalid or circular directory in the ISO.") }
        let d = try read(offset, Int(length))
        var stack = [0], visited = Set<Int>()
        while let p = stack.popLast() {
            guard p >= 0, p + 14 <= d.count, visited.insert(p).inserted else { throw Failure("Invalid ISO directory table.") }
            let left = u16(d,p), right = u16(d,p+2)
            if left == 0xFFFF { continue }
            let count = Int(d[p+13])
            guard count > 0, p + 14 + count <= d.count,
                  let name = String(data: d[(p+14)..<(p+14+count)], encoding: .utf8),
                  name != ".", name != "..", !name.contains("/"), !name.contains("\\"), !name.contains(":"), !name.contains("\0") else { throw Failure("Invalid file name in the ISO.") }
            let path = prefix + name
            guard names.insert(path.lowercased()).inserted, names.count <= 200000 else { throw Failure("Duplicate files or too many entries in the ISO.") }
            let start = u32(d,p+4), size = u32(d,p+8)
            if d[p+12] & 0x10 != 0 {
                try directory(sector: start, length: size, prefix: path + "/", depth: depth+1)
            } else {
                let location = partition + UInt64(start) * 2048
                guard location <= self.size, UInt64(size) <= self.size - location else { throw Failure("Truncated file in the ISO: \(path)") }
                files.append(Entry(path: path, offset: location, size: UInt64(size)))
            }
            if right != 0 { stack.append(Int(right)*4) }
            if left != 0 { stack.append(Int(left)*4) }
        }
    }
    func validate(_ expected: [String: Expected]) throws {
        for (name, value) in expected {
            guard let e = files.first(where: { $0.path.lowercased() == name }), e.size == value.size,
                  digest(try read(e.offset, Int(e.size))) == value.sha256 else {
                throw Failure("This edition does not match the compatible build (\(name)). Use the supported Xbox 360 edition of Dead Rising.")
            }
        }
    }
    func extract(to destination: URL, canonicalNames: [String: String] = [:], progress: (Double, String) -> Void) throws {
        let total = files.reduce(UInt64(0)) { $0 + $1.size }
        var done: UInt64 = 0
        try fm.createDirectory(at: destination, withIntermediateDirectories: true)
        for e in files {
            let output = destination.appendingPathComponent(canonicalNames[e.path.lowercased()] ?? e.path)
            try fm.createDirectory(at: output.deletingLastPathComponent(), withIntermediateDirectories: true)
            guard fm.createFile(atPath: output.path, contents: nil) else { throw Failure("Could not create \(e.path).") }
            let writer = try FileHandle(forWritingTo: output)
            do {
                var copied: UInt64 = 0
                while copied < e.size {
                    let n = Int(min(UInt64(1024*1024), e.size-copied))
                    try writer.write(contentsOf: read(e.offset+copied, n))
                    copied += UInt64(n); done += UInt64(n)
                    progress(Double(done)/Double(max(total,1)), e.path)
                }
                try writer.close()
            } catch { try? writer.close(); throw error }
        }
    }
}

