// swift-tools-version: 6.1
// The swift-tools-version declares the minimum version of Swift required to build this package.

import PackageDescription
import Foundation

let embeddedInfoPlistPath = URL(fileURLWithPath: #filePath)
    .deletingLastPathComponent()
    .appendingPathComponent("Sources/AnonView/App/Info.plist")
    .path

let package = Package(
    name: "AnonView",
    platforms: [
        .iOS(.v17),
        .macOS(.v14),
    ],
    products: [
        .executable(
            name: "AnonView",
            targets: ["AnonView"]
        ),
    ],
    dependencies: [
        .package(url: "https://github.com/videolan/vlckit.git", revision: "b6c74182c7b73b497b0072ac6730a290508881ec"),
    ],
    targets: [
        .executableTarget(
            name: "AnonView",
            dependencies: [.product(name: "VLCKit", package: "vlckit")],
            exclude: [
                "App/Info.plist",
                "App/Info-iOS.plist",
                "App/Info-macOS.plist",
                "App/Assets.xcassets",
            ],
            resources: [.copy("Resources/VLCKit-LGPL-2.1.txt")],
            linkerSettings: [
                .unsafeFlags(
                    [
                        "-Xlinker", "-sectcreate",
                        "-Xlinker", "__TEXT",
                        "-Xlinker", "__info_plist",
                        "-Xlinker", embeddedInfoPlistPath,
                    ],
                    .when(platforms: [.iOS, .macOS, .tvOS, .watchOS, .visionOS])
                ),
            ]
        ),
        .testTarget(
            name: "AnonViewTests",
            dependencies: ["AnonView"]
        ),
    ]
)
