import Foundation
import NetworkExtension
import vless_tunnel_support

/// Real MKG TUNNEL packet tunnel: Xray-core (VLESS gRPC/TLS) + hev-socks5-tunnel.
/// The shared provider from vless-core owns the utun packet bridge, SOCKS5
/// readiness probe, byte counters and iOS memory limits.
final class PacketTunnelProvider: VlessPacketTunnelProvider {}
