import Foundation

// Read the XML entitlement slot from each Mach-O slice before replacing signatures.
// Never substitute the entire provisioning allowlist for the app's requested rights.
enum Executable {
    static func permissions(_ file: URL) throws -> Plist {
        let data = try Data(contentsOf: file, options: .mappedIfSafe)
        let invalid = SigningError("Invalid executable or code signature in \(file.lastPathComponent).")
        func word(_ i: Int, limit: Int, little: Bool = false) throws -> Int {
            guard i >= 0, i + 4 <= limit, limit <= data.count else { throw invalid }
            let raw = data.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: i, as: UInt32.self) }
            return Int(little ? raw.littleEndian : raw.bigEndian)
        }
        func slice(_ start: Int, _ end: Int) throws -> Plist {
            let magic = try word(start, limit: end, little: true)
            guard magic == 0xfeedfacf || magic == 0xfeedface else { throw invalid }
            var cursor = start + (magic == 0xfeedfacf ? 32 : 28)
            let count = try word(start + 16, limit: end, little: true)
            let commandsEnd = cursor + (try word(start + 20, limit: end, little: true))
            guard commandsEnd <= end else { throw invalid }
            var signature: Range<Int>?
            for _ in 0..<count {
                let cmd = try word(cursor, limit: commandsEnd, little: true)
                let size = try word(cursor + 4, limit: commandsEnd, little: true)
                guard size >= 8, cursor + size <= commandsEnd else { throw invalid }
                if cmd == 0x21 || cmd == 0x2c {
                    guard try word(cursor + 16, limit: cursor + size, little: true) == 0 else {
                        throw SigningError("The executable is encrypted. Use an unencrypted device build.")
                    }
                }
                if cmd == 0x1d {
                    let offset = start + (try word(cursor + 8, limit: cursor + size, little: true))
                    let length = try word(cursor + 12, limit: cursor + size, little: true)
                    guard signature == nil, offset >= commandsEnd, offset + length <= end else { throw invalid }
                    if length > 0 { signature = offset..<(offset + length) }
                }
                cursor += size
            }
            guard let signature else { return [:] }
            let base = signature.lowerBound
            guard try word(base, limit: signature.upperBound) == 0xfade0cc0 else { throw invalid }
            let stop = base + (try word(base + 4, limit: signature.upperBound))
            guard stop <= signature.upperBound else { throw invalid }
            let slots = try word(base + 8, limit: stop)
            guard base + 12 + slots * 8 <= stop else { throw invalid }
            var hasDER = false
            for index in 0..<slots {
                let entry = base + 12 + index * 8
                let type = try word(entry, limit: stop)
                if type == 7 { hasDER = true }
                guard type == 5 else { continue }
                let blob = base + (try word(entry + 4, limit: stop))
                guard try word(blob, limit: stop) == 0xfade7171 else { throw invalid }
                let length = try word(blob + 4, limit: stop)
                guard length >= 8, blob + length <= stop else { throw invalid }
                return try plist(data.subdata(in: blob + 8..<blob + length))
            }
            if hasDER { throw SigningError("This app has DER-only entitlements. Export a build with XML entitlements.") }
            return [:]
        }
        guard try word(0, limit: data.count) == 0xcafebabe else { return try slice(0, data.count) }
        let count = try word(4, limit: data.count)
        guard (1...64).contains(count) else { throw invalid }
        var result: Plist?
        for i in 0..<count {
            let offset = try word(16 + 20*i, limit: data.count)
            let size = try word(20 + 20*i, limit: data.count)
            let current = try slice(offset, offset + size)
            if let result, !NSDictionary(dictionary: result).isEqual(to: current) {
                throw SigningError("The executable requests different permissions on different architectures.")
            }
            result = current
        }
        return result ?? [:]
    }
}

func validID(_ value: String) -> Bool {
    value.utf8.count <= 255 && value.range(of: #"\A[A-Za-z0-9-]+(\.[A-Za-z0-9-]+)*\z"#,
                                           options: .regularExpression) != nil
}

private func permits(_ grant: Any?, _ request: Any) -> Bool {
    if let strings = grant as? [Any] {
        let values = request as? [Any] ?? [request]
        return values.allSatisfy { value in strings.contains { permits($0, value) } }
    }
    if let pattern = grant as? String {
        if let values = request as? [String] { return values.allSatisfy { permits(pattern, $0) } }
        guard let value = request as? String else { return false }
        return pattern == value || (pattern.hasSuffix("*") && value.hasPrefix(pattern.dropLast()))
    }
    if let allowed = grant as? Plist, let values = request as? Plist {
        return values.allSatisfy { permits(allowed[$0.key], $0.value) }
    }
    guard let grant = grant as? NSObject else { return false }
    return grant.isEqual(request)
}

extension Profile {
    func permissions(for id: String, original: String, requested: Plist, parent: String?) throws -> Data {
        if let message = issue(for: id) { throw SigningError(message) }
        guard let grants = try plist(content)["Entitlements"] as? Plist else {
            throw SigningError("Missing profile entitlements.")
        }
        let appID = prefix + "." + id
        let oldApp = requested["application-identifier"] as? String
        let previous = oldApp?.components(separatedBy: ".").first ?? prefix
        var result: Plist = ["application-identifier": appID, "com.apple.developer.team-identifier": team]
        if let debug = grants["get-task-allow"] as? Bool { result["get-task-allow"] = debug }
        if grants["keychain-access-groups"] != nil && requested["keychain-access-groups"] == nil {
            if permits(grants["keychain-access-groups"], [appID]) { result["keychain-access-groups"] = [appID] }
        }
        for (key, value) in requested {
            var candidate = value
            switch key {
            case "application-identifier", "com.apple.developer.team-identifier", "get-task-allow":
                continue
            case "keychain-access-groups":
                guard let groups = value as? [String] else { throw SigningError("Invalid keychain access groups.") }
                candidate = groups.map { group -> String in
                    if group == oldApp || group == previous + "." + original { return appID }
                    if group.hasPrefix(previous + ".") { return prefix + group.dropFirst(previous.count) }
                    return group
                }
            case "com.apple.developer.parent-application-identifiers":
                if let parent { candidate = [prefix + "." + parent] }
            case "com.apple.developer.ubiquity-kvstore-identifier":
                if value as? String == previous + "." + original { candidate = appID }
            case "aps-environment", "com.apple.developer.icloud-container-environment":
                if let environment = grants[key] as? String, environment != "*" { candidate = environment }
            default: break
            }
            guard permits(grants[key], candidate) else {
                throw SigningError("The profile for \(id) doesn’t allow the requested \(key) value. Use a profile with that capability.")
            }
            result[key] = candidate
        }
        return try PropertyListSerialization.data(fromPropertyList: result, format: .xml, options: 0)
    }
}
