package XRay

// Supported V2Ray feature set for the client.
//
// Xray-core registers protocols and transports through init() side effects, so
// this import list IS the contract. It covers all V2Ray protocols (VLESS,
// VMess, Trojan, Shadowsocks, SOCKS) and the transports used by modern nodes:
// TCP, WebSocket, gRPC, HTTPUpgrade, XHTTP/SplitHTTP and mKCP, with TLS and
// REALITY security.
//
// Deliberately absent: QUIC/Hysteria/WireGuard and unused inbound protocols.
// Keeping those out holds the binary and the runtime footprint down, which
// matters because an iOS Network Extension is jetsam-killed past roughly 50 MB.
//
// DNS and routing are NOT absent, and must not be removed. The emitted config
// carries a dns block, a dns outbound and a port-53 routing rule; app/dns and
// proxy/dns reach the binary only because infra/conf pulls them into the
// closure. Dropping app/router, or narrowing the config loader, produces a core
// that refuses the production config at core.New — a runtime connect failure,
// not a compile error. The Go suite boots the real emitted config to catch it.
//
// Never fall back to main/distro/all; that defeats the entire design.

import (
	// Mandatory.
	_ "github.com/xtls/xray-core/app/dispatcher"
	_ "github.com/xtls/xray-core/app/proxyman/inbound"
	_ "github.com/xtls/xray-core/app/proxyman/outbound"

	// Logging, traffic counters and the level policy the counters hang off.
	_ "github.com/xtls/xray-core/app/log"
	_ "github.com/xtls/xray-core/app/policy"
	_ "github.com/xtls/xray-core/app/stats"

	// Routing, for the port-53 rule that hands DNS to the dns outbound so the
	// config's IPv4-only queryStrategy applies. Free: infra/conf already pulls
	// this into the closure.
	_ "github.com/xtls/xray-core/app/router"

	// Inbound: native TUN on iOS (XRAY_TUN_FD from NetworkExtension) and the
	// loopback SOCKS retained for the existing config preparer/probe path.
	_ "github.com/xtls/xray-core/proxy/socks"
	_ "github.com/xtls/xray-core/proxy/tun"

	// Outbounds: the V2Ray protocol clients, plus direct and block.
	_ "github.com/xtls/xray-core/proxy/blackhole"
	_ "github.com/xtls/xray-core/proxy/freedom"
	_ "github.com/xtls/xray-core/proxy/shadowsocks"
	_ "github.com/xtls/xray-core/proxy/trojan"
	_ "github.com/xtls/xray-core/proxy/vless/outbound"
	_ "github.com/xtls/xray-core/proxy/vmess/outbound"

	// Transports. udp is required by the SOCKS inbound's udp:true.
	_ "github.com/xtls/xray-core/transport/internet/grpc"
	_ "github.com/xtls/xray-core/transport/internet/httpupgrade"
	_ "github.com/xtls/xray-core/transport/internet/kcp"
	_ "github.com/xtls/xray-core/transport/internet/reality"
	_ "github.com/xtls/xray-core/transport/internet/splithttp"
	_ "github.com/xtls/xray-core/transport/internet/tcp"
	_ "github.com/xtls/xray-core/transport/internet/tls"
	_ "github.com/xtls/xray-core/transport/internet/udp"
	_ "github.com/xtls/xray-core/transport/internet/websocket"
)
