import SwiftUI
import UIKit

private enum ServerOriginFilter: String, CaseIterable, Identifiable {
    case all = "All"
    case local = "Local"
    case admin = "Admin"
    case favs = "Favs"
    var id: String { rawValue }
}

private struct QRPayload: Identifiable {
    let id = UUID()
    let server: TunnelServer
    let uri: String
}

struct ServersView: View {
    @EnvironmentObject private var state: AppState
    @State private var searchText = ""
    @State private var originFilter: ServerOriginFilter = .all
    @State private var selectedProto: TunnelProtocol? = nil
    @State private var showImportSheet = false
    @State private var showAddSheet = false
    @State private var editingServer: TunnelServer? = nil
    @State private var qrPayload: QRPayload? = nil
    @State private var toastMessage: String? = nil

    private var isDark: Bool { state.isDarkMode }

    private var filteredServers: [TunnelServer] {
        state.servers.filter { srv in
            let matchesOrigin: Bool
            switch originFilter {
            case .all: matchesOrigin = true
            case .local: matchesOrigin = srv.isCustom
            case .admin: matchesOrigin = !srv.isCustom
            case .favs: matchesOrigin = srv.isFavourite
            }
            let matchesProto = (selectedProto == nil || srv.proto == selectedProto)
            let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            let matchesSearch = q.isEmpty
                || srv.name.lowercased().contains(q)
                || srv.country.lowercased().contains(q)
                || srv.host.lowercased().contains(q)
                || srv.proto.rawValue.lowercased().contains(q)
            return matchesOrigin && matchesProto && matchesSearch
        }
    }

    var body: some View {
        NavigationStack {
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
                        Image(systemName: "info.circle.fill")
                        Text(state.strings.disconnectToSwitch)
                            .font(.system(size: 12, weight: .medium))
                        Spacer()
                    }
                    .foregroundStyle(MKGTheme.amber)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                    .background(MKGTheme.amber.opacity(0.12))
                }

                // Origin filter (All / Local / Admin / Favs) matching Android ServersScreen
                Picker("", selection: $originFilter) {
                    ForEach(ServerOriginFilter.allCases) { f in
                        Text(f.rawValue).tag(f)
                    }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 16)
                .padding(.top, 8)

                protocolChips

