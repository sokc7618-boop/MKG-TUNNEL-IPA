import SwiftUI
import UIKit

struct LogView: View {
    @EnvironmentObject private var state: AppState
    @State private var selectedLevel: LogLevel = .all
    @State private var copied = false

    private var isDark: Bool { state.isDarkMode }

    private var filteredLogs: [LogEntry] {
        if selectedLevel == .all { return state.logs }
        return state.logs.filter { $0.level == selectedLevel }
    }

    var body: some View {
        AppNavigationStack {
            VStack(spacing: 0) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(LogLevel.allCases) { level in
                            Button {
                                selectedLevel = level
                            } label: {
                                Text(level.rawValue)
                                    .font(.system(size: 11, weight: .bold))
                                    .foregroundStyle(selectedLevel == level ? .white : MKGTheme.primaryText(isDark))
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 6)
                                    .background(selectedLevel == level ? MKGTheme.orange : MKGTheme.elevated(isDark), in: Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                }

                if filteredLogs.isEmpty {
                    Spacer()
                    Text(state.strings.noLogs)
                        .foregroundStyle(MKGTheme.secondaryText(isDark))
                    Spacer()
                } else {
                    List(filteredLogs) { entry in
                        VStack(alignment: .leading, spacing: 3) {
                            HStack(spacing: 6) {
                                Text(entry.timeString)
                                    .font(.system(size: 10, design: .monospaced))
                                    .foregroundStyle(MKGTheme.secondaryText(isDark))
                                Text(entry.level.rawValue)
                                    .font(.system(size: 9, weight: .bold))
                                    .foregroundStyle(levelColor(entry.level))
                                Text(entry.tag)
                                    .font(.system(size: 10, weight: .semibold))
                                    .foregroundStyle(MKGTheme.gold)
                            }
                            Text(entry.message)
                                .font(.system(size: 12, design: .monospaced))
                                .foregroundStyle(MKGTheme.primaryText(isDark))
                        }
                        .padding(.vertical, 2)
                        .listRowBackground(MKGTheme.card(isDark))
                    }
                    .mkgScrollContentBackgroundHidden()
                    .listStyle(.plain)
                }
            }
            .background(MKGTheme.bg(isDark))
            .navigationTitle(state.strings.logsTitle)
            .toolbar {
                ToolbarItemGroup(placement: .navigationBarTrailing) {
                    Button {
                        UIPasteboard.general.string = state.allLogsText
                        copied = true
                        Task {
                            try? await Task.sleep(nanoseconds: 1_500_000_000)
                            copied = false
                        }
                    } label: {
                        Image(systemName: copied ? "checkmark" : "doc.on.doc")
                    }
                    .accessibilityLabel(state.strings.copyLogs)

                    Button(role: .destructive) {
                        state.clearLogs()
                    } label: {
                        Image(systemName: "trash")
                    }
                    .accessibilityLabel(state.strings.clearLogs)
                }
            }
        }
        .tint(MKGTheme.orange)
    }

    private func levelColor(_ level: LogLevel) -> Color {
        switch level {
        case .error: return MKGTheme.red
        case .warn: return MKGTheme.amber
        case .vpn: return MKGTheme.green
        case .info, .all: return MKGTheme.orange
        }
    }
}
