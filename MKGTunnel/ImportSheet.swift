import SwiftUI
import UIKit

struct ImportSheet: View {
    @EnvironmentObject private var state: AppState
    @Environment(\.dismiss) private var dismiss

    @State private var rawLinks = ""
    @State private var subscriptionURL = ""
    @State private var websiteInput = ""
    @State private var websiteCarrier: WebsiteCarrier = .metfone
    @State private var isFetching = false
    @State private var isFetchingWebsite = false
    @State private var statusMessage: String?
    @State private var statusIsError = false

    var body: some View {
        AppNavigationStack {
            Form {
                Section("Import from Website — Metfone · Cellcard · Smart Axiata") {
                    Picker("Carrier", selection: $websiteCarrier) {
                        ForEach(WebsiteCarrier.allCases) { carrier in
                            Text(carrier.title).tag(carrier)
                        }
                    }
                    .pickerStyle(.segmented)

                    TextField("Website Sub Link or UUID", text: $websiteInput)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.URL)

                    HStack {
                        Button("Paste Clipboard") {
                            websiteInput = UIPasteboard.general.string ?? ""
                        }
                        Spacer()
                        Button {
                            importFromWebsite()
                        } label: {
                            HStack(spacing: 6) {
                                if isFetchingWebsite { ProgressView().scaleEffect(0.8) }
                                Text(isFetchingWebsite ? "Importing..." : "Import from Website")
                            }
                        }
                        .font(.system(size: 15, weight: .bold))
                        .disabled(websiteInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isFetchingWebsite)
                    }

                    Text("Paste the Website Sub link (mkg://import?url=… or https://mkg.khmer.qzz.io/… ) or your Website UUID. Smart Axiata: use the Website Sub link for FastDNS (OpenVPN DNS).")
                        .font(.system(size: 10.5))
                        .foregroundStyle(MKGTheme.secondaryText(state.isDarkMode))
                }

                if let msg = statusMessage {
                    Section {
                        Text(msg)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(statusIsError ? MKGTheme.error : MKGTheme.connected)
                    }
                }

                Section("Paste Links or MKG Server JSON (VLESS / FastDNS)") {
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
                            if count > 0 {
                                statusIsError = false
                                statusMessage = "Imported \(count) server(s)."
                                dismiss()
                            } else {
                                statusIsError = true
                                statusMessage = "No valid links or JSON detected."
                            }
                        }
                        .font(.system(size: 15, weight: .bold))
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
                                statusIsError = true
                                statusMessage = err
                            } else {
                                statusIsError = false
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
            }
            .navigationTitle(state.strings.importLinks)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
            }
        }
        .tint(MKGTheme.primary)
    }

    private func importFromWebsite() {
        isFetchingWebsite = true
        statusMessage = nil
        Task {
            let (count, err) = await state.importFromWebsite(input: websiteInput, carrier: websiteCarrier)
            isFetchingWebsite = false
            if let err {
                statusIsError = true
                statusMessage = err
            } else {
                statusIsError = false
                statusMessage = "Imported \(count) \(websiteCarrier.title) server(s) from Website."
                if count > 0 { dismiss() }
            }
        }
    }
}
