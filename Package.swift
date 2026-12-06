// swift-tools-version:5.9
import Foundation
import PackageDescription

/// Building against a locally built `AmplySDK.xcframework` instead of the released one:
/// `AMPLY_SDK_XCFRAMEWORK=/absolute/path/to/AmplySDK.xcframework`. Unset, the package resolves
/// `AmplySDK` from its released Swift package, which is what every app gets.
/// SwiftPM takes a binary target's path only relative to the package root, so the absolute path
/// from the environment is rewritten relative to this file's directory.
let localAmplySDK = ProcessInfo.processInfo.environment["AMPLY_SDK_XCFRAMEWORK"]
    .flatMap { $0.isEmpty ? nil : relativeToPackageRoot($0) }

func relativeToPackageRoot(_ absolutePath: String) -> String {
    let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().standardizedFileURL.pathComponents
    let target = URL(fileURLWithPath: absolutePath).standardizedFileURL.pathComponents
    let shared = zip(root, target).prefix { $0 == $1 }.count
    let ups = Array(repeating: "..", count: root.count - shared)
    return (ups + target.dropFirst(shared)).joined(separator: "/")
}

let amplySDKDependency: Target.Dependency = localAmplySDK == nil
    ? .product(name: "AmplySDK", package: "amply-sdk-ios")
    : .target(name: "AmplySDK")

let package = Package(
    name: "AmplyAmplitude",
    platforms: [
        .iOS(.v14)
    ],
    products: [
        .library(name: "AmplyAmplitude", targets: ["AmplyAmplitude"])
    ],
    dependencies: [
        .package(url: "https://github.com/amplitude/Amplitude-Swift", from: "1.9.0")
    ] + (localAmplySDK == nil
        ? [.package(url: "https://github.com/amply-tools/amply-sdk-ios", from: "0.23.0")]
        : []),
    targets: [
        .target(
            name: "AmplyAmplitude",
            dependencies: [
                .product(name: "AmplitudeSwift", package: "Amplitude-Swift"),
                amplySDKDependency
            ]
        ),
        .testTarget(
            name: "AmplyAmplitudeTests",
            dependencies: [
                "AmplyAmplitude",
                .product(name: "AmplitudeSwift", package: "Amplitude-Swift")
            ]
        )
    ] + (localAmplySDK.map { [.binaryTarget(name: "AmplySDK", path: $0)] } ?? [])
)
