// swift-tools-version: 6.2
// Game Translator for Mac: reads the subtitles of a game window (PS Remote Play, chiaki-ng, or any game)
// and shows the Arabic translation on top of it. Shares its reading and translation code with the
// iPhone app through links in Sources/GameTranslatorMac/Shared (the files live in ../Shared).
import PackageDescription

let package = Package(
    name: "GameTranslatorMac",
    platforms: [.macOS("26.0")],
    targets: [
        .executableTarget(
            name: "GameTranslatorMac",
            path: "Sources/GameTranslatorMac",
            swiftSettings: [.swiftLanguageMode(.v6), .defaultIsolation(MainActor.self)]
        ),
        .testTarget(
            name: "GameTranslatorMacTests",
            dependencies: ["GameTranslatorMac"],
            path: "Tests/GameTranslatorMacTests"
        ),
    ]
)
