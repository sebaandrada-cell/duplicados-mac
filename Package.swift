// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Duplicados",
    platforms: [.macOS(.v15)],
    products: [
        .library(name: "DuplicadosCore", targets: ["DuplicadosCore"]),
        .executable(name: "duplicados", targets: ["duplicados"]),
        .executable(name: "DuplicadosApp", targets: ["DuplicadosApp"]),
    ],
    targets: [
        .target(name: "DuplicadosCore"),
        .target(name: "DuplicadosUI", dependencies: ["DuplicadosCore"]),
        .executableTarget(name: "duplicados", dependencies: ["DuplicadosCore"]),
        .executableTarget(name: "DuplicadosApp", dependencies: ["DuplicadosUI"]),
        .testTarget(name: "DuplicadosCoreTests", dependencies: ["DuplicadosCore"]),
        .testTarget(name: "DuplicadosUITests", dependencies: ["DuplicadosUI"]),
    ]
)
