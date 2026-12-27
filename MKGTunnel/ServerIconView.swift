import CryptoKit
import SwiftUI
import UIKit

/// Downloads and caches the catalogue `icon` URLs (https, <= 2 MB) in memory
/// and on disk. Falls back to the country flag or the MKG mark when unavailable.
final class ServerIconCache {
    static let shared = ServerIconCache()
    private let memory = NSCache<NSString, UIImage>()
    private let maxBytes = 2_000_000
    private let lock = NSLock()

    private init() {
        memory.countLimit = 64
    }

    func cached(_ url: String?) -> UIImage? {
        guard let url else { return nil }
        return memory.object(forKey: url as NSString)
    }

    func load(_ rawUrl: String?) async -> UIImage? {
        guard let url = rawUrl?.trimmingCharacters(in: .whitespacesAndNewlines),
              url.lowercased().hasPrefix("https://"), url.count <= 2048 else {
            return nil
        }
        if let cached = cached(url) { return cached }
        let file = cacheFile(url)
        if let image = await Task.detached(priority: .utility, operation: { Self.readImage(file) }).value {
            cacheMemory(url, image)
            return image
        }
        do {
            var request = URLRequest(url: URL(string: url)!)
            request.timeoutInterval = 10
            request.setValue("MKG-TUNNEL-iOS/icon", forHTTPHeaderField: "User-Agent")
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode),
                  data.count > 0, data.count <= maxBytes,
                  let image = UIImage(data: data) else {
                return nil
            }
            cacheMemory(url, image)
            Task.detached(priority: .utility) { Self.writeImage(file, data: data) }
            return image
        } catch {
            return nil
        }
    }

    func prefetch(_ urls: [String?]) {
        let unique = Array(Set(urls.compactMap { $0 })).prefix(64)
        Task.detached(priority: .utility) { [weak self] in
            for url in unique {
                _ = await self?.load(url)
            }
        }
    }

    private func cacheMemory(_ url: String, _ image: UIImage) {
        memory.setObject(image, forKey: url as NSString)
    }

    private func cacheDirectory() -> URL? {
        guard let base = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first else { return nil }
        let dir = base.appendingPathComponent("server_icons", isDirectory: true)
        if !FileManager.default.fileExists(atPath: dir.path) {
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        return dir
    }

    private func cacheFile(_ url: String) -> URL? {
        guard let dir = cacheDirectory() else { return nil }
        let digest = SHA256.hash(data: Data(url.utf8))
        let name = digest.map { String(format: "%02x", $0) }.joined() + ".img"
        return dir.appendingPathComponent(name)
    }

    private static func readImage(_ file: URL?) -> UIImage? {
        guard let file, let data = try? Data(contentsOf: file), data.count > 0, data.count <= 2_000_000 else {
            return nil
        }
        return UIImage(data: data)
    }

    private static func writeImage(_ file: URL?, data: Data) {
        guard let file else { return }
        try? data.write(to: file, options: .atomic)
    }
}

struct ServerIconView: View {
    let iconUrl: String?
    let countryCode: String?
    let flag: String?
    let size: CGFloat
    var isDark: Bool = false

    @State private var image: UIImage?

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.35, style: .continuous)
                .fill(MKGTheme.elevated(isDark))
            RoundedRectangle(cornerRadius: size * 0.35, style: .continuous)
                .stroke(MKGTheme.outline(isDark), lineWidth: 1)

            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(width: size, height: size)
                    .clipShape(RoundedRectangle(cornerRadius: size * 0.35, style: .continuous))
            } else {
                let code = (countryCode ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                if code.count == 2 {
                    Text(CountryFlags.emoji(code))
                        .font(.system(size: size * 0.46))
                } else if let flag, !flag.isEmpty, flag != "🌐" {
                    Text(flag)
                        .font(.system(size: size * 0.46))
                } else {
                    MKGLogo(size: size * 0.72)
                }
            }
        }
        .frame(width: size, height: size)
        .task(id: iconUrl) {
            image = ServerIconCache.shared.cached(iconUrl)
            if image == nil, iconUrl != nil {
                image = await ServerIconCache.shared.load(iconUrl)
            }
        }
    }
}

enum CountryFlags {
    private static let table: [String: String] = [
        "KH": "🇰🇭", "TH": "🇹🇭", "SG": "🇸🇬", "VN": "🇻🇳",
        "US": "🇺🇸", "JP": "🇯🇵", "KR": "🇰🇷", "HK": "🇭🇰",
        "MY": "🇲🇾", "ID": "🇮🇩", "PH": "🇵🇭", "IN": "🇮🇳",
        "CN": "🇨🇳", "TW": "🇹🇼", "GB": "🇬🇧", "DE": "🇩🇪",
        "FR": "🇫🇷", "NL": "🇳🇱", "AE": "🇦🇪", "AU": "🇦🇺",
    ]

    static func emoji(_ code: String) -> String {
        table[code.uppercased()] ?? "🌐"
    }
}
