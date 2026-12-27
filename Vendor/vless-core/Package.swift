// swift-tools-version: 5.9

import Foundation
import PackageDescription

// Xray core for MKG TUNNEL — built from third_party/xray-mobile with gRPC
// enabled so the app can connect to 443/gRPC/TLS servers (serviceName=mekong).
//
// Shipped as a -library xcframework, never a -framework one. Xcode embeds a
// binary target delivered as a .framework into the app bundle even when it
// wraps a static archive, then fails to codesign the archive and the iOS
// install dies with 0xe8008014. A library is linked and never embedded.
//
// CI runs scripts/build_xray_apple.sh before xcodegen/xcodebuild so the local
// Artifacts/XRay.xcframework always matches this source tree.
let xrayCore: Target = .binaryTarget(name: "XRay", path: "Artifacts/XRay.xcframework")

let package = Package(
  name: "vless-core",
  platforms: [
    .iOS("15.0"),
    .macOS("13.0")
  ],
  products: [
    // For a packet tunnel extension target. Deliberately Flutter-free: an
    // extension that links Flutter is killed by the iOS memory limit, and the
    // Go runtime inside the core collides with WireGuard's if both land in one
    // binary.
    .library(name: "vless-tunnel-support", targets: ["vless_tunnel_support"])
  ],
  dependencies: [
    .package(url: "https://github.com/EbrahimTahernejad/Tun2SocksKit", exact: "5.15.0")
  ],
  targets: [
    .target(
      name: "vless_tunnel_support",
      dependencies: [
        "VlessPacketBridge",
        "XRay",
        .product(name: "Tun2SocksKit", package: "Tun2SocksKit"),
        .product(name: "Tun2SocksKitC", package: "Tun2SocksKit")
      ],
      // Go's net package resolves via libresolv (_res_9_ninit et al).
      linkerSettings: [.linkedLibrary("resolv")]
    ),
    .target(name: "VlessPacketBridge"),
    .testTarget(
      name: "vless_tunnel_supportTests",
      dependencies: ["vless_tunnel_support", "VlessPacketBridge"]
    ),
    xrayCore
  ]
)
