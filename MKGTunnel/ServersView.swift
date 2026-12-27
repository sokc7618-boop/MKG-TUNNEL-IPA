import SwiftUI
import UIKit

private struct QRPayload: Identifiable {
    let id = UUID()
    let server: TunnelServer
    let uri: String
}

private struct ServerFolder: Identifiable {
    let id: String
    let title: String
    let subtitle: String
    let locked: Bool
    let items: [TunnelServer]
}

struct ServersView: View {
    @EnvironmentObject private var state: AppState
    @State private var searchText = ""
    @State private var collapsedFolders: Set<String> = []
    @State private var showImportSheet = false
    @State private var showAddSheet = false
    @State private var editingServer: TunnelServer? = nil
    @State private var qrPayload: QRPayload? = nil
    @State private var toastMessage: String? = nil

    private var isDark: Bool { state.isDarkMode }

    private var visibleServers: [TunnelServer] {
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return state.servers.filter { srv in
            let isSmart = !srv.isCustom && srv.proto == .fastdns
            guard srv.isCustom || isSmart else { return false }
            guard !q.isEmpty else { return true }
            return srv.name.lowercased().contains(q)
                || srv.country.lowercased().contains(q)
                || srv.host.lowercased().contains(q)
                || srv.proto.rawValue.lowercased().contains(q)
        }
    }

    private var folders: [ServerFolder] {
        let smart = visibleServers
            .filter { !$0.isCustom && $0.proto == .fastdns }
            .sorted { lhs, rhs in
                if lhs.isFavourite != rhs.isFavourite { return lhs.isFavourite }
                return (lhs.latency ?? 9999) < (rhs.latency ?? 9999)
            }
        let local = visibleServers
            .filter { $0.isCustom }
            .sorted { lhs, rhs in
                if lhs.isFavourite != rhs.isFavourite { return lhs.isFavourite }
                return (lhs.latency ?? 9999) < (rhs.latency ?? 9999)
            }
        var result: [ServerFolder] = []
        if !smart.isEmpty {
            result.append(ServerFolder(
                id: "smart",
                title: "Smart Axiata",
                subtitle: "Smart Axiata · OpenVPN DNS",
                locked: true,
                items: smart
            ))
        }
        if !local.isEmpty {
            result.append(ServerFolder(
                id: "local",
                title: state.strings.localLabel,
                subtitle: state.strings.localLabel,
                locked: false,
                items: local
            ))
        }
        return result
    }

