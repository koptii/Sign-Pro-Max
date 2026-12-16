import Foundation
import Signer
import ZIPFoundation

public struct SigningError: LocalizedError {
    public let errorDescription: String?
    public init(_ message: String) { errorDescription = message }
}

typealias Plist = [String: Any]
private let fm = FileManager.default

func plist(_ data: Data) throws -> Plist {
    guard let value = try PropertyListSerialization.propertyList(from: data, format: nil) as? Plist else {
        throw SigningError("The property list is unreadable.")
    }
    return value
}

private func safeName(_ name: String) -> Bool {
    !name.isEmpty && name != "." && name != ".." && !name.contains("/") &&
        !name.contains("\\") && !name.contains("\0")
}

public struct PackageInfo: Sendable {
    public let name: String
    public let identifier: String
    public let version: String
    let path: String

    public init(_ url: URL) throws {
        let archive = try Archive(url: url, accessMode: .read)
        let roots = archive.filter {
            let parts = $0.path.components(separatedBy: "/")
            return parts.count == 3 && parts[0] == "Payload" && parts[1].hasSuffix(".app")
                && safeName(parts[1]) && parts[2] == "Info.plist"
        }
        guard roots.count == 1, let info = roots.first, info.type == .file,
              info.uncompressedSize < 4_000_000 else {
            throw SigningError("Choose an IPA containing one iPhone or iPad app.")
        }
        var bytes = Data()
        let crc = try archive.extract(info) { chunk in
            guard bytes.count + chunk.count <= 4_000_000 else { throw SigningError("Oversized app details.") }
            bytes.append(chunk)
        }
        let fields = try plist(bytes)
        guard crc == info.checksum, let id = fields["CFBundleIdentifier"] as? String,
              id.range(of: "^[A-Za-z0-9-]+(\\.[A-Za-z0-9-]+)*$", options: .regularExpression) != nil else {
            throw SigningError("The app has an invalid bundle identifier or damaged metadata.")
        }
        path = String(info.path.dropLast("Info.plist".count))
        identifier = id
        name = fields["CFBundleDisplayName"] as? String ?? fields["CFBundleName"] as? String ?? id
        version = fields["CFBundleShortVersionString"] as? String ?? "—"
    }
}

public struct Profile: Sendable {
    public let name: String
    public let expiry: Date
    public let pattern: String
    public let devices: [String]
    let prefix: String
    public let team: String
    let content: Data
    public var wildcard: Bool { pattern.hasSuffix("*") }

    public func automaticID(for original: String) -> String {
        suggestedID(for: original) ?? original
    }

    private func suggestedID(for original: String) -> String? {
        guard expiry > Date(), issue(for: original) != nil else { return nil }
        if !wildcard { return pattern }
        let suggestion = String(pattern.dropLast()) + (original.components(separatedBy: ".").last ?? "")
        return issue(for: suggestion) == nil ? suggestion : nil
    }

    public init(_ data: Data) throws {
        let dir = try workspace()
        defer { try? fm.removeItem(at: dir) }
        let input = dir.appendingPathComponent("profile")
        let output = dir.appendingPathComponent("decoded")
        try data.write(to: input)
        guard decodeProfile(input.path, output.path) == 1 else {
            throw SigningError("Choose a valid .mobileprovision file.")
        }
        content = try Data(contentsOf: output)
        let fields = try plist(content)
        guard let expiry = fields["ExpirationDate"] as? Date,
              let prefix = (fields["ApplicationIdentifierPrefix"] as? [String])?.first,
              let entitlements = fields["Entitlements"] as? Plist,
              let app = entitlements["application-identifier"] as? String,
              app.hasPrefix(prefix + "."), !prefix.isEmpty else {
            throw SigningError("The profile is missing its app ID or expiration date.")
        }
        guard let team = (fields["TeamIdentifier"] as? [String])?.first, !team.isEmpty,
              let certs = fields["DeveloperCertificates"] as? [Data], !certs.isEmpty,
              (entitlements["com.apple.developer.team-identifier"] as? String ?? team) == team else {
            throw SigningError("The profile needs a valid team and signing certificate.")
        }
        self.team = team
        if let start = fields["CreationDate"] as? Date, start > Date() {
            throw SigningError("This profile is not valid yet.")
        }
        if let platforms = fields["Platform"] as? [String], !platforms.contains("iOS") {
            throw SigningError("Choose an iOS provisioning profile.")
        }
        guard (fields["ProvisionedDevices"] as? [String])?.isEmpty == false || fields["ProvisionsAllDevices"] as? Bool == true else {
            throw SigningError("Choose a development, Ad Hoc or enterprise profile for device installation.")
        }
        self.expiry = expiry
        self.prefix = prefix
        pattern = String(app.dropFirst(prefix.count + 1))
        devices = fields["ProvisionedDevices"] as? [String] ?? []
        guard validID(pattern) || pattern == "*" ||
              (pattern.hasSuffix(".*") && validID(String(pattern.dropLast(2)))) else {
            throw SigningError("Invalid provisioning profile bundle ID pattern.")
        }
        name = fields["Name"] as? String ?? pattern
    }

