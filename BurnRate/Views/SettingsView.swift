import AppKit
import ServiceManagement
import SwiftUI
import UniformTypeIdentifiers

struct SettingsView: View {
    private enum ImportKind { case json, legacy }
    private enum TransferStatus { case idle, success, failure }

    let store: AppStore
    let onBack: () -> Void

    @AppStorage("display_currency") private var currency = "CNY"
    @AppStorage("tray_display") private var display = MenuBarDisplay.monthly
    @AppStorage("panel_language") private var language = "en"
    @State private var loginStatus = SMAppService.mainApp.status
    @State private var includePasswords = false
    @State private var showExporter = false
    @State private var document: BackupDocument?
    @State private var showImporter = false
    @State private var importKind = ImportKind.json
    @State private var showClear = false
    @State private var exported = TransferStatus.idle
    @State private var imported = TransferStatus.idle
    @State private var statusRevision = 0
    @State private var error: String?

    var body: some View {
        VStack(spacing: 0) {
            PanelHeader(title: "settings.title", backTitle: "settings.back", back: onBack).padding(.bottom, 2)
            PanelScroll {
                VStack(alignment: .leading, spacing: 10) {
                    FieldCard {
                        FieldRow(label: Text("settings.displayCurrency")) {
                            PanelCurrencySelect(title: "settings.displayCurrency", currency: Binding(
                                get: { currency },
                                set: { code in
                                    currency = code
                                    store.displayCurrencyChanged(code)
                                }
                            ))
                        }
                        FieldRow(label: Text("settings.language")) {
                            PanelSegments(values: ["en", "zh"], selection: $language) {
                                Text($0 == "zh" ? "language.chinese" : "language.english")
                            }
                            .fixedSize(horizontal: true, vertical: false)
                        }
                        FieldRow(label: Text("settings.trayDisplay"), last: true) {
                            PanelSegments(values: MenuBarDisplay.allCases, selection: $display) {
                                Text($0 == .monthly ? "settings.trayMonthly" : "settings.trayDaily")
                            }
                            .fixedSize(horizontal: true, vertical: false)
                        }
                    }

                    VStack(spacing: 6) {
                        SectionLabel(title: "settings.shortcuts")
                        FieldCard {
                            FieldRow(label: Text("settings.shortcutNew")) { shortcut("⌘ N") }
                            FieldRow(label: Text("settings.shortcutSettings")) { shortcut("⌘ ,") }
                            FieldRow(label: Text("settings.shortcutBack"), last: true) { shortcut("Esc") }
                        }
                    }

                    VStack(spacing: 6) {
                        SectionLabel(title: "settings.dataSection")
                        HStack(spacing: 8) {
                            transferButton(title: "settings.export", symbol: "arrow.down.to.line", status: exported) {
                                do {
                                    document = BackupDocument(data: try store.makeBackup(includePasswords: includePasswords).encode())
                                    showExporter = true
                                } catch {
                                    exported = .failure
                                    statusRevision += 1
                                }
                            }
                            transferButton(title: "settings.import", symbol: "arrow.up.to.line", status: imported) {
                                importKind = .json
                                showImporter = true
                            }
                        }
                    }

                    VStack(alignment: .leading, spacing: 5) {
                        HStack(spacing: 6) {
                            Text("settings.clearData").fontWeight(.medium).foregroundStyle(PanelStyle.danger)
                            Spacer()
                            if showClear {
                                Button {
                                    do {
                                        try store.clear()
                                        showClear = false
                                    } catch { self.error = error.localizedDescription }
                                } label: {
                                    Text("settings.clearDataConfirm").font(.system(size: 11))
                                        .foregroundStyle(PanelStyle.danger)
                                        .padding(.horizontal, 6).padding(.vertical, 3)
                                }
                                .buttonStyle(PanelButtonStyle(kind: .danger, radius: 5))
                                Button("form.cancel") { showClear = false }
                                    .buttonStyle(.plain).font(.system(size: 11)).foregroundStyle(PanelStyle.tertiary)
                            } else {
                                Button { showClear = true } label: {
                                    PanelGlyph(symbol: "trash", size: 17)
                                        .foregroundStyle(PanelStyle.danger).frame(width: 17, height: 17)
                                }
                                .buttonStyle(.plain).accessibilityLabel(Text("settings.clearData"))
                            }
                        }
                        .padding(.horizontal, 12).padding(.vertical, 10)
                        .background(PanelStyle.field, in: .rect(cornerRadius: 8))
                        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(PanelStyle.danger.opacity(0.20)).allowsHitTesting(false))
                        Text("settings.clearDataHint").font(.system(size: 11)).foregroundStyle(PanelStyle.muted)
                            .padding(.horizontal, 4)
                    }

                    FieldCard {
                        if !store.previousVersionImported {
                            FieldRow(label: Text("settings.importLegacy")) {
                                PanelIconButton(title: "settings.importLegacy", symbol: "arrow.up.to.line", size: 20) {
                                    importKind = .legacy
                                    showImporter = true
                                }
                            }
                        }
                        FieldRow(label: Text("settings.includePasswordsShort")) {
                            PanelSwitch(title: "settings.includePasswords", isOn: $includePasswords)
                        }
                        if includePasswords {
                            Text("settings.passwordExportHint").font(.system(size: 11))
                                .foregroundStyle(PanelStyle.tertiary).padding(.horizontal, 12).padding(.bottom, 6)
                        }
                        FieldRow(label: Text("settings.launchAtLogin"), last: true) {
                            PanelSwitch(title: "settings.launchAtLogin", isOn: Binding(
                                get: { loginStatus == .enabled || loginStatus == .requiresApproval },
                                set: { enabled in
                                    do {
                                        if enabled { try SMAppService.mainApp.register() }
                                        else { try SMAppService.mainApp.unregister() }
                                    } catch { self.error = error.localizedDescription }
                                    loginStatus = SMAppService.mainApp.status
                                }
                            ))
                        }
                        if loginStatus == .requiresApproval {
                            Button("settings.loginSettings") { SMAppService.openSystemSettingsLoginItems() }
                                .buttonStyle(.plain).foregroundStyle(PanelStyle.accent)
                                .font(.system(size: 11)).padding(.bottom, 8)
                        }
                    }
                    Button {
                        NSApp.terminate(nil)
                    } label: {
                        Text("app.quit").foregroundStyle(PanelStyle.secondary).frame(maxWidth: .infinity, minHeight: 28)
                    }
                    .buttonStyle(PanelButtonStyle(kind: .secondary))
                    .font(.system(size: 12))
                }
                .padding(.horizontal, 12).padding(.bottom, 12)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            loginStatus = SMAppService.mainApp.status
        }
        .task(id: statusRevision) {
            guard statusRevision > 0 else { return }
            do {
                try await Task.sleep(for: .seconds(2))
                imported = .idle
                exported = .idle
            } catch { }
        }
        .fileExporter(isPresented: $showExporter, document: document, contentType: .json,
            defaultFilename: "burnrate-backup-\(Billing.day(.now)).json") { result in
            defer { document = nil }
            do {
                _ = try result.get()
                exported = .success
            } catch {
                exported = .failure
            }
            statusRevision += 1
        }
        .fileImporter(isPresented: $showImporter,
            allowedContentTypes: importKind == .json ? [.json] : [UTType(filenameExtension: "db") ?? .database, .folder]
        ) { result in
            do {
                let url = try result.get()
                let access = url.startAccessingSecurityScopedResource()
                defer { if access { url.stopAccessingSecurityScopedResource() } }
                switch importKind {
                case .json:
                    try store.restore(Backup.decode(Data(contentsOf: url)))
                case .legacy:
                    let directory = try url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory == true
                    try store.importLegacy(LegacyDatabase.read(directory ? url.appending(path: "burnrate.db") : url))
                }
                imported = .success
            } catch {
                imported = .failure
                if importKind == .legacy { self.error = error.localizedDescription }
            }
            statusRevision += 1
        }
        .fileDialogDefaultDirectory(importKind == .legacy ? LegacyDatabase.defaultURL.deletingLastPathComponent() : nil)
        .fileDialogMessage(importKind == .legacy ? Text("settings.legacyPicker") : Text(""))
        .alert("settings.data", isPresented: Binding(
            get: { error != nil }, set: { if !$0 { error = nil } }
        )) { Button("app.ok", role: .cancel) {} } message: { Text(error ?? "") }
    }

    private func shortcut(_ text: String) -> some View {
        Text(text).font(.system(size: 11, design: .monospaced)).foregroundStyle(PanelStyle.tertiary)
    }

    private func transferButton(
        title: LocalizedStringResource, symbol: String, status: TransferStatus, action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Group {
                switch status {
                case .idle: Label { Text(title) } icon: { Image(systemName: symbol) }
                case .success: Image(systemName: "checkmark").foregroundStyle(PanelStyle.accent)
                case .failure: Text("settings.exportError").foregroundStyle(PanelStyle.danger)
                }
            }
            .font(.system(size: 12))
            .frame(maxWidth: .infinity, minHeight: 32)
        }
        .foregroundStyle(PanelStyle.secondary)
        .buttonStyle(PanelButtonStyle(kind: .secondary))
        .accessibilityLabel(Text(title))
    }
}
