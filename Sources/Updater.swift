import AppKit
import CryptoKit

struct UpdateManifest: Codable {
    let version: String
    let build: Int
    let url: String
    let sha256: String
    let size: Int
    let minimumSystem: String
    let notes: String
}
struct SignedUpdate: Codable { let payload: String; let signature: String }
struct ReleaseResponse: Decodable {
    struct Asset: Decodable { let name: String; let browser_download_url: String }
    let assets: [Asset]
}
enum Updates {
    static var repository: String {
        Bundle.main.object(forInfoDictionaryKey: "DRUpdateRepository") as? String ?? ""
    }
    static var available: Bool {
        repository.split(separator: "/", omittingEmptySubsequences: false).count == 2 &&
        repository.range(of: #"^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$"#, options: .regularExpression) != nil &&
        Bundle.main.url(forResource: "update-public-key", withExtension: "txt") != nil
    }
    static func newer(_ build: Int, than current: String) -> Bool { build > (Int(current) ?? 0) }
    static func verified(_ data: Data, publicKey: Data, repository: String = Updates.repository) throws -> UpdateManifest {
        let signed = try JSONDecoder().decode(SignedUpdate.self,from:data)
        guard let payload = Data(base64Encoded:signed.payload), let signature = Data(base64Encoded:signed.signature),
              try Curve25519.Signing.PublicKey(rawRepresentation:publicKey).isValidSignature(signature,for:payload) else { throw Failure("The update signature is invalid.") }
        let m = try JSONDecoder().decode(UpdateManifest.self,from:payload)
        guard let url = URL(string:m.url), url.scheme == "https", url.host == "github.com",
              !repository.isEmpty, url.path.hasPrefix("/\(repository)/releases/download/"), m.sha256.count == 64,
              m.sha256.allSatisfy({ $0.isHexDigit }), m.size > 0, m.size <= 1024*1024*1024 else { throw Failure("Invalid update manifest.") }
        return m
    }
    static func fetch(_ url: URL, limit: Int) async throws -> Data {
        var request = URLRequest(url:url); request.timeoutInterval = 12
        request.setValue("Dead-Rising-Launcher",forHTTPHeaderField:"User-Agent")
        let (data,response) = try await URLSession.shared.data(for:request)
        guard let http = response as? HTTPURLResponse, http.statusCode == 200, data.count <= limit else { throw Failure("GitHub could not deliver the update.") }
        return data
    }
    static func latest() async throws -> UpdateManifest? {
        guard available, let api = URL(string: "https://api.github.com/repos/\(repository)/releases/latest") else {
            throw Failure("This build does not have an update channel.")
        }
        let bytes = try await fetch(api,limit:1024*1024)
        let release = try JSONDecoder().decode(ReleaseResponse.self,from:bytes)
        guard let asset = release.assets.first(where:{$0.name == "update.json"}),
              let url = URL(string:asset.browser_download_url), url.scheme == "https",url.host == "github.com",
              !repository.isEmpty, url.path.hasPrefix("/\(repository)/releases/download/") else { return nil }
        let data = try await fetch(url,limit:128*1024)
        guard let keyURL = Bundle.main.url(forResource:"update-public-key",withExtension:"txt"),
              let key = Data(base64Encoded:try String(contentsOf:keyURL,encoding:.utf8).trimmingCharacters(in:.whitespacesAndNewlines)) else { throw Failure("The update verification key is missing.") }
        return try verified(data,publicKey:key)
    }
    static func run(_ executable: String, _ arguments: [String]) throws {
        let p = Process(); p.executableURL = URL(fileURLWithPath:executable); p.arguments = arguments
        let output = Pipe(); p.standardOutput = output; p.standardError = output
        try p.run()
        let result = output.fileHandleForReading.readDataToEndOfFile(); p.waitUntilExit()
        guard p.terminationStatus == 0 else { throw Failure(String(data:result,encoding:.utf8) ?? "Could not prepare the update.") }
    }
    static func stage(_ m: UpdateManifest, progress: @escaping (Double,String)->Void) async throws -> URL {
        let root = fm.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/Dead Rising Recompiled/Updates/"+UUID().uuidString)
        try fm.createDirectory(at:root,withIntermediateDirectories:true)
        do {
            progress(0,"Downloading version \(m.version)…")
            var request = URLRequest(url:URL(string:m.url)!); request.timeoutInterval = 120
            let (temporary,response) = try await URLSession.shared.download(for:request)
            defer { try? fm.removeItem(at:temporary) }
            guard (response as? HTTPURLResponse)?.statusCode == 200,
                  try temporary.resourceValues(forKeys:[.fileSizeKey]).fileSize == m.size else { throw Failure("The download is incomplete.") }
            progress(75,"Verifying signature and download…")
            let data = try Data(contentsOf:temporary,options:.mappedIfSafe)
            guard digest(data) == m.sha256 else { throw Failure("The download does not match the signed release.") }
            let zip = root.appendingPathComponent("update.zip"); try fm.moveItem(at:temporary,to:zip)
            let extracted = root.appendingPathComponent("Extracted")
            // Only a release signed by the pinned maintainer key can reach extraction.
            try run("/usr/bin/ditto",["-x","-k",zip.path,extracted.path])
            let app = extracted.appendingPathComponent("Dead Rising Recompiled.app")
            guard let bundle = Bundle(url:app),bundle.bundleIdentifier == Bundle.main.bundleIdentifier,
                  (bundle.object(forInfoDictionaryKey:"CFBundleVersion") as? String) == String(m.build) else { throw Failure("The downloaded app does not match this update.") }
            try run("/usr/bin/codesign",["--verify","--deep","--strict",app.path])
            progress(100,"Update verified. Preparing to restart…")
            return app
        } catch { try? fm.removeItem(at:root); throw error }
    }
}