    public func issue(for id: String) -> String? {
        if expiry <= Date() { return "This profile has expired. Choose a newer one." }
        guard validID(id) else { return "Enter a bundle ID using letters, numbers, hyphens and dots, without a wildcard." }
        if pattern == id || (wildcard && id.hasPrefix(pattern.dropLast())) { return nil }
        return "The selected ID doesn’t match \(pattern)."
    }

}

private func workspace() throws -> URL {
    let dir = fm.temporaryDirectory.appendingPathComponent("SignPM-" + UUID().uuidString)
    try fm.createDirectory(at: dir, withIntermediateDirectories: false)
    return dir
}

private func unpack(_ url: URL, app: PackageInfo, dir: URL) throws -> URL {
    let archive = try Archive(url: url, accessMode: .read)
    var remaining: UInt64 = 2_000_000_000
    for entry in archive where entry.path.hasPrefix(app.path) {
        let parts = entry.path.split(separator: "/", omittingEmptySubsequences: false)
        let components = entry.type == .directory ? parts.dropLast() : parts[...]
        guard entry.type != .symlink, components.allSatisfy({ safeName(String($0)) }),
              entry.uncompressedSize <= remaining else {
            throw SigningError("Unsafe path, symbolic link or unpacked app larger than 2 GB.")
        }
        remaining -= entry.uncompressedSize
        let target = dir.appendingPathComponent(entry.path)
        if entry.type == .directory {
            try fm.createDirectory(at: target, withIntermediateDirectories: true)
        } else {
            let crc = try archive.extract(entry, to: target)
            guard crc == entry.checksum else { throw SigningError("The IPA is damaged. Download it again.") }
        }
    }
    let root = dir.appendingPathComponent(app.path)
    let children = try fm.subpathsOfDirectory(atPath: root.path)
    for path in [""] + children {
        let bundle = root.appendingPathComponent(path)
        let ext = bundle.pathExtension.lowercased()
        if !path.isEmpty && ["app", "xctest"].contains(ext) {
            throw SigningError("Nested apps and test bundles need a separate signing workflow.")
        }
        if path.isEmpty || ext == "framework" || ext == "appex" {
            let fields = try plist(Data(contentsOf: bundle.appendingPathComponent("Info.plist")))
            guard let exe = fields["CFBundleExecutable"] as? String, safeName(exe),
                  fm.fileExists(atPath: bundle.appendingPathComponent(exe).path) else {
                throw SigningError("A required app or framework executable is missing.")
            }
            try fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: bundle.appendingPathComponent(exe).path)
        }
    }
    return root
}

public enum Signing {
    public static func run(ipa: URL, identity: Data, password: String, profile: Data, output: URL, bundleID: String? = nil,
                           status: (String) -> Void = { _ in }) throws {
        let dir = try workspace()
        defer { try? fm.removeItem(at: dir) }
        let app = try PackageInfo(ipa)
        let key = dir.appendingPathComponent("identity.p12")
        let main = try Profile(profile)
        let target = bundleID ?? main.automaticID(for: app.identifier)
        if let issue = main.issue(for: target) { throw SigningError(issue) }
        status("Unpacking \(app.name)…")
        let root = try unpack(ipa, app: app, dir: dir)
        let ids = try prepare(root: root, original: app.identifier, target: target,
                              main: main, profile: profile, directory: dir)
        status("Signing \(app.name)…")
        try identity.write(to: key, options: .completeFileProtection)
        let code = signBundle(root.path, key.path, dir.path, Int32(ids.count), password)
        try fm.removeItem(at: key)
        if code > 0 {
            throw SigningError("Check the certificate password. The private key and a current certificate must match the team and profile for \(ids[Int(code)-1]).")
        }
        guard code == 0 else { throw SigningError("Signing failed. Use an unencrypted device build you trust.") }
        try verify(root: root, ids: ids, directory: dir)
        status("Packing signed IPA…")
        let result = dir.appendingPathComponent("result.ipa")
        try fm.zipItem(at: dir.appendingPathComponent("Payload"), to: result, compressionMethod: .deflate)
        try fm.moveItem(at: result, to: output)
    }
}

