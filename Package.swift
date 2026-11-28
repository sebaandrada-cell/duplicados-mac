// swift-tools-version: 6.0
import PackageDescription

// Misma regla de concurrencia en todos los compiladores: una función async no aislada se ejecuta
// en el actor de quien la llama. El trabajo pesado se marca @concurrent para que vaya en segundo plano.
let settings: [SwiftSetting] = [.enableUpcomingFeature("NonisolatedNonsendingByDefault")]

let package = Package(
    name: "Duplicados",
    platforms: [.macOS(.v15)],
    products: [
        .library(name: "DuplicadosCore", targets: ["DuplicadosCore"]),
        .executable(name: "duplicados", targets: ["duplicados"]),
        .executable(name: "DuplicadosApp", targets: ["DuplicadosApp"]),
    ],
    targets: [
        .target(name: "DuplicadosCore", swiftSettings: settings),
        .target(name: "DuplicadosUI", dependencies: ["DuplicadosCore"], swiftSettings: settings),
        .executableTarget(name: "duplicados", dependencies: ["DuplicadosCore"], swiftSettings: settings),
        .executableTarget(name: "DuplicadosApp", dependencies: ["DuplicadosUI"], swiftSettings: settings),
        .testTarget(name: "DuplicadosCoreTests", dependencies: ["DuplicadosCore"], swiftSettings: settings),
        .testTarget(name: "DuplicadosUITests", dependencies: ["DuplicadosUI"], swiftSettings: settings),
    ]
)
