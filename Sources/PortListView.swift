import AppKit
import ServiceManagement
import SwiftUI

struct PortListView: View {
    @ObservedObject var store: PortStore
    @ObservedObject var alerts: ExposureAlerts
    @State private var search = ""
    @State private var opensAtLogin = SMAppService.mainApp.status == .enabled

    private var filtered: [Listener] {
        guard !search.isEmpty else { return store.listeners }
        return store.listeners.filter {
            "\($0.port) \($0.name) \($0.directory ?? "") \($0.container?.image ?? "")".localizedCaseInsensitiveContains(search)
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            TextField("Filter by port, process, or folder", text: $search)
                .textFieldStyle(.roundedBorder)
                .padding(12)
            Divider()
            if filtered.isEmpty {
                Text(!store.hasLoaded ? "Scanning…" : search.isEmpty ? "Nothing is listening" : "No matches")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        section("Dev processes", .dev)
                        section("Docker", .docker)
                        section("Apps and tools", .other)
                    }
                    .padding(.vertical, 6)
                }
            }
            if let message = store.error ?? alerts.problem {
                Divider()
                Text(message).font(.caption).foregroundStyle(.red)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 12).padding(.vertical, 8)
            }
            Divider()
            HStack(spacing: 14) {
                Toggle("Alert on new network ports", isOn: $alerts.isEnabled)
                    .help("Notifies you when something new starts listening beyond localhost")
                Toggle("Open at login", isOn: $opensAtLogin)
                    .onChange(of: opensAtLogin) { _, enabled in setOpensAtLogin(enabled) }
                Spacer()
                Button("Quit") { NSApp.terminate(nil) }
            }
            .toggleStyle(.checkbox)
            .controlSize(.small)
            .padding(.horizontal, 12).padding(.vertical, 8)
        }
        .frame(width: 480, height: 540)
    }

    @ViewBuilder
    private func section(_ title: String, _ kind: Listener.Kind) -> some View {
        let items = filtered.filter { $0.kind == kind }
        if !items.isEmpty {
            HStack {
                Text(title).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                Spacer()
                if kind == .dev { killAll(items) }
            }
            .controlSize(.small)
            .padding(.horizontal, 12).padding(.top, 8).padding(.bottom, 2)
            ForEach(items) { PortRow(listener: $0, store: store) }
        }
    }

    /// Acts on the visible rows only, so filtering first narrows what gets killed.
    @ViewBuilder
    private func killAll(_ items: [Listener]) -> some View {
        let count = Set(items.map(\.pid)).count
        let label = search.isEmpty ? "Kill all \(count)" : "Kill \(count) matching"
        if store.confirmingAll {
            Text("Are you sure?").font(.caption)
            Button("Cancel") { store.confirmingAll = false }
            Button(label, role: .destructive) { Task { await store.kill(items) } }
                .buttonStyle(.borderedProminent).tint(.red)
        } else {
            Button(label) { store.confirmingAll = true }
        }
    }

    private func setOpensAtLogin(_ enabled: Bool) {
        guard enabled != (SMAppService.mainApp.status == .enabled) else { return }
        do {
            if enabled { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {
            store.error = "Couldn't change the login setting: \(error.localizedDescription)"
            opensAtLogin = SMAppService.mainApp.status == .enabled
        }
    }
}

struct PortRow: View {
    let listener: Listener
    @ObservedObject var store: PortStore

    private var isConfirming: Bool { store.confirming == listener.id }
    private var verb: String { listener.container == nil ? "Kill" : "Stop" }

    private var folder: String? {
        listener.directory.map { ($0 as NSString).abbreviatingWithTildeInPath }
    }

    private var detail: String {
        if isConfirming {
            if listener.isDockerHost && listener.container == nil { return "This runs Docker: all containers will be cut off" }
            let others = store.otherPorts(of: listener)
            return others.isEmpty ? "\(verb) \(listener.name)?"
                : "Also closes " + others.map(String.init).joined(separator: ", ")
        }
        return listener.container?.image ?? folder ?? "PID \(listener.pid)"
    }

    var body: some View {
        HStack(spacing: 10) {
            Text(String(listener.port))
                .font(.system(.body, design: .monospaced).weight(.semibold))
                .frame(width: 50, alignment: .leading)
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 4) {
                    Text(listener.name).lineLimit(1)
                    if listener.isNetworkExposed {
                        Image(systemName: "wifi").font(.caption2).foregroundStyle(.orange)
                            .help("Listening beyond localhost: other devices on your network may be able to connect")
                            .accessibilityLabel("Exposed to network")
                    }
                }
                Text(detail).font(.caption).foregroundStyle(isConfirming ? .primary : .secondary)
                    .lineLimit(1).truncationMode(isConfirming ? .tail : .head)
            }
            .help("\(listener.executable)\nPID \(listener.pid)\n\(folder ?? "")")
            Spacer(minLength: 4)
            if !isConfirming { stats }
            actions.controlSize(.small)
        }
        .padding(.horizontal, 12).padding(.vertical, 5)
    }

    private var stats: some View {
        VStack(alignment: .trailing, spacing: 1) {
            if let container = listener.container {
                Text(container.status)
            } else {
                Text("up \(listener.uptime)")
                Text("\(listener.cpu, specifier: "%.1f")% · \(Int64(listener.memoryKB) * 1024, format: .byteCount(style: .memory))")
            }
        }
        .font(.caption).foregroundStyle(.secondary).lineLimit(1).fixedSize()
    }

    @ViewBuilder
    private var actions: some View {
        if store.stopping.contains(listener.id) {
            ProgressView()
        } else if isConfirming {
            Button("Cancel") { store.confirming = nil }
            Button(store.stubborn.contains(listener.id) ? "Force kill" : verb, role: .destructive) {
                Task { await store.kill(listener) }
            }
            .buttonStyle(.borderedProminent).tint(.red)
        } else {
            Button("Open") { NSWorkspace.shared.open(listener.url) }
                .help(listener.url.absoluteString)
            Button(verb) { store.confirming = listener.id }
            Menu {
                Button("Copy URL") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(listener.url.absoluteString, forType: .string)
                }
                if let directory = listener.directory, !listener.isDockerHost {
                    Section("Open folder in") {
                        ForEach(FolderApp.installed) { app in
                            Button(app.name) { app.open(directory) }
                        }
                    }
                }
            } label: {
                Image(systemName: "ellipsis")
            }
            .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
            .accessibilityLabel("More actions for port \(String(listener.port))")
        }
    }
}
