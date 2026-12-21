// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "AgentVillage",
    platforms: [.macOS(.v13)],
    targets: [
        .executableTarget(name: "AgentVillage", path: "Sources/AgentVillage"),
        .executableTarget(name: "village-hook", path: "Sources/VillageHook"),
    ]
)
