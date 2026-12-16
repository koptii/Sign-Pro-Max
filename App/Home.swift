import SwiftUI
import UniformTypeIdentifiers
import Engine
#if os(macOS)
import AppKit
#endif

private let mint = Color(red: 0.32, green: 0.96, blue: 0.78)
private let panel = Color(red: 0.082, green: 0.12, blue: 0.17)
private let navy = Color(red: 0.025, green: 0.048, blue: 0.085)

@main struct SignProMax: App {
    init() {
        let fm = FileManager.default
        let files = try? fm.contentsOfDirectory(at: fm.temporaryDirectory, includingPropertiesForKeys: nil)
        for url in files ?? [] where url.lastPathComponent.hasPrefix("SignPM-") {
            try? fm.removeItem(at: url)
        }
    }

    var body: some Scene {
        #if os(macOS)
        Window("Sign Pro Max", id: "sign") {
            Home().preferredColorScheme(.dark).tint(mint)
                .frame(minWidth: 450, minHeight: 540)
        }
        .defaultSize(width: 550, height: 680)
        .windowStyle(.titleBar)
        #else
        WindowGroup { Home().preferredColorScheme(.dark).tint(mint) }
        #endif
    }
}

private enum Input: String, CaseIterable {
    case ipa = "App", key = "Certificate", profile = "Provisioning profile"
    var symbol: String {
        switch self {
        case .ipa: "shippingbox"
        case .key: "key"
        case .profile: "person.text.rectangle"
        }
    }
    var suffixes: [String] {
        switch self {
        case .ipa: ["ipa"]
        case .key: ["p12", "pfx"]
        case .profile: ["mobileprovision"]
        }
    }
    var hint: String { "Choose " + suffixes.map { "." + $0 }.joined(separator: " or ") }
}

private struct Session {
    var ipa: URL?
    var app: PackageInfo?
    var identity: Data?
    var keyName: String?
    var provision: Data?
    var profile: Profile?
    var result: URL?
    var target = ""
    var issue: String? { app == nil ? nil : profile?.issue(for: target) }
    var count: Int { [app != nil, identity != nil, profile != nil].filter { $0 }.count }
    var ready: Bool { count == 3 && issue == nil }

    mutating func load(_ input: Input, from url: URL) throws {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        guard input.suffixes.contains(url.pathExtension.lowercased()) else {
            throw SigningError(input.hint + ".")
        }
        let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
        guard size > 0, size <= (input == .ipa ? 2_000_000_000 : 5_000_000) else {
            throw SigningError("This file is empty or too large. Check that it’s downloaded.")
        }
        switch input {
        case .ipa:
            let copy = directory().appendingPathComponent("input.ipa")
            try FileManager.default.createDirectory(at: copy.deletingLastPathComponent(), withIntermediateDirectories: false)
            do {
                try FileManager.default.copyItem(at: url, to: copy)
                app = try PackageInfo(copy)
            } catch {
                discard(copy)
                throw error
            }
            discard(ipa)
            ipa = copy
        case .key:
            identity = try Data(contentsOf: url)
            keyName = url.lastPathComponent
        case .profile:
            let data = try Data(contentsOf: url)
            profile = try Profile(data)
            provision = data
        }
        if input != .key, let original = app?.identifier {
            target = profile?.automaticID(for: original) ?? original
        }
        discard(result)
        result = nil
    }

    func directory() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("SignPM-" + UUID().uuidString)
    }

    func discard(_ file: URL?) {
        if let file { try? FileManager.default.removeItem(at: file.deletingLastPathComponent()) }
    }

    func detail(_ input: Input) -> String? {
        switch input {
        case .ipa: app.map { "\($0.name) · \($0.version)\n\($0.identifier)" }
        case .key: keyName
        case .profile: profile.map { "\($0.name) · \($0.pattern)\nExpires \($0.expiry.formatted(date: .abbreviated, time: .omitted))" }
        }
    }
}

