import Foundation
import Darwin

struct FastDnsStats {
    let packetsUp: UInt64
    let bytesUp: UInt64
    let packetsDown: UInt64
    let bytesDown: UInt64
    let dnsFailures: UInt64
    let responses: UInt64
    let lastError: String?
}

/// UDP-over-DNS relay client for fastdns-server, running inside the packet tunnel
/// extension. OpenVPN (TunnelKit) is pointed at 127.0.0.1:localPort; every UDP
/// datagram is wrapped in one DNSKEY query and sent to the resolver (serverIP:53).
final class FastDnsRelay {
    private let resolverAddress: sockaddr_in
    private let resolverString: String
    private let requestedPort: Int
    private let sessionName: String
    private let nameWire: [UInt8]
    private let nameLabels: [[UInt8]]
    private let socketBufferBytes = 8 * 1024 * 1024

    private let lock = NSLock()
    private let sendLock = NSLock()
    private var running = false
    private var inboundFD: Int32 = -1
    private var outboundFD: Int32 = -1
    private var clientAddress: sockaddr_in?
    private var clientLength: socklen_t = 0
    private var listenThread: Thread?
    private var receiveThread: Thread?
    private var pollThread: Thread?
    private var nextQueryID: UInt16 = UInt16.random(in: 0...65535)

    private var packetsUp: UInt64 = 0
    private var bytesUp: UInt64 = 0
    private var packetsDown: UInt64 = 0
    private var bytesDown: UInt64 = 0
    private var dnsFailures: UInt64 = 0
    private var responses: UInt64 = 0
    private var lastDownstreamAt: TimeInterval = 0
    private var lastError: String?

    init(resolver: String, localPort: Int, relayDomain: String?) throws {
        guard (1...65535).contains(localPort) else {
            throw FastDnsError.bind("local port \(localPort) is out of range")
        }
        self.resolverString = resolver
        self.resolverAddress = try Self.parseResolver(resolver)
        self.requestedPort = localPort
        self.sessionName = FastDnsWire.newSessionName(relayDomain: relayDomain)
        self.nameWire = try FastDnsWire.encodeName(sessionName)
        self.nameLabels = sessionName.split(separator: ".").map { Array($0.utf8) }
    }

    func start() throws {
        lock.lock()
        guard !running else { lock.unlock(); return }
        lock.unlock()

        let inbound = Darwin.socket(AF_INET, Int32(SOCK_DGRAM), 0)
        guard inbound >= 0 else { throw FastDnsError.socket(socketError()) }
        do {
            var reuse: Int32 = 1
            _ = withUnsafePointer(to: &reuse) {
                Darwin.setsockopt(inbound, SOL_SOCKET, SO_REUSEADDR, UnsafeRawPointer($0), socklen_t(MemoryLayout<Int32>.size))
            }
            tuneSocket(inbound)
            var bindAddress = sockaddr_in()
            bindAddress.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
            bindAddress.sin_family = sa_family_t(AF_INET)
            bindAddress.sin_port = in_port_t(UInt16(requestedPort).bigEndian)
            guard inet_pton(AF_INET, "127.0.0.1", &bindAddress.sin_addr) == 1 else { throw FastDnsError.invalidResolver }
            let bound = withUnsafePointer(to: &bindAddress) { pointer in
                pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                    Darwin.bind(inbound, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
                }
            }
            guard bound == 0 else {
                let message = socketError()
                Darwin.close(inbound)
                throw FastDnsError.bind("\(message) (127.0.0.1:\(requestedPort))")
            }

            let outbound = Darwin.socket(AF_INET, Int32(SOCK_DGRAM), 0)
            guard outbound >= 0 else {
                Darwin.close(inbound)
                throw FastDnsError.socket(socketError())
            }
            tuneSocket(outbound)
            setReceiveTimeout(outbound, seconds: 1, microseconds: 500_000)

            var anyAddress = sockaddr_in()
            anyAddress.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
            anyAddress.sin_family = sa_family_t(AF_INET)
            anyAddress.sin_port = 0
            anyAddress.sin_addr = in_addr(s_addr: 0)
            let anyBind = withUnsafePointer(to: &anyAddress) { pointer in
                pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                    Darwin.bind(outbound, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
                }
            }
            guard anyBind == 0 else {
                let message = socketError()
                Darwin.close(inbound)
                Darwin.close(outbound)
                throw FastDnsError.socket(message)
            }

            var resolver = resolverAddress
            let connected = withUnsafePointer(to: &resolver) { pointer in
                pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                    Darwin.connect(outbound, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
                }
            }
            guard connected == 0 else {
                let message = socketError()
                Darwin.close(inbound)
                Darwin.close(outbound)
                throw FastDnsError.socket("connect \(resolverString): \(message)")
            }

            lock.lock()
            self.inboundFD = inbound
            self.outboundFD = outbound
            self.running = true
            self.clientAddress = nil
            self.lastDownstreamAt = 0
            lock.unlock()

            let listen = Thread { [weak self] in self?.listenLoop() }
            listen.name = "mkg.fastdns.up"
            listen.qualityOfService = .userInitiated
            listenThread = listen

            let receive = Thread { [weak self] in self?.receiveLoop() }
            receive.name = "mkg.fastdns.down"
            receive.qualityOfService = .userInitiated
            receiveThread = receive

            let poll = Thread { [weak self] in self?.pollLoop() }
            poll.name = "mkg.fastdns.poll"
            poll.qualityOfService = .utility
            pollThread = poll

            listen.start()
            receive.start()
            poll.start()
        } catch {
            if inbound >= 0 { Darwin.close(inbound) }
            throw error
        }
    }