private func targets(_ root: URL) throws -> [URL] {
    var bundles = [root]
    for path in try fm.subpathsOfDirectory(atPath: root.path).sorted() where path.lowercased().hasSuffix(".appex") {
        let parts = path.components(separatedBy: "/")
        guard parts.count == 2, ["PlugIns", "Extensions"].contains(parts[0]), path.hasSuffix(".appex") else {
            throw SigningError("Unsupported extension location: \(path)")
        }
        bundles.append(root.appendingPathComponent(path))
    }
    return bundles
}

private func prepare(root: URL, original: String, target: String, main: Profile,
                     profile: Data, directory: URL) throws -> [String] {
    var ids: [String] = []
    for (index, bundle) in try targets(root).enumerated() {
        let info = bundle.appendingPathComponent("Info.plist")
        var fields = try plist(Data(contentsOf: info))
        guard let old = fields["CFBundleIdentifier"] as? String, validID(old),
              let executable = fields["CFBundleExecutable"] as? String,
              index == 0 ? old == original : old.hasPrefix(original + ".") else {
            throw SigningError("\(bundle.lastPathComponent) has an invalid ID or doesn’t belong to \(original).")
        }
        let id = target + old.dropFirst(original.count)
        guard !ids.contains(id) else { throw SigningError("Duplicate bundle ID: \(id).") }
        var selected = main
        var data = profile
        if index != 0 && main.issue(for: id) != nil {
            let embedded = bundle.appendingPathComponent("embedded.mobileprovision")
            guard let existing = try? Data(contentsOf: embedded), let other = try? Profile(existing),
                  other.team == main.team, other.prefix == main.prefix, other.issue(for: id) == nil else {
                throw SigningError("Extension \(bundle.lastPathComponent) needs a profile for \(id). Use a wildcard covering both IDs or a build with a matching extension profile.")
            }
            selected = other
            data = existing
        }
        let requested = try Executable.permissions(bundle.appendingPathComponent(executable))
        let rights = try selected.permissions(for: id, original: old, requested: requested,
                                              parent: index == 0 ? nil : target)
        let base = directory.appendingPathComponent(String(index))
        try rights.write(to: base.appendingPathExtension("plist"))
        try data.write(to: base.appendingPathExtension("mobileprovision"))
        try Data(id.utf8).write(to: base.appendingPathExtension("id"))
        if old != id {
            fields["CFBundleIdentifier"] = id
            for key in ["WKCompanionAppBundleIdentifier", "WKAppBundleIdentifier"] where fields[key] as? String == original {
                fields[key] = target
            }
            try PropertyListSerialization.data(fromPropertyList: fields, format: .binary, options: 0).write(to: info)
        }
        ids.append(id)
    }
    return ids
}

private func verify(root: URL, ids: [String], directory: URL) throws {
    let bundles = try targets(root)
    guard bundles.count == ids.count else { throw SigningError("The signed bundle count changed.") }
    for (index, bundle) in bundles.enumerated() {
        let fields = try plist(Data(contentsOf: bundle.appendingPathComponent("Info.plist")))
        let expected = try plist(Data(contentsOf: directory.appendingPathComponent("\(index).plist")))
        guard fields["CFBundleIdentifier"] as? String == ids[index],
              let exe = fields["CFBundleExecutable"] as? String,
              try NSDictionary(dictionary: expected).isEqual(to: Executable.permissions(bundle.appendingPathComponent(exe))),
              try Data(contentsOf: bundle.appendingPathComponent("embedded.mobileprovision")) ==
              Data(contentsOf: directory.appendingPathComponent("\(index).mobileprovision")) else {
            throw SigningError("The signed ID, profile or permissions for \(ids[index]) failed verification.")
        }
    }
}
