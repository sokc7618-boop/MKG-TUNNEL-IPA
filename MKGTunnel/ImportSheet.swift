import SwiftUI
import UIKit

struct ImportSheet: View {
    @EnvironmentObject private var state: AppState
    @Environment(\.dismiss) private var dismiss

    @State private var rawLinks = ""
    @State private var subscriptionURL = ""
    @State private var isFetching = false
    @State private var statusMessage: String?

    var body: some View {
        NavigationStack {
            Form {
                Section("Paste Links (vless://, vmess://, trojan://, hy2://, ss://, socks://)") {
                    TextEditor(text: $rawLinks)
                        .frame(minHeight: 110)
                        .font(.system(size: 12, design: .monospaced))
                    HStack {
                        Button("Paste Clipboard") {
                            rawLinks = UIPasteboard.general.string ?? ""
                        }
                        Spacer()
                        Button("Import Links") {
                            let count = state.importLinks(rawLinks)
                            statusMessage = count > 0
                                ? "Imported \(count) server(s)."
                                : "No valid links detected."
                            if count > 0 {
                                dismiss()
                            }
                        }
                        .bold()
                        .disabled(rawLinks.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                }

                Section("Subscription URL") {
                    TextField("https://example.com/sub", text: $subscriptionURL)
                        .textInputAutocapitalization(.never)
                        .keyboardType(.URL)
                        .autocorrectionDisabled()

                    Button {
                        isFetching = true
                        statusMessage = nil
                        Task {
                            let (count, err) = await state.importSubscription(from: subscriptionURL)
                            isFetching = false
                            if let err {
                                statusMessage = err
                            } else {
                                statusMessage = "Imported \(count) server(s) from subscription."
                                if count > 0 { dismiss() }
                            }
                        }
                    } label: {
                        HStack {
                            if isFetching { ProgressView().scaleEffect(0.8) }
                            Text(isFetching ? "Fetching..." : "Fetch Subscription")
                        }
                    }
                    .disabled(subscriptionURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isFetching)
                }

                if let msg = statusMessage {
                    Section {
                        Text(msg)
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(MKGTheme.orange)
                    }
                }
            }
            .navigationTitle(state.strings.importLinks)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
            }
        }
        .tint(MKGTheme.orange)
    }
}
