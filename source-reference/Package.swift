// swift-tools-version: 5.9
import PackageDescription
let package = Package(
    name: "TDSCarKit",
    platforms: [.iOS(.v16), .macOS(.v13)],
    products: [.library(name: "TDSCarKitCore", targets: ["TDSCarKitCore"])],
    targets: [
        .target(name: "CTDSCarKitCrypto", linkerSettings: [.linkedFramework("Security", .when(platforms: [.iOS, .macOS]))]),
        .target(name: "TDSCarKitCore", dependencies: ["CTDSCarKitCrypto"]),
        // 车机发现与网络引导的纯协议代码可在云端测试，不依赖 iPhone 蓝牙硬件。
        .target(name: "QiYuanLinkCore"),
        .testTarget(name: "QiYuanLinkCoreTests", dependencies: ["QiYuanLinkCore"]),
        .testTarget(name: "TDSCarKitCoreTests", dependencies: ["TDSCarKitCore"])
    ]
)
