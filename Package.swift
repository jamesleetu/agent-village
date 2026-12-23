// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "AgentVillage",
    platforms: [.macOS(.v13)],
    dependencies: [
        // 자동 업데이트
        .package(url: "https://github.com/sparkle-project/Sparkle", from: "2.6.0"),
    ],
    targets: [
        .executableTarget(
            name: "AgentVillage",
            dependencies: [.product(name: "Sparkle", package: "Sparkle")],
            path: "Sources/AgentVillage",
            linkerSettings: [
                .unsafeFlags(["-Xlinker", "-rpath", "-Xlinker", "@executable_path/../Frameworks"]),
                // swift build 결과를 번들 없이 바로 실행할 때
                .unsafeFlags(["-Xlinker", "-rpath", "-Xlinker", "@executable_path"], .when(configuration: .debug)),
            ]
        ),
        .executableTarget(name: "village-hook", path: "Sources/VillageHook"),
        .testTarget(name: "AgentVillageTests", dependencies: ["AgentVillage", "village-hook"], path: "Tests/AgentVillageTests"),
    ]
)
