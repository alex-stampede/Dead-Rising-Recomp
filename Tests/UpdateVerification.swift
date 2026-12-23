import CryptoKit
import Foundation

@main
struct UpdateVerification {
    static func main() throws {
        let repo = "example/dead-rising"
        let signingKey = Curve25519.Signing.PrivateKey()
        let manifest = UpdateManifest(version: "0.1.1", build: 2,
                                      url: "https://github.com/\(repo)/releases/download/v0.1.1/update.zip",
                                      sha256: String(repeating: "9", count: 64), size: 512,
                                      minimumSystem: "13.3", notes: "Fixture local")
        let payload = try JSONEncoder().encode(manifest)
        let signature = try signingKey.signature(for: payload)
        let valid = try JSONEncoder().encode(SignedUpdate(payload: payload.base64EncodedString(),
                                                          signature: signature.base64EncodedString()))
        let key = signingKey.publicKey.rawRepresentation
        let parsed = try Updates.verified(valid, publicKey: key, repository: repo)
        precondition(parsed.build == 2 && Updates.newer(parsed.build, than: "1"))
        precondition(!Updates.newer(parsed.build, than: "2"))
        precondition((try? Updates.verified(valid, publicKey: key, repository: "example/grfs")) == nil)
        let otherKey = Curve25519.Signing.PrivateKey().publicKey.rawRepresentation
        precondition((try? Updates.verified(valid, publicKey: otherKey, repository: repo)) == nil)
        var modified = payload
        modified.append(32)
        let invalid = try JSONEncoder().encode(SignedUpdate(payload: modified.base64EncodedString(),
                                                            signature: signature.base64EncodedString()))
        precondition((try? Updates.verified(invalid, publicKey: key, repository: repo)) == nil)
        print("Actualizador: firma, canal, versión y rechazo de cambios verificados.")
    }
}
