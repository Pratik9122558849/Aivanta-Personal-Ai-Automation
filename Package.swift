// swift-tools-version:5.10
import PackageDescription

let package = Package(
    name: "Aivanta",
    platforms: [.macOS(.v14)],
    dependencies: [
        .package(url: "https://github.com/airbnb/lottie-spm.git", from: "4.5.0"),
    ],
    targets: [
        .executableTarget(
            name: "Aivanta",
            dependencies: [.product(name: "Lottie", package: "lottie-spm")],
            path: "Sources/Aivanta",
            resources: [.copy("Resources")],
            linkerSettings: [
                .linkedFramework("AppKit"), .linkedFramework("AVFoundation"),
                .linkedFramework("ScreenCaptureKit"), .linkedFramework("Carbon"),
                .linkedFramework("ApplicationServices"),
                .linkedFramework("Speech"),
                .linkedFramework("WebKit"),
                .linkedFramework("PDFKit"),
            ]
        )
    ]
)
