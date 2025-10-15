// swift-tools-version: 6.2
// The swift-tools-version declares the minimum version of Swift required to build this package.

import PackageDescription

let package = Package(
    name: "AirBridge",
    platforms: [
        .macOS(.v14),
        .iOS(.v17)
    ],
    products: [
        .library(name: "AirBridgeCore", targets: ["AirBridgeCore"]),
        .library(name: "AirBridgeCrypto", targets: ["AirBridgeCrypto"]),
        .library(name: "AirBridgeTransport", targets: ["AirBridgeTransport"]),
        .library(name: "AirBridgeQR", targets: ["AirBridgeQR"]),
        .library(name: "AirBridgeKit", targets: ["AirBridgeKit"]),
        .executable(name: "airbridge", targets: ["AirBridgeCLI"]),
    ],
    dependencies: [
        .package(url: "https://github.com/apple/swift-nio.git", from: "2.87.0"),
        .package(url: "https://github.com/apple/swift-argument-parser.git", from: "1.6.2"),
        .package(url: "https://github.com/apple/swift-crypto.git", from: "4.0.0"),
    ],
    targets: [
        // MARK: - AirBridgeKit: 共通ユーティリティ
        .target(
            name: "AirBridgeKit",
            dependencies: [],
            swiftSettings: [
                .enableExperimentalFeature("StrictConcurrency")
            ]
        ),
        .testTarget(
            name: "AirBridgeKitTests",
            dependencies: ["AirBridgeKit"]
        ),

        // MARK: - AirBridgeCrypto: 暗号化
        .target(
            name: "AirBridgeCrypto",
            dependencies: [
                .product(name: "Crypto", package: "swift-crypto"),
                "AirBridgeKit"
            ],
            swiftSettings: [
                .enableExperimentalFeature("StrictConcurrency")
            ]
        ),
        .testTarget(
            name: "AirBridgeCryptoTests",
            dependencies: ["AirBridgeCrypto"]
        ),

        // MARK: - AirBridgeTransport: ネットワーク
        .target(
            name: "AirBridgeTransport",
            dependencies: [
                .product(name: "NIOCore", package: "swift-nio"),
                .product(name: "NIOPosix", package: "swift-nio"),
                "AirBridgeKit"
            ],
            swiftSettings: [
                .enableExperimentalFeature("StrictConcurrency")
            ]
        ),
        .testTarget(
            name: "AirBridgeTransportTests",
            dependencies: ["AirBridgeTransport"]
        ),

        // MARK: - AirBridgeQR: QRコード生成・パース
        .target(
            name: "AirBridgeQR",
            dependencies: [
                "AirBridgeKit",
                "AirBridgeTransport"
            ],
            swiftSettings: [
                .enableExperimentalFeature("StrictConcurrency")
            ]
        ),
        .testTarget(
            name: "AirBridgeQRTests",
            dependencies: ["AirBridgeQR"]
        ),

        // MARK: - AirBridgeCore: セッション管理
        .target(
            name: "AirBridgeCore",
            dependencies: [
                "AirBridgeCrypto",
                "AirBridgeTransport",
                "AirBridgeQR",
                "AirBridgeKit"
            ],
            swiftSettings: [
                .enableExperimentalFeature("StrictConcurrency")
            ]
        ),
        .testTarget(
            name: "AirBridgeCoreTests",
            dependencies: ["AirBridgeCore"]
        ),

        // MARK: - AirBridgeCLI: コマンドラインツール
        .executableTarget(
            name: "AirBridgeCLI",
            dependencies: [
                "AirBridgeCore",
                .product(name: "ArgumentParser", package: "swift-argument-parser")
            ],
            swiftSettings: [
                .enableExperimentalFeature("StrictConcurrency")
            ]
        ),
    ]
)
