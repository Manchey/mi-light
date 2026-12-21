// swift-tools-version: 6.0
import PackageDescription
let package = Package(name: "MijiaCore", platforms: [.macOS(.v14)], products: [.library(name: "MijiaCore", targets: ["MijiaCore"])], targets: [.target(name: "MijiaCore", resources: [.copy("Resources/Localizations"), .copy("Resources/fallbackSpecs.json"), .copy("Resources/deviceProfiles.json"), .copy("Resources/deviceLabels.json"), .copy("Resources/deviceClaims.json"), .copy("Resources/specPatches.json")])])