    var body: some View {
        AppNavigationStack {
            VStack(spacing: 0) {
                if let toastMessage {
                    Text(toastMessage)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 7)
                        .background(MKGTheme.navy)
                }

                if state.connected {
                    HStack(spacing: 8) {
                        Image(systemName: "lock.fill")
                        Text(state.strings.disconnectToSwitch)
                            .font(.system(size: 12, weight: .medium))
                        Spacer()
                    }
                    .foregroundStyle(MKGTheme.amber)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                    .background(MKGTheme.amber.opacity(0.12))
                }

                HStack {
                    Text("\(visibleServers.count) servers")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(MKGTheme.secondaryText(isDark))
                    Spacer()
                    Menu {
                        Button {
                            let clip = UIPasteboard.general.string ?? ""
                            let count = state.importLinks(clip)
                            flashToast(count > 0 ? "Imported \(count) server(s)" : "Clipboard is empty or invalid")
                        } label: {
                            Label("Import from Clipboard", systemImage: "doc.on.clipboard")
                        }
                        Button {
                            showImportSheet = true
                        } label: {
                            Label("Import from Website / Links / Sub / JSON", systemImage: "icloud.and.arrow.down")
                        }
                        Button {
                            showAddSheet = true
                        } label: {
                            Label("Add Local Server", systemImage: "plus.circle")
                        }
                        Divider()
                        Button {
                            Task {
                                let (ok, count) = await state.refreshCatalogue()
                                flashToast(ok ? "Server JSON updated: \(count)" : (state.catalogueStatus ?? "Update failed"))
                            }
                        } label: {
                            Label(state.isUpdatingCatalogue ? "Updating Server JSON..." : "Update Server JSON", systemImage: "arrow.triangle.2.circlepath")
                        }
                        .disabled(state.isUpdatingCatalogue)
                    } label: {
                        Image(systemName: "plus")
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundStyle(MKGTheme.primary)
                            .frame(width: 34, height: 34)
                    }
                }
                .padding(.horizontal, 18)
                .padding(.top, 6)

                HStack(spacing: 8) {
                    searchBar
                    Button {
                        state.pingAllServers()
                    } label: {
                        if state.isPingingAll {
                            ProgressView().scaleEffect(0.8)
                                .frame(width: 42, height: 42)
                        } else {
                            Image(systemName: "speedometer")
                                .font(.system(size: 17, weight: .semibold))
                                .foregroundStyle(MKGTheme.brandRose)
                                .frame(width: 42, height: 42)
                        }
                    }
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 8)

                if folders.isEmpty {
                    Spacer()
                    VStack(spacing: 8) {
                        Image(systemName: "icloud.slash")
                            .font(.system(size: 28, weight: .semibold))
                            .foregroundStyle(MKGTheme.secondaryText(isDark))
                        Text(searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? state.strings.noServersTitle : "No matches")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundStyle(MKGTheme.primaryText(isDark))
                        Text(searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? state.strings.noServersMessage : "Clear the search to see all servers.")
                            .font(.system(size: 11.5))
                            .foregroundStyle(MKGTheme.secondaryText(isDark))
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 36)
                        if !searchText.isEmpty {
                            Button("Clear search") { searchText = "" }
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(MKGTheme.primary)
                        }
                    }
                    Spacer()
                } else {
                    ScrollView {
                        LazyVStack(spacing: 10) {
                            ForEach(folders) { folder in
                                let expanded = !collapsedFolders.contains(folder.id)
                                folderHeader(folder, expanded: expanded)
                                if expanded {
                                    ForEach(folder.items) { server in
                                        serverRow(server)
                                    }
                                }
                            }
                        }
                        .padding(.horizontal, 18)
                        .padding(.top, 4)
                        .padding(.bottom, 26)
                    }
                }
            }
            .background(MKGTheme.bg(isDark))
            .navigationTitle(state.strings.tabServers)
            .navigationBarTitleDisplayMode(.inline)
            .sheet(isPresented: $showImportSheet) {
                ImportSheet().environmentObject(state)
            }
            .sheet(isPresented: $showAddSheet) {
                LocalServerEditorSheet(existing: nil).environmentObject(state)
            }
            .sheet(item: $editingServer) { srv in
                LocalServerEditorSheet(existing: srv).environmentObject(state)
            }
            .sheet(item: $qrPayload) { payload in
                QRCodeSheet(server: payload.server, uri: payload.uri)
            }
        }
        .tint(MKGTheme.primary)
    }

    private var searchBar: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(MKGTheme.secondaryText(isDark))
            TextField(state.strings.searchServers, text: $searchText)
                .font(.system(size: 13))
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            if !searchText.isEmpty {
                Button {
                    searchText = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(MKGTheme.secondaryText(isDark))
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
        .background(MKGTheme.card(isDark), in: Capsule())
        .overlay(Capsule().stroke(MKGTheme.outline(isDark), lineWidth: 1))
    }

    private func folderHeader(_ folder: ServerFolder, expanded: Bool) -> some View {
        Button {
            if expanded { collapsedFolders.insert(folder.id) }
            else { collapsedFolders.remove(folder.id) }
        } label: {
            HStack(spacing: 10) {
                Image(systemName: expanded ? "folder.fill" : "folder")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(MKGTheme.brandRose)
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 5) {
                        Text(folder.title)
                            .font(.system(size: 13.5, weight: .bold))
                            .foregroundStyle(MKGTheme.primaryText(isDark))
                        if folder.locked {
                            Image(systemName: "lock.fill")
                                .font(.system(size: 10))
                                .foregroundStyle(MKGTheme.secondaryText(isDark))
                        }
                    }
                    Text("\(folder.subtitle) · \(folder.items.count) server(s)")
                        .font(.system(size: 10.5))
                        .foregroundStyle(MKGTheme.secondaryText(isDark))
                        .lineLimit(1)
                }
                Spacer()
                Image(systemName: expanded ? "chevron.up" : "chevron.down")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(MKGTheme.secondaryText(isDark))
            }
            .padding(12)
            .background(MKGTheme.card(isDark))
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(MKGTheme.outline(isDark), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }

    private func serverRow(_ server: TunnelServer) -> some View {
        let editable = server.isCustom
        let selected = state.selectedServerID == server.id && !state.autoServerEnabled
        let uri = V2RayShareUri.build(from: server)

        return HStack(spacing: 11) {
            ServerIconView(
                iconUrl: server.iconUrl,
                countryCode: nil,
                flag: server.flag,
                size: 36,
                isDark: isDark
            )

            VStack(alignment: .leading, spacing: 2) {
                Text(server.name)
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(MKGTheme.primaryText(isDark))
                    .lineLimit(1)
                Text(server.country.isEmpty ? "Unknown" : server.country)
                    .font(.system(size: 10.5))
                    .foregroundStyle(MKGTheme.secondaryText(isDark))
                    .lineLimit(1)
                Text(server.isCustom ? state.strings.localLabel : "Smart Axiata · Locked")
                    .font(.system(size: 10))
                    .foregroundStyle(MKGTheme.secondaryText(isDark))
                    .lineLimit(1)
                HStack(spacing: 6) {
                    Text(server.proto.rawValue.uppercased())
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(MKGTheme.brandRose)
                    if let latency = server.latency {
                        Text("\(latency) ms")
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundStyle(latency < 60 ? MKGTheme.connected : (latency < 120 ? MKGTheme.busy : MKGTheme.error))
                    }
                    if !editable {
                        Image(systemName: "lock.fill")
                            .font(.system(size: 9))
                            .foregroundStyle(MKGTheme.secondaryText(isDark))
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Button {
                state.toggleFavourite(server)
            } label: {
                Image(systemName: server.isFavourite ? "star.fill" : "star")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(server.isFavourite ? MKGTheme.gold : MKGTheme.secondaryText(isDark))
                    .frame(width: 30, height: 34)
            }
            .buttonStyle(.plain)

            Button {
                connect(server)
            } label: {
                Image(systemName: "play.fill")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(MKGTheme.connected)
                    .frame(width: 30, height: 34)
            }
            .buttonStyle(.plain)

            if editable {
                Menu {
                    Button {
                        editingServer = server
                    } label: {
                        Label("Edit", systemImage: "pencil")
                    }
                    if let uri {
                        Button {
                            UIPasteboard.general.string = uri
                            flashToast("Share link copied")
                        } label: {
                            Label("Copy", systemImage: "doc.on.doc")
                        }
                        Button {
                            qrPayload = QRPayload(server: server, uri: uri)
                        } label: {
                            Label("Show QR", systemImage: "qrcode")
                        }
                    }
                    Button(role: .destructive) {
                        state.deleteServer(server)
                    } label: {
                        Label("Delete", systemImage: "trash")
                    }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(MKGTheme.secondaryText(isDark))
                        .frame(width: 26, height: 34)
                }
            }
        }
        .padding(13)
        .background(MKGTheme.card(isDark))
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(selected ? MKGTheme.brandRose.opacity(0.45) : MKGTheme.outline(isDark), lineWidth: selected ? 1.5 : 1)
        )
        .contentShape(Rectangle())
        .onTapGesture {
            if state.status != .disconnected {
                flashToast("Stop VPN before changing Server or Network")
            } else {
                state.select(server)
            }
        }
    }

    private func connect(_ server: TunnelServer) {
        if state.status != .disconnected {
            flashToast("Stop VPN before changing Server or Network")
            return
        }
        state.select(server)
        state.toggleConnection()
    }

    private func flashToast(_ msg: String) {
        toastMessage = msg
        Task {
            try? await Task.sleep(nanoseconds: 2_200_000_000)
            if toastMessage == msg { toastMessage = nil }
        }
    }
}
