import Darwin
import Foundation

struct GameInstallation {
    let home: URL
    let expectedFiles: [String: UInt64]
    var game: URL { home.appendingPathComponent("Game", isDirectory: true) }

    static func bundledFiles() -> [String: UInt64] {
        guard let url = Bundle.main.url(forResource: "GameFiles", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let files = try? JSONDecoder().decode([String: UInt64].self, from: data) else { return [:] }
        return files
    }

    func verify(_ folder: URL) throws {
        guard !expectedFiles.isEmpty else { throw Failure("The installation manifest is missing.") }
        for (path, size) in expectedFiles.sorted(by: { $0.key < $1.key }) {
            let file = folder.appendingPathComponent(path)
            let values = try? file.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey])
            guard values?.isRegularFile == true, values?.isSymbolicLink == false,
                  values?.fileSize == Int(size) else {
                throw Failure("Missing or incomplete game file: \(path). Import a complete copy of the game.")
            }
        }
        let entry = folder.appendingPathComponent("default.xex")
        guard digest(try Data(contentsOf: entry, options: .mappedIfSafe)) == LaunchPlan.gameHash else {
            throw Failure("This copy does not match the supported Dead Rising executable.")
        }
    }

    enum Source: Sendable {
        case folder(URL)
        case iso(URL)
    }

    func install(from source: Source, progress: (Double?) -> Void) throws {
        try fm.createDirectory(at: home, withIntermediateDirectories: true)
        let staged = home.appendingPathComponent(".game-import-\(UUID().uuidString)")
        defer { try? fm.removeItem(at: staged) }

        switch source {
        case .folder(let folder):
            let root = folder.resolvingSymlinksInPath().standardizedFileURL
            let destination = game.resolvingSymlinksInPath().standardizedFileURL
            try verify(root)
            if root.path == destination.path { return }
            let homePath = home.resolvingSymlinksInPath().standardizedFileURL.path
            guard root.path != homePath, !homePath.hasPrefix(root.path + "/") else {
                throw Failure("Select the extracted game folder itself.")
            }
            try fm.createDirectory(at: staged, withIntermediateDirectories: false)
            for (index, path) in expectedFiles.keys.sorted().enumerated() {
                let file = root.appendingPathComponent(path)
                guard file.resolvingSymlinksInPath().path == file.path else {
                    throw Failure("Linked game files are unsupported: \(path).")
                }
                let target = staged.appendingPathComponent(path)
                try fm.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
                try fm.copyItem(at: file, to: target)
                progress(Double(index + 1) / Double(expectedFiles.count))
            }
        case .iso(let image):
            let iso = try ISO(image)
            let entries = Dictionary(uniqueKeysWithValues: iso.files.map { ($0.path.lowercased(), $0.size) })
            for (path, size) in expectedFiles.sorted(by: { $0.key < $1.key }) {
                guard entries[path.lowercased()] == size else {
                    throw Failure("The ISO is missing a complete copy of \(path).")
                }
            }
            guard let entry = iso.files.first(where: { $0.path.lowercased() == "default.xex" }),
                  entry.size <= 64 * 1024 * 1024,
                  digest(try iso.read(entry.offset, Int(entry.size))) == LaunchPlan.gameHash else {
                throw Failure("This ISO does not contain the compatible game executable.")
            }
            let canonicalNames = Dictionary(uniqueKeysWithValues: expectedFiles.keys.map { ($0.lowercased(), $0) })
            try iso.extract(to: staged, canonicalNames: canonicalNames) { ratio, _ in progress(ratio) }
        }

        progress(nil)
        try verify(staged)
        if fm.fileExists(atPath: game.path) {
            // Swap the validated directory atomically. The previous install stays
            // usable if the copy or verification fails.
            let result = renameatx_np(AT_FDCWD, staged.path, AT_FDCWD, game.path, UInt32(RENAME_SWAP))
            guard result == 0 else {
                throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
            }
        } else {
            try fm.moveItem(at: staged, to: game)
        }
    }
}
