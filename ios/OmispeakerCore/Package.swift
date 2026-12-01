// swift-tools-version: 6.0
import PackageDescription

// Platform-independent audio logic (RTP parsing, jitter buffer, resampling).
// Kept out of the app target so it can be unit tested on the Mac with `swift test`.
let package = Package(
    name: "OmispeakerCore",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "OmispeakerCore", targets: ["OmispeakerCore"]),
    ],
    targets: [
        .target(name: "OmispeakerCore"),
        // Mac-only test harness: plays the stream on this Mac with the same code as the app.
        .executableTarget(name: "omispeaker-listen", dependencies: ["OmispeakerCore"]),
        .testTarget(name: "OmispeakerCoreTests", dependencies: ["OmispeakerCore"]),
    ]
)