private struct Home: View {
    @State private var session = Session()
    @State private var input = Input.ipa
    @State private var picking = false
    @State private var password = ""
    @State private var progress: String?
    @State private var problem: String?
    @State private var help = false
    @State private var savedSetups: [SavedSigningSetup] = []
    @State private var setupName = ""
    @State private var showSaveSetup = false
    @FocusState private var typing: Bool
    #if os(macOS)
    @State private var airDrop: NSSharingService?
    #endif

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                HStack {
                    Label("Sign Pro Max", systemImage: "checkmark.seal.fill").font(.title2.bold())
                    Spacer()
                    Button { help = true } label: { Image(systemName: "questionmark.circle").font(.title2) }
                        .buttonStyle(.plain).accessibilityLabel("Signing help")
                }.foregroundStyle(mint).padding(.vertical, 6)
                summary
                if !savedSetups.isEmpty {
                    Menu {
                        ForEach(savedSetups) { setup in
                            Button("\(setup.name) · \(setup.appIDPattern) · \(setup.devices.count) devices") {
                                apply(setup)
                            }
                        }
                    } label: {
                        Label("Saved signing setups · \(savedSetups.count)", systemImage: "key.viewfinder")
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(15).background(panel, in: RoundedRectangle(cornerRadius: 16))
                    }
                }
                VStack(spacing: 0) {
                    ForEach(Input.allCases, id: \.self) { item in
                        if item != .ipa { Divider() }
                        row(item)
                    }
                }.padding(.horizontal, 17).background(panel, in: RoundedRectangle(cornerRadius: 23))
                if let app = session.app, let profile = session.profile,
                   profile.wildcard || profile.pattern != app.identifier {
                    identifierCard(app, profile)
                }
                if session.identity != nil && session.result == nil {
                    HStack {
                        Image(systemName: "lock").foregroundStyle(mint)
                        SecureField("Certificate password", text: $password)
                            .focused($typing).submitLabel(.done).onSubmit { typing = false }
                    }.padding().background(panel, in: RoundedRectangle(cornerRadius: 18))
                }
                if session.identity != nil && session.profile != nil && session.result == nil {
                    Button {
                        setupName = session.profile?.name ?? session.keyName ?? "My signing setup"
                        showSaveSetup = true
                    } label: {
                        Label("Save certificate and profile", systemImage: "key.horizontal")
                            .frame(maxWidth: .infinity)
                    }.buttonStyle(.bordered)
                }
                if let issue = session.issue {
                    Label(issue, systemImage: "exclamationmark.triangle").foregroundStyle(.orange).font(.callout)
                }
                action
                if session.count > 0 {
                    Button("Clear session", role: .destructive) {
                        session.discard(session.ipa)
                        session.discard(session.result)
                        session = Session()
                        password = ""
                    }.font(.callout)
                }
            }.frame(maxWidth: 570).padding(20).frame(maxWidth: .infinity)
        }
        .background(navy.ignoresSafeArea())
        #if os(macOS)
        .dropDestination(for: URL.self) { urls, _ in
            guard progress == nil, urls.count == 1, let url = urls.first,
                  let item = Input.allCases.first(where: { $0.suffixes.contains(url.pathExtension.lowercased()) })
            else { return false }
            input = item
            load(url)
            return true
        }
        #else
        .scrollDismissesKeyboard(.interactively)
        #endif
        .disabled(progress != nil)
        .fileImporter(isPresented: $picking, allowedContentTypes: [.data]) { selection in
            do { load(try selection.get()) } catch { problem = error.localizedDescription }
        }
        .alert("Couldn’t finish", isPresented: Binding(get: { problem != nil }, set: { if !$0 { problem = nil } })) {
            Button("OK") { problem = nil }
        } message: { Text(problem ?? "") }
        .sheet(isPresented: $help) {
            #if os(macOS)
            Guide().frame(width: 480, height: 460)
            #else
            Guide()
            #endif
        }
        .alert("Save signing setup", isPresented: $showSaveSetup) {
            TextField("Name this setup", text: $setupName)
            Button("Cancel", role: .cancel) {}
            Button("Save") { saveSetup() }
        } message: {
            Text("The certificate, password and profile are stored in this device’s protected Keychain.")
        }
        .task {
            do { savedSetups = try SigningLibrary.load() }
            catch { problem = error.localizedDescription }
        }
    }

    func identifierCard(_ app: PackageInfo, _ profile: Profile) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            Label("Bundle ID", systemImage: "app.badge.checkmark").font(.headline)
            if profile.wildcard && session.result == nil {
                TextField("Bundle ID", text: $session.target)
                    .autocorrectionDisabled()
                    #if os(iOS)
                    .textInputAutocapitalization(.never)
                    #endif
                    .textFieldStyle(.roundedBorder)
            } else {
                Text(session.target).font(.body.monospaced()).textSelection(.enabled)
            }
            if session.result == nil {
                let automatic = profile.automaticID(for: app.identifier)
                if session.target != app.identifier && session.issue == nil {
                    Text(session.target == automatic
                         ? "Matched to your profile automatically. Only the signed copy changes."
                         : "This custom ID applies to the signed copy only.")
                        .font(.caption).foregroundStyle(mint)
                    Text("A new ID can change access to saved data and the keychain.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                if profile.wildcard && session.target != automatic {
                    Button("Use automatic ID") { session.target = automatic }.buttonStyle(.borderless)
                }
            }
        }.padding(16).frame(maxWidth: .infinity, alignment: .leading)
            .background(panel, in: RoundedRectangle(cornerRadius: 18))
    }

    var summary: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(session.result != nil ? "IPA signed" : session.ready ? "Ready to sign" : "Sign an IPA")
                    .font(.system(.title, design: .rounded, weight: .bold))
                Spacer()
                Text("\(session.count) / 3").font(.headline.monospacedDigit()).foregroundStyle(mint)
            }
            HStack(spacing: 6) {
                ForEach(0..<3) { i in Capsule().fill(i < session.count ? mint : Color.white.opacity(0.14)).frame(height: 5) }
            }
            #if os(macOS)
            Text(session.result != nil ? "Choose your iPhone in AirDrop, then accept the IPA. Installation is a separate step." : "Choose files or drop them here one at a time. Signing happens on this Mac.")
                .font(.subheadline).foregroundStyle(.secondary)
            #else
            Text(session.result != nil ? "Save your signed copy before clearing this session." : "Choose a trusted app and your signing files. Everything stays on this device.")
                .font(.subheadline).foregroundStyle(.secondary)
            #endif
        }.padding(20).background(LinearGradient(colors: [Color(red: 0.06, green: 0.23, blue: 0.24), panel], startPoint: .topLeading, endPoint: .bottomTrailing), in: RoundedRectangle(cornerRadius: 23))
    }

    func row(_ item: Input) -> some View {
        let detail = session.detail(item)
        return Button {
            typing = false
            input = item
            picking = true
        } label: {
            HStack(spacing: 14) {
                Image(systemName: item.symbol).font(.title3).foregroundStyle(mint)
                    .frame(width: 44, height: 44).background(mint.opacity(0.1), in: RoundedRectangle(cornerRadius: 14))
                VStack(alignment: .leading, spacing: 4) {
                    Text(item.rawValue).font(.headline)
                    Text(detail ?? item.hint).font(.subheadline).foregroundStyle(.secondary)
                        .multilineTextAlignment(.leading).lineLimit(4)
                }
                Spacer(minLength: 0)
                Image(systemName: detail == nil ? "plus.circle" : "checkmark.circle.fill").foregroundStyle(mint)
            }.padding(.vertical, 18).contentShape(Rectangle())
        }.buttonStyle(.plain)
    }

    @ViewBuilder var action: some View {
        Group {
            if let progress {
                HStack { ProgressView(); Text(progress) }
            } else if let result = session.result {
                #if os(macOS)
                HStack {
                    Button { shareViaAirDrop(result) } label: {
                        Label("AirDrop to iPhone", systemImage: "airdrop").frame(maxWidth: .infinity)
                    }
                    Button("Save As…") { save(result) }
                }
                #else
                ShareLink(item: result) { Label("Save or share IPA", systemImage: "square.and.arrow.up").frame(maxWidth: .infinity) }
                #endif
            } else if let missing = Input.allCases.first(where: { session.detail($0) == nil }) {
                Button {
                    typing = false
                    input = missing
                    picking = true
                } label: {
                    Label(missing == .ipa ? "Choose IPA" : "Choose " + missing.rawValue.lowercased(),
                          systemImage: "folder").frame(maxWidth: .infinity)
                }
            } else {
                HStack {
                    Button { sign() } label: {
                        Label("Sign IPA", systemImage: "signature").frame(maxWidth: .infinity)
                    }
                    #if os(macOS)
                    Button { sign(andAirDrop: true) } label: {
                        Label("Sign & AirDrop", systemImage: "airdrop").frame(maxWidth: .infinity)
                    }.help("Sign the IPA, then choose a nearby device in AirDrop.")
                    #endif
                }.disabled(!session.ready)
            }
        }.font(.headline).buttonStyle(.borderedProminent).controlSize(.large).buttonBorderShape(.capsule)
            .foregroundStyle(progress != nil ? mint : session.issue == nil ? navy : .white)
    }

    #if os(macOS)
    func shareViaAirDrop(_ result: URL) {
        guard let service = NSSharingService(named: .sendViaAirDrop),
              service.canPerform(withItems: [result]) else {
            problem = "AirDrop is unavailable. Your signed IPA is ready. Try again or choose Save As."
            return
        }
        airDrop = service
        service.perform(withItems: [result])
    }

    func save(_ result: URL) {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = result.lastPathComponent
        panel.allowedContentTypes = [UTType(filenameExtension: "ipa") ?? .data]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        do {
            try Data(contentsOf: result, options: .mappedIfSafe).write(to: url, options: .atomic)
        } catch { problem = error.localizedDescription }
    }
    #endif

    func load(_ url: URL) {
        progress = "Reading file…"
        Task {
            defer { progress = nil }
            do {
                session = try await Task.detached(priority: .userInitiated) { [session, input] in
                    var next = session
                    try next.load(input, from: url)
                    return next
                }.value
                if input == .key { password = "" }
            } catch { problem = error.localizedDescription }
        }
    }

    func saveSetup() {
        guard let identity = session.identity, let provision = session.provision,
              let profile = session.profile else { return }
        do {
            let setup = try SavedSigningSetup(
                name: setupName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    ? profile.name : setupName.trimmingCharacters(in: .whitespacesAndNewlines),
                certificateName: session.keyName ?? "Certificate",
                identity: identity, password: password, profileData: provision)
            savedSetups.removeAll { $0.name.caseInsensitiveCompare(setup.name) == .orderedSame }
            savedSetups.insert(setup, at: 0)
            try SigningLibrary.save(savedSetups)
        } catch { problem = error.localizedDescription }
    }

    func apply(_ setup: SavedSigningSetup) {
        do {
            let profile = try Profile(setup.profile)
            session.identity = setup.identity
            session.keyName = setup.certificateName
            session.profile = profile
            session.provision = setup.profile
            password = setup.password
            if let app = session.app {
                session.target = profile.automaticID(for: app.identifier)
            }
        } catch { problem = error.localizedDescription }
    }

    func sign(andAirDrop: Bool = false) {
        guard let ipa = session.ipa, let key = session.identity, let profile = session.provision,
              session.ready else { return }
        let target = session.target
        typing = false
        progress = "Checking files…"
        let output = session.directory().appendingPathComponent(String(target.prefix(160)) + "-signed.ipa")
        Task {
            defer { progress = nil; password = "" }
            do {
                let update: @Sendable (String) -> Void = { message in
                    Task { @MainActor in if progress != nil { progress = message } }
                }
                try await Task.detached(priority: .userInitiated) { [password] in
                    try FileManager.default.createDirectory(at: output.deletingLastPathComponent(), withIntermediateDirectories: false)
                    try Signing.run(ipa: ipa, identity: key, password: password, profile: profile, output: output, bundleID: target, status: update)
                }.value
                session.result = output
                #if os(macOS)
                if andAirDrop { shareViaAirDrop(output) }
                #endif
            } catch {
                session.discard(output)
                problem = error.localizedDescription
            }
        }
    }
}

