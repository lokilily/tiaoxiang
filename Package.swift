// swift-tools-version: 6.0
// 调香台的原生版（iOS）。网页版不用这个文件，见 README。
import PackageDescription

let package = Package(
    name: "TiaoXiang",
    platforms: [.iOS("26.1")],
    products: [.library(name: "TiaoXiang", targets: ["TiaoXiang"])],
    targets: [
        .target(
            name: "TiaoXiang",
            path: "ios/Sources/TiaoXiang",
            resources: [.copy("Resources/Art"), .copy("Resources/Fonts")],
            swiftSettings: [.swiftLanguageMode(.v5)]
        )
    ]
)
