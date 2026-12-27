import Foundation
import Security

/// Wire format used by the fastdns-server relay.
/// A query is a DNSKEY question (QTYPE 48) whose QNAME is the session key. One
/// raw UDP packet is carried in a local EDNS0 option (code 65001). The response
/// repeats the question and adds one DNSKEY answer whose RDATA is
/// flags(2) | protocol(1) | algorithm(1) | payload.
enum FastDnsWire {
    static let typeDNSKEY: UInt16 = 48
    static let typeOPT: UInt16 = 41
    static let optCode: UInt16 = 65001
    static let ednsUDPSize: UInt16 = 4096
    static let maxPacket = 65535

    struct Response {
        let payload: [UInt8]?
        let rcode: Int
        let matchesSession: Bool
    }

    static func newSessionName(relayDomain: String?) -> String {
        var bytes = [UInt8](repeating: 0, count: 16)
        if SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes) != errSecSuccess {
            for i in bytes.indices { bytes[i] = UInt8.random(in: 0...255) }
        }
        let label = bytes.map { String(format: "%02x", $0) }.joined()
        let domain = (relayDomain ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: CharacterSet(charactersIn: "."))
        return domain.isEmpty ? label : "\(label).\(domain)"
    }

    static func encodeName(_ name: String) throws -> [UInt8] {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: CharacterSet(charactersIn: "."))
        guard !trimmed.isEmpty, trimmed.count <= 253 else {
            throw FastDnsError.invalidName
        }
        var out: [UInt8] = []
        for label in trimmed.split(separator: ".", omittingEmptySubsequences: false) {
            let utf8 = Array(label.utf8)
            guard !utf8.isEmpty, utf8.count <= 63 else { throw FastDnsError.invalidName }
            out.append(UInt8(utf8.count))
            out.append(contentsOf: utf8)
        }
        out.append(0)
        return out
    }

    static func buildQuery(
        id: UInt16,
        nameEncoded: [UInt8],
        payload: [UInt8]?,
        payloadLength: Int = 0
    ) throws -> [UInt8] {
        guard payloadLength >= 0, payloadLength <= Int(UInt16.max) - 4 else {
            throw FastDnsError.payloadTooLarge
        }
        let total = 31 + nameEncoded.count + payloadLength
        guard total <= maxPacket else { throw FastDnsError.payloadTooLarge }

        var out = [UInt8](repeating: 0, count: total)
        var p = 0
        writeU16(&out, p, id); p += 2
        writeU16(&out, p, 0x0100); p += 2 // recursion desired
        writeU16(&out, p, 1); p += 2      // QDCOUNT
        writeU16(&out, p, 0); p += 2      // ANCOUNT
        writeU16(&out, p, 0); p += 2      // NSCOUNT
        writeU16(&out, p, 1); p += 2      // ARCOUNT

        out[p..<(p + nameEncoded.count)] = nameEncoded[...]; p += nameEncoded.count
        writeU16(&out, p, typeDNSKEY); p += 2
        writeU16(&out, p, 1); p += 2      // IN

        // OPT pseudo-RR: root name, type 41, class = UDP payload size, TTL 0.
        out[p] = 0; p += 1
        writeU16(&out, p, typeOPT); p += 2
        writeU16(&out, p, ednsUDPSize); p += 2
        writeU32(&out, p, 0); p += 4
        writeU16(&out, p, UInt16(4 + payloadLength)); p += 2
        writeU16(&out, p, optCode); p += 2
        writeU16(&out, p, UInt16(payloadLength)); p += 2
        if let payload, payloadLength > 0 {
            out[p..<(p + payloadLength)] = payload[0..<payloadLength]
            p += payloadLength
        }
        return out
    }

    static func parseResponse(_ data: [UInt8], expectedLabels: [[UInt8]]) -> Response? {
        guard data.count >= 12 else { return nil }
        let flags = u16(data, 2)
        let qdCount = Int(u16(data, 4))
        let anCount = Int(u16(data, 6))
        let rcode = Int(flags & 0x000F)

        var offset = 12
        var matches = false
        for index in 0..<qdCount {
            if index == 0 {
                guard let result = readQuestionName(data, start: offset, expectedLabels: expectedLabels) else { return nil }
                matches = result.matches
                offset = result.next
            } else {
                guard let next = skipName(data, start: offset) else { return nil }
                offset = next
            }
            guard offset + 4 <= data.count else { return nil }
            offset += 4
        }

        var payload: [UInt8]?
        for _ in 0..<anCount {
            guard let next = skipName(data, start: offset) else { return nil }
            offset = next
            guard offset + 10 <= data.count else { return nil }
            let type = u16(data, offset)
            let rdLength = Int(u16(data, offset + 8))
            offset += 10
            guard offset + rdLength <= data.count else { return nil }
            if payload == nil, type == typeDNSKEY, rdLength >= 4 {
                let start = offset + 4
                let length = rdLength - 4
                if length > 0 { payload = Array(data[start..<(start + length)]) }
            }
            offset += rdLength
        }
        return Response(payload: payload, rcode: rcode, matchesSession: matches)
    }

    private static func readQuestionName(
        _ data: [UInt8],
        start: Int,
        expectedLabels: [[UInt8]]
    ) -> (matches: Bool, next: Int)? {
        var offset = start
        var next = -1
        var jumps = 0
        var labelIndex = 0
        var matched = true
        while true {
            guard offset < data.count else { return nil }
            let len = Int(data[offset])
            if len == 0 {
                offset += 1
                break
            }
            if (len & 0xC0) == 0xC0 {
                guard offset + 1 < data.count else { return nil }
                let pointer = ((len & 0x3F) << 8) | Int(data[offset + 1])
                if next < 0 { next = offset + 2 }
                guard pointer < data.count else { return nil }
                offset = pointer
                jumps += 1
                if jumps > 16 { return nil }
                continue
            }
            if (len & 0xC0) != 0 { return nil }
            guard offset + 1 + len <= data.count else { return nil }
            if labelIndex >= expectedLabels.count || len != expectedLabels[labelIndex].count {
                matched = false
            } else if matched {
                let expected = expectedLabels[labelIndex]
                for i in 0..<len {
                    let a = Int(data[offset + 1 + i])
                    let b = Int(expected[i])
                    if a != b && asciiLower(a) != asciiLower(b) {
                        matched = false
                        break
                    }
                }
            }
            labelIndex += 1
            offset += 1 + len
            if labelIndex > 128 { return nil }
        }
        return (matched && labelIndex == expectedLabels.count, next >= 0 ? next : offset)
    }

    private static func skipName(_ data: [UInt8], start: Int) -> Int? {
        var offset = start
        var next = -1
        var jumps = 0
        while true {
            guard offset < data.count else { return nil }
            let len = Int(data[offset])
            if len == 0 {
                offset += 1
                break
            }
            if (len & 0xC0) == 0xC0 {
                guard offset + 1 < data.count else { return nil }
                let pointer = ((len & 0x3F) << 8) | Int(data[offset + 1])
                if next < 0 { next = offset + 2 }
                guard pointer < data.count else { return nil }
                offset = pointer
                jumps += 1
                if jumps > 16 { return nil }
                continue
            }
            if (len & 0xC0) != 0 { return nil }
            offset += 1 + len
            guard offset <= data.count else { return nil }
        }
        return next >= 0 ? next : offset
    }

    private static func asciiLower(_ value: Int) -> Int {
        (value >= 65 && value <= 90) ? value + 32 : value
    }

    private static func u16(_ data: [UInt8], _ offset: Int) -> UInt16 {
        (UInt16(data[offset]) << 8) | UInt16(data[offset + 1])
    }

    private static func writeU16(_ out: inout [UInt8], _ offset: Int, _ value: UInt16) {
        out[offset] = UInt8((value >> 8) & 0xFF)
        out[offset + 1] = UInt8(value & 0xFF)
    }

    private static func writeU32(_ out: inout [UInt8], _ offset: Int, _ value: UInt32) {
        out[offset] = UInt8((value >> 24) & 0xFF)
        out[offset + 1] = UInt8((value >> 16) & 0xFF)
        out[offset + 2] = UInt8((value >> 8) & 0xFF)
        out[offset + 3] = UInt8(value & 0xFF)
    }
}

enum FastDnsError: LocalizedError {
    case invalidName
    case payloadTooLarge
    case invalidResolver
    case socket(String)
    case bind(String)

    var errorDescription: String? {
        switch self {
        case .invalidName: return "FastDNS session name is invalid"
        case .payloadTooLarge: return "FastDNS packet is too large"
        case .invalidResolver: return "FastDNS resolver must be IPv4 or IPv4:port"
        case .socket(let message): return "FastDNS socket error: \(message)"
        case .bind(let message): return "FastDNS relay could not bind: \(message)"
        }
    }
}
