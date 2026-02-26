// swift-tools-version: 5.9

import PackageDescription

let package = Package(
    name: "NotchBar",
    platforms: [
        .macOS(.v13),
    ],
    products: [
        .executable(name: "NotchBar", targets: ["NotchBar"]),
    ],
    targets: [
        .executableTarget(
            name: "NotchBar",
            path: "NotchBar",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("ApplicationServices"),
                .linkedFramework("ServiceManagement"),
                .linkedFramework("SwiftUI"),
            ]
        ),
        .testTarget(
            name: "NotchBarTests",
            dependencies: ["NotchBar"],
            path: "NotchBarTests"
        ),
    ]
)