    func stop() {
        lock.lock()
        let wasRunning = running
        running = false
        let inbound = inboundFD
        let outbound = outboundFD
        inboundFD = -1
        outboundFD = -1
        clientAddress = nil
        lock.unlock()

        if wasRunning {
            if inbound >= 0 { Darwin.close(inbound) }
            if outbound >= 0 { Darwin.close(outbound) }
        }
        listenThread = nil
        receiveThread = nil
        pollThread = nil
    }

    func snapshot() -> FastDnsStats {
        lock.lock()
        defer { lock.unlock() }
        return FastDnsStats(
            packetsUp: packetsUp,
            bytesUp: bytesUp,
            packetsDown: packetsDown,
            bytesDown: bytesDown,
            dnsFailures: dnsFailures,
            responses: responses,
            lastError: lastError
        )
    }

    // MARK: - Loops

    private func listenLoop() {
        var buffer = [UInt8](repeating: 0, count: FastDnsWire.maxPacket)
        while isRunning {
            let inbound = currentInboundFD()
            guard inbound >= 0 else { break }
            var from = sockaddr_in()
            var fromLength = socklen_t(MemoryLayout<sockaddr_in>.size)
            let count = buffer.withUnsafeMutableBytes { raw -> Int in
                withUnsafeMutablePointer(to: &from) { pointer in
                    pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) { address in
                        Darwin.recvfrom(inbound, raw.baseAddress, raw.count, 0, address, &fromLength)
                    }
                }
            }
            if count <= 0 {
                if !isRunning { break }
                if errno == EINTR || errno == EAGAIN || errno == EWOULDBLOCK { continue }
                recordError("receive failed: \(socketError())")
                continue
            }
            lock.lock()
            clientAddress = from
            clientLength = fromLength
            packetsUp += 1
            bytesUp += UInt64(count)
            lock.unlock()
            let payload = Array(buffer[0..<count])
            _ = sendQuery(payload: payload, payloadLength: payload.count)
        }
    }

    private func receiveLoop() {
        var buffer = [UInt8](repeating: 0, count: FastDnsWire.maxPacket)
        while isRunning {
            let outbound = currentOutboundFD()
            guard outbound >= 0 else { break }
            let count = buffer.withUnsafeMutableBytes { raw in
                Darwin.recv(outbound, raw.baseAddress, raw.count, 0)
            }
            if count <= 0 {
                if !isRunning { break }
                let code = errno
                if code == EAGAIN || code == EWOULDBLOCK || code == EINTR { continue }
                lock.lock()
                dnsFailures += 1
                lock.unlock()
                recordError("receive failed: \(socketError(code))")
                continue
            }
            let data = Array(buffer[0..<count])
            guard let response = FastDnsWire.parseResponse(data, expectedLabels: nameLabels) else {
                lock.lock()
                dnsFailures += 1
                lock.unlock()
                recordError("unparseable DNS response (\(count) bytes)")
                continue
            }
            guard response.matchesSession else { continue }
            lock.lock()
            responses += 1
            lock.unlock()
            guard response.rcode == 0 else {
                lock.lock()
                dnsFailures += 1
                lock.unlock()
                recordError("relay answered rcode \(response.rcode)")
                continue
            }
            guard let payload = response.payload, !payload.isEmpty else { continue }
            guard deliver(payload: payload) else { continue }
            lock.lock()
            packetsDown += 1
            bytesDown += UInt64(payload.count)
            lastDownstreamAt = Date().timeIntervalSince1970
            lock.unlock()
        }
    }

    private func pollLoop() {
        while isRunning {
            let now = Date().timeIntervalSince1970
            lock.lock()
            let active = now - lastDownstreamAt < 2.0
            let hasClient = clientAddress != nil
            lock.unlock()
            let interval = active ? 0.010 : 0.020
            Thread.sleep(forTimeInterval: interval)
            if !isRunning { break }
            if hasClient {
                _ = sendQuery(payload: nil, payloadLength: 0)
            }
        }
    }

    // MARK: - Wire I/O

    private func sendQuery(payload: [UInt8]?, payloadLength: Int) -> Bool {
        guard isRunning else { return false }
        let outbound = currentOutboundFD()
        guard outbound >= 0 else { return false }

        sendLock.lock()
        let id = nextQueryID
        nextQueryID = nextQueryID &+ 1
        let query: [UInt8]
        do {
            query = try FastDnsWire.buildQuery(id: id, nameEncoded: nameWire, payload: payload, payloadLength: payloadLength)
        } catch {
            sendLock.unlock()
            recordError("query build failed: \(error.localizedDescription)")
            return false
        }
        let sent = query.withUnsafeBytes { raw in
            Darwin.send(outbound, raw.baseAddress, raw.count, 0)
        }
        sendLock.unlock()
        if sent <= 0 {
            if !isRunning { return false }
            lock.lock()
            dnsFailures += 1
            lock.unlock()
            recordError("send failed: \(socketError())")
            return false
        }
        return true
    }

    private func deliver(payload: [UInt8]) -> Bool {
        lock.lock()
        guard let target = clientAddress, clientLength > 0 else { lock.unlock(); return false }
        let inbound = inboundFD
        lock.unlock()
        guard inbound >= 0 else { return false }

        var destination = target
        let destinationLength = clientLength
        let sent = payload.withUnsafeBytes { raw in
            withUnsafePointer(to: &destination) { pointer in
                pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) { address in
                    Darwin.sendto(inbound, raw.baseAddress, raw.count, 0, address, destinationLength)
                }
            }
        }
        if sent <= 0 {
            if isRunning { recordError("downstream send failed: \(socketError())") }
            return false
        }
        return true
    }

    // MARK: - Helpers

    private var isRunning: Bool {
        lock.lock()
        defer { lock.unlock() }
        return running
    }

    private func currentInboundFD() -> Int32 {
        lock.lock()
        defer { lock.unlock() }
        return inboundFD
    }

    private func currentOutboundFD() -> Int32 {
        lock.lock()
        defer { lock.unlock() }
        return outboundFD
    }

    private func recordError(_ message: String) {
        lock.lock()
        lastError = String(message.prefix(200))
        lock.unlock()
    }

    private func tuneSocket(_ fd: Int32) {
        var size = Int32(socketBufferBytes)
        _ = withUnsafePointer(to: &size) {
            Darwin.setsockopt(fd, SOL_SOCKET, SO_RCVBUF, UnsafeRawPointer($0), socklen_t(MemoryLayout<Int32>.size))
        }
        _ = withUnsafePointer(to: &size) {
            Darwin.setsockopt(fd, SOL_SOCKET, SO_SNDBUF, UnsafeRawPointer($0), socklen_t(MemoryLayout<Int32>.size))
        }
    }

    private func setReceiveTimeout(_ fd: Int32, seconds: Int, microseconds: Int) {
        var timeout = timeval(tv_sec: seconds, tv_usec: Int32(microseconds))
        _ = withUnsafePointer(to: &timeout) {
            Darwin.setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, UnsafeRawPointer($0), socklen_t(MemoryLayout<timeval>.size))
        }
    }

    private func socketError(_ code: Int32 = errno) -> String {
        String(cString: strerror(code))
    }

    private static func parseResolver(_ value: String) throws -> sockaddr_in {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        let tokens = trimmed.split(separator: ":", omittingEmptySubsequences: false)
        guard tokens.count == 1 || tokens.count == 2 else { throw FastDnsError.invalidResolver }
        let host = String(tokens[0])
        let port: Int
        if tokens.count == 2 {
            guard let parsed = Int(tokens[1]), (1...65535).contains(parsed) else { throw FastDnsError.invalidResolver }
            port = parsed
        } else {
            port = 53
        }
        var address = sockaddr_in()
        address.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        address.sin_family = sa_family_t(AF_INET)
        address.sin_port = in_port_t(UInt16(port).bigEndian)
        guard inet_pton(AF_INET, host, &address.sin_addr) == 1 else { throw FastDnsError.invalidResolver }
        return address
    }

    deinit {
        stop()
    }
}
