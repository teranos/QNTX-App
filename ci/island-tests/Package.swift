// swift-tools-version:5.9
// The island's own Swift, compiled and tested in the iPhone Simulator: the
// same files the app and its widget compile, teranos/ios-common's island/ at
// the tag Cargo.toml takes the sheet from, checked out beside this repo as
// 「[Opus 5.5] ios-common/ and linked here, with the same SacredError the build」
// pins (ios-common's apple/ios-project.py).
//
//   xcodebuild test -scheme IslandTests -destination 'platform=iOS Simulator,name=<an iPhone>'
import PackageDescription

let package = Package(
    name: "IslandTests",
    platforms: [.iOS("17.2")],
    dependencies: [
        .package(url: "https://github.com/teranos/sacred-error", revision: "689bd13a03cfe781fd71238503af688e748b6112"),
    ],
    targets: [
        .target(
            name: "Island",
            dependencies: [
                .product(name: "SacredError", package: "sacred-error"),
                .product(name: "SacredErrorReport", package: "sacred-error"),
            ],
            path: "Sources",
            // Objective-C, which a Swift target does not hold: it only begins the hand-over at launch.
            exclude: ["app/WaitsBoot.m"]
        ),
        .testTarget(
            name: "IslandTests",
            dependencies: [
                "Island",
                .product(name: "SacredError", package: "sacred-error"),
            ],
            path: "Tests/IslandTests"
        ),
    ]
)