private struct Guide: View {
    @Environment(\.dismiss) var dismiss
    var body: some View {
        NavigationStack {
            List {
                Section("1 · Choose an app") {
                    Text("Use an unencrypted IPA you built or trust. Extensions need a matching embedded profile or a wildcard covering their IDs. Watch apps aren’t supported.")
                }
                Section("2 · Add your signing files") {
                    Text("Select your .p12 certificate with its private key. Enter its export password, or leave it blank if it has none.")
                    Text("Use a .mobileprovision file covering the app ID, certificate and device. If the IDs differ, the app selects a matching ID automatically. A wildcard lets you edit the ID. The app can’t check device registration or revocation.")
                    Text("Save certificate and profile together in the protected Keychain. Save another setup for each profile or group of registered devices.")
                }
                Section("3 · Sign and save") {
                    #if os(macOS)
                    Text("Choose Sign & AirDrop, then select your phone. You can also AirDrop the signed copy again later. Accept the transfer and save the IPA to Files. AirDrop transfers the file. A compatible installer is still required.")
                    #else
                    Text("Keep the app open. Tap Save or share IPA and choose Save to Files. Use a compatible installer separately.")
                    #endif
                    Text("Clear session removes working copies. Your originals and saved files stay where you put them.")
                }
                Section("Privacy") {
                    Text("No account or upload. Your certificate stays in memory during the session and is copied to protected temporary storage while signing. The password field clears after each attempt.")
                }
            }.navigationTitle("Signing help").toolbar { Button("Done") { dismiss() } }
        }
    }
}
