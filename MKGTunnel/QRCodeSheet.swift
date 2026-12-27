import CoreImage.CIFilterBuiltins
import SwiftUI
import UIKit

struct QRCodeSheet: View {
    let server: TunnelServer
    let uri: String
    @Environment(\.dismiss) private var dismiss
    @State private var copied = false

    private let context = CIContext()
    private let filter = CIFilter.qrCodeGenerator()

    var body: some View {
        AppNavigationStack {
            VStack(spacing: 18) {
                Text("\(server.flag) \(server.name)")
                    .font(.system(size: 18, weight: .bold))
                Text("\(server.proto.rawValue) · \(server.country)")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)

                if let image = generateQRCode(from: uri) {
                    Image(uiImage: image)
                        .interpolation(.none)
                        .resizable()
                        .scaledToFit()
                        .frame(width: 220, height: 220)
                        .padding(16)
                        .background(Color.white, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                        .shadow(color: .black.opacity(0.1), radius: 10, y: 4)
                }

                Text(uri)
                    .font(.system(size: 10, design: .monospaced))
                    .lineLimit(3)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 20)

                Button {
                    UIPasteboard.general.string = uri
                    copied = true
                    Task {
                        try? await Task.sleep(nanoseconds: 1_500_000_000)
                        copied = false
                    }
                } label: {
                    Label(copied ? "Copied!" : "Copy Share URI", systemImage: copied ? "checkmark" : "doc.on.doc")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(MKGTheme.primary, in: RoundedRectangle(cornerRadius: 14))
                }
                .padding(.horizontal, 24)

                Spacer()
            }
            .padding(.top, 24)
            .navigationTitle("Share QR")
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .tint(MKGTheme.primary)
    }

    private func generateQRCode(from string: String) -> UIImage? {
        filter.message = Data(string.utf8)
        filter.correctionLevel = "M"
        guard let outputImage = filter.outputImage else { return nil }
        let scaled = outputImage.transformed(by: CGAffineTransform(scaleX: 10, y: 10))
        guard let cgImage = context.createCGImage(scaled, from: scaled.extent) else { return nil }
        return UIImage(cgImage: cgImage)
    }
}