                List {
                    Section {
                        Toggle(isOn: $state.autoServerEnabled) {
                            Label(state.strings.autoServerLabel, systemImage: "bolt.shield.fill")
                                .font(.system(size: 14, weight: .semibold))
                        }
                        .tint(MKGTheme.primary)
                        .listRowBackground(MKGTheme.card(isDark))
                    }

                    Section {
                        ForEach(filteredServers) { server in
                            Button {
                                if server.isPremiumOnly && !state.isPremium {
                                    state.showPremiumSheet = true
                                } else {
                                    state.select(server)
                                }
                            } label: {
                                serverRow(server)
                            }
                            .listRowBackground(MKGTheme.card(isDark))
                            .contextMenu {
                                Button {
                                    state.toggleFavourite(server)
                                } label: {
                                    Label(server.isFavourite ? "Unfavourite" : "Favourite", systemImage: server.isFavourite ? "star.slash" : "star.fill")
                                }
                                if let uri = V2RayShareUri.build(from: server) {
                                    Button {
                                        UIPasteboard.general.string = uri
                                        flashToast("Copied share URI for \(server.name)")
                                    } label: {
                                        Label("Copy URI", systemImage: "doc.on.doc")
                                    }
                                    Button {
                                        qrPayload = QRPayload(server: server, uri: uri)
                                    } label: {
                                        Label("Show QR", systemImage: "qrcode")
                                    }
                                }
                                if server.isCustom {
                                    Button {
                                        editingServer = server
                                    } label: {
                                        Label("Edit", systemImage: "pencil")
                                    }
                                    Button(role: .destructive) {
                                        state.deleteServer(server)
                                    } label: {
                                        Label("Delete", systemImage: "trash")
                                    }
                                }
                            }
                            .swipeActions(edge: .leading, allowsFullSwipe: true) {
                                Button {
                                    state.toggleFavourite(server)
                                } label: {
                                    Label("Fav", systemImage: server.isFavourite ? "star.slash" : "star.fill")
                                }
                                .tint(MKGTheme.gold)
                            }
                            .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                                if server.isCustom {
                                    Button(role: .destructive) {
                                        state.deleteServer(server)
                                    } label: {
                                        Label("Delete", systemImage: "trash")
                                    }
                                    Button {
                                        editingServer = server
                                    } label: {
                                        Label("Edit", systemImage: "pencil")
                                    }
                                    .tint(MKGTheme.primary)
                                }
                            }
                        }
                    }
                }
                .scrollContentBackground(.hidden)
                .listStyle(.insetGrouped)
            }
            .background(MKGTheme.bg(isDark))
            .navigationTitle(state.strings.tabServers)
            .searchable(text: $searchText, prompt: state.strings.searchServers)
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button {
                        state.pingAllServers()
                    } label: {
                        if state.isPingingAll {
                            ProgressView().scaleEffect(0.8)
                        } else {
                            Image(systemName: "bolt.horizontal.fill")
                        }
                    }

                    Menu {
                        Button {
                            let clip = UIPasteboard.general.string ?? ""
                            let count = state.importLinks(clip)
                            flashToast(count > 0 ? "Imported \(count) server(s) from clipboard" : "No valid URI in clipboard")
                        } label: {
                            Label("Import from Clipboard", systemImage: "doc.on.clipboard")
                        }
                        Button {
                            showImportSheet = true
                        } label: {
                            Label("Import Links / Subscription", systemImage: "square.and.arrow.down")
                        }
                        Button {
                            showAddSheet = true
                        } label: {
                            Label("Add Local Server", systemImage: "plus.circle")
                        }
                    } label: {
                        Image(systemName: "plus")
                    }
                }
            }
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

    private func flashToast(_ msg: String) {
        toastMessage = msg
        Task {
            try? await Task.sleep(nanoseconds: 2_200_000_000)
            if toastMessage == msg { toastMessage = nil }
        }
    }

    private var protocolChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                chipButton(title: state.strings.allProtocols, active: selectedProto == nil) {
                    selectedProto = nil
                }
                ForEach(TunnelProtocol.allCases) { proto in
                    chipButton(title: proto.rawValue, active: selectedProto == proto) {
                        selectedProto = (selectedProto == proto) ? nil : proto
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
        }
    }

    private func chipButton(title: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(active ? .white : MKGTheme.primaryText(isDark))
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(active ? MKGTheme.primary : MKGTheme.card(isDark), in: Capsule())
                .overlay(Capsule().stroke(active ? Color.clear : MKGTheme.outline(isDark), lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    private func serverRow(_ server: TunnelServer) -> some View {
        HStack(spacing: 12) {
            Text(server.flag)
                .font(.system(size: 22))
                .frame(width: 42, height: 42)
                .background(MKGTheme.elevated(isDark), in: RoundedRectangle(cornerRadius: 12))

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 5) {
                    Text(server.name)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(MKGTheme.primaryText(isDark))
                    if server.isFavourite {
                        Image(systemName: "star.fill")
                            .font(.system(size: 9))
                            .foregroundStyle(MKGTheme.gold)
                    }
                    if server.isPremiumOnly {
                        Image(systemName: "crown.fill")
                            .font(.system(size: 9))
                            .foregroundStyle(MKGTheme.gold)
                    }
                    Text(server.isCustom ? state.strings.customBadge : state.strings.adminBadge)
                        .font(.system(size: 7.5, weight: .bold))
                        .foregroundStyle(server.isCustom ? MKGTheme.primary : MKGTheme.secondaryText(isDark))
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1)
                        .background((server.isCustom ? MKGTheme.primary : MKGTheme.secondaryText(isDark)).opacity(0.14), in: Capsule())
                }
                HStack(spacing: 6) {
                    Text(server.proto.rawValue)
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1.5)
                        .background(Color(hex: server.proto.badgeColorHex), in: Capsule())
                    Text(server.country)
                        .font(.system(size: 11))
                        .foregroundStyle(MKGTheme.secondaryText(isDark))
                        .lineLimit(1)
                }
            }

            Spacer()

            if let latency = server.latency {
                Text("\(latency) ms")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(latency < 60 ? MKGTheme.connected : (latency < 120 ? MKGTheme.busy : MKGTheme.error))
            }
            if !state.autoServerEnabled && state.selectedServer?.id == server.id {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(MKGTheme.primary)
            }
        }
        .padding(.vertical, 4)
    }
}
