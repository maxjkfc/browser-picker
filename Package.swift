// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "BrowserPicker",
    platforms: [.macOS(.v13)],
    targets: [
        .target(name: "PickerCore"),
        .executableTarget(name: "BrowserPicker", dependencies: ["PickerCore"]),
        .testTarget(name: "PickerCoreTests", dependencies: ["PickerCore"]),
    ]
)
