import Foundation
import Security
import Engine

struct SavedSigningSetup: Codable, Identifiable {
    var id: UUID
    var name: String
    var certificateName: String
    var profileName: String
    var appIDPattern: String
    var team: String
    var expires: Date
    var devices: [String]
    var identity: Data
    var password: String
    var profile: Data

    init(name: String, certificateName: String, identity: Data, password: String, profileData: Data) throws {
        let profile = try Profile(profileData)
        id = UUID()
        self.name = name
        self.certificateName = certificateName
        profileName = profile.name
        appIDPattern = profile.pattern
        team = profile.team
        expires = profile.expiry
        devices = profile.devices
        self.identity = identity
        self.password = password
        self.profile = profileData
    }

}

enum SigningLibrary {
    private static let service = "com.koptii.SignProMax.signing-library"
    private static let account = "saved-setups-v1"

    static func load() throws -> [SavedSigningSetup] {
        var query = baseQuery
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecItemNotFound { return [] }
        guard status == errSecSuccess, let data = result as? Data else {
            throw SigningError("Couldn’t open the protected signing library (Keychain error \(status)).")
        }
        return try JSONDecoder().decode([SavedSigningSetup].self, from: data)
    }

    static func save(_ items: [SavedSigningSetup]) throws {
        let data = try JSONEncoder().encode(items)
        var query = baseQuery
        query[kSecValueData as String] = data
        query[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        let status = SecItemUpdate(baseQuery as CFDictionary, [kSecValueData as String: data] as CFDictionary)
        if status == errSecItemNotFound {
            let added = SecItemAdd(query as CFDictionary, nil)
            guard added == errSecSuccess else { throw SigningError("Couldn’t save the signing setup to Keychain (error \(added)).") }
        } else if status != errSecSuccess {
            throw SigningError("Couldn’t update the signing library in Keychain (error \(status)).")
        }
    }

    private static var baseQuery: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: service,
         kSecAttrAccount as String: account]
    }
}
