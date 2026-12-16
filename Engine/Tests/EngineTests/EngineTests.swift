import XCTest
import ZIPFoundation
@testable import Engine

final class EngineTests: XCTestCase {
    func testInvalidFiles() throws {
        XCTAssertThrowsError(try Profile(Data("invalid".utf8)))
        XCTAssertThrowsError(try PackageInfo(URL(fileURLWithPath: "/missing.ipa")))
    }

    func testDeviceFixture() throws {
        guard let path = ProcessInfo.processInfo.environment["SIGN_FIXTURE"] else {
            throw XCTSkip("Use Scripts/Test.sh to generate temporary credentials")
        }
        let dir = URL(fileURLWithPath: path)
        let input = dir.appendingPathComponent("Demo.ipa")
        let output = dir.appendingPathComponent("signed.ipa")
        let identity = try Data(contentsOf: dir.appendingPathComponent("test.p12"))
        let data = try Data(contentsOf: dir.appendingPathComponent("test.mobileprovision"))
        let profile = try Profile(data)
        let app = try PackageInfo(input)
        XCTAssertEqual(app.identifier, "com.example.Demo")
        XCTAssertNil(profile.issue(for: app.identifier))
        XCTAssertNotNil(profile.issue(for: "org.example.Demo"))
        func sign(_ password: String) throws {
            try Signing.run(ipa: input, identity: identity, password: password, profile: data, output: output)
        }
        XCTAssertThrowsError(try sign("wrong"))
        XCTAssertFalse(FileManager.default.fileExists(atPath: output.path))
        try sign("temporary")
        let archive = try Archive(url: output, accessMode: .read)
        XCTAssertNotNil(archive["Payload/Demo.app/_CodeSignature/CodeResources"])
        XCTAssertNotNil(archive["Payload/Demo.app/embedded.mobileprovision"])
        XCTAssertTrue(archive.allSatisfy { $0.path.hasPrefix("Payload/") })
        XCTAssertEqual(try PackageInfo(output).identifier, app.identifier)
    }
}

extension EngineTests {
    func testBundleReplacement() throws {
        guard let path = ProcessInfo.processInfo.environment["SIGN_FIXTURE"] else { throw XCTSkip("Run Scripts/Test.sh") }
        let dir = URL(fileURLWithPath: path)
        func file(_ name: String) -> URL { dir.appendingPathComponent(name) }
        func profile(_ name: String) throws -> Data { try Data(contentsOf: file(name + ".mobileprovision")) }
        let key = try Data(contentsOf: file("test.p12"))
        let exact = try Profile(profile("exact"))
        let target = ProcessInfo.processInfo.environment["TEST_TARGET_ID"] ?? "org.example.Replacement"
        let cpu = ProcessInfo.processInfo.environment["CPU_FIXTURE"].map { URL(fileURLWithPath: $0) }
        let input = cpu ?? file("Demo.ipa")
        let old = try PackageInfo(input).identifier
        if cpu != nil { XCTAssertEqual(old, "com.koptii.CPUProMax") }
        XCTAssertEqual(exact.automaticID(for: old), target)
        XCTAssertNotNil(exact.issue(for: old))
        XCTAssertNil(exact.issue(for: target))
        XCTAssertThrowsError(try Signing.run(ipa: input, identity: key, password: "temporary",
                                            profile: profile("exact"), output: file("exact.ipa"), bundleID: old))
        try Signing.run(ipa: input, identity: key, password: "temporary",
                        profile: profile("exact"), output: file("exact.ipa"))
        XCTAssertEqual(try PackageInfo(file("exact.ipa")).identifier, target)
        XCTAssertEqual(try PackageInfo(input).identifier, old)

        let wildcard = try Profile(profile("test"))
        XCTAssertEqual(wildcard.automaticID(for: "org.test.Demo"), "com.example.Demo")
        XCTAssertEqual(wildcard.automaticID(for: "com.example.Mine"), "com.example.Mine")
        XCTAssertEqual(try Profile(profile("all")).automaticID(for: old), old)
        XCTAssertEqual(try Profile(profile("expired")).automaticID(for: old), old)
        XCTAssertNotNil(try Profile(profile("expired")).issue(for: old))
        for bad in ["", "com.example.*", "com.example.", "com.example..Bad", "com.example.a/b", "com.examples.Demo"] {
            XCTAssertNotNil(wildcard.issue(for: bad))
        }
        let widget = file("Widget.ipa")
        for (name, id, reason) in [("exact", target, "Widget"), ("limited", "com.example.New", "groups"),
                                   ("other", "com.example.New", "certificate"), ("test", "org.bad", "match")] {
            XCTAssertThrowsError(try Signing.run(ipa: widget, identity: key, password: "temporary",
                profile: profile(name), output: file("bad.ipa"), bundleID: id)) { error in
                XCTAssertTrue(error.localizedDescription.contains(reason), error.localizedDescription)
            }
            XCTAssertFalse(FileManager.default.fileExists(atPath: file("bad.ipa").path))
        }
        try Signing.run(ipa: widget, identity: key, password: "temporary", profile: profile("test"),
                        output: file("custom.ipa"), bundleID: "com.example.New")
        let extracted = file("check")
        try FileManager.default.unzipItem(at: file("custom.ipa"), to: extracted)
        for (path, id) in [("Demo", "com.example.New"), ("PlugIns/Widget.appex/Widget", "com.example.New.Widget")] {
            let exe = extracted.appendingPathComponent("Payload/Demo.app/" + path)
            let rights = try Executable.permissions(exe)
            XCTAssertEqual(rights["application-identifier"] as? String, "EXAMPLE123." + id)
            XCTAssertEqual(rights["com.apple.security.application-groups"] as? [String], ["group.example"])
            XCTAssertEqual(rights["keychain-access-groups"] as? [String], ["EXAMPLE123." + id])
        }
    }
}
