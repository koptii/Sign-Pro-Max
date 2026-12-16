// swift-tools-version: 5.9
import PackageDescription
let package = Package(
    name: "Engine",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [.library(name: "Engine", targets: ["Engine"])],
    dependencies: [
        .package(url: "https://github.com/weichsel/ZIPFoundation.git", exact: "0.9.21")
    ],
    targets: [
        .binaryTarget(name: "OpenSSL", url: "https://github.com/krzyzanowskim/OpenSSL/releases/download/3.6.5000/OpenSSL.xcframework.zip", checksum: "f50188506490c643715489217d32e458d06cee5579399ff616f0ce2038169fea"),
        .target(name: "Signer", dependencies: ["OpenSSL"],
                cxxSettings: [.headerSearchPath("."), .headerSearchPath("common")]),
        .target(name: "Engine", dependencies: ["Signer", "ZIPFoundation"]),
        .testTarget(name: "EngineTests", dependencies: ["Engine", "ZIPFoundation"])
    ], cxxLanguageStandard: .cxx17)
