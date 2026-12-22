import AppKit
import ServiceManagement
import SwiftUI

struct PortListView: View {
    @ObservedObject var store: PortStore
    @ObservedObject var alerts: ExposureAlerts
    @AppStorage("showsApps") private var showsApps = false
    @State private var search = ""
    @State private var opensAtLogin = SMAppService.mainApp.status == .enabled

    private var filtered: [Listener] {
        guard !search.isEmpty else { return store.listeners }
        return store.listeners.filter {
            "\($0.port) \($0.name) \($0.directory ?? "") \($0.container?.image ?? "")".localizedCaseInsensitiveContains(search)
        }
    }

    /// Folder names used by more than one project, which need their parent folder to tell them apart.
    private var ambiguousFolders: Set<String> {
        let directories = Set(store.listeners.compactMap(\.directory))
        let names = Dictionary(grouping: directories) { ($0 as NSString).lastPathComponent }
        return Set(names.filter { $0.value.count > 1 }.keys)
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField("Filter", text: $search).textFieldStyle(.plain)
                settings
            }
            .padding(.horizontal, 14).padding(.vertical, 11)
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
                    .padding(.horizontal, 14).padding(.vertical, 8)
            }
        }
        .frame(width: 400, height: 480)
    }

    private var settings: some View {
        Menu {
            Toggle("Alert on new network ports", isOn: $alerts.isEnabled)
            Toggle("Open at login", isOn: $opensAtLogin)
            Divider()
            Button("Quit Portside") { NSApp.terminate(nil) }
        } label: {
            Image(systemName: "gearshape")
        }
        .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
        .accessibilityLabel("Settings")
        .onChange(of: opensAtLogin) { _, enabled in setOpensAtLogin(enabled) }
    }

    @ViewBuilder
    private func section(_ title: String, _ kind: Listener.Kind) -> some View {
        let items = filtered.filter { $0.kind == kind }
        // Filtering reveals matches even in the collapsed section.
        let isExpanded = kind != .other || showsApps || !search.isEmpty
        if !items.isEmpty {
            HStack(spacing: 6) {
                if kind == .other && search.isEmpty {
                    Button { showsApps.toggle() } label: {
                        HStack(spacing: 4) {
                            Text("\(title) (\(items.count))")
                            Image(systemName: showsApps ? "chevron.down" : "chevron.right").imageScale(.small)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityValue(showsApps ? "Expanded" : "Collapsed")
                } else {
                    Text(title)
                }
                Spacer()
                if kind == .dev { killAll(items) }
            }
            .font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            .controlSize(.small)
            .frame(height: 22)
            .padding(.horizontal, 14).padding(.top, 6)
            if isExpanded {
                let ambiguous = ambiguousFolders
                ForEach(items) { PortRow(listener: $0, store: store, ambiguousFolders: ambiguous) }
            }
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
            Button(label) { store.confirmingAll = true }.buttonStyle(.plain)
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
    var ambiguousFolders: Set<String> = []
    @State var isHovered = false

    private var isConfirming: Bool { store.confirming == listener.id }
    private var isStopping: Bool { store.stopping.contains(listener.id) }
    private var verb: String { listener.container == nil ? "Kill" : "Stop" }

    private var folder: String? {
        guard let directory = listener.directory, directory != NSHomeDirectory() else { return nil }
        return (directory as NSString).lastPathComponent
    }

    /// Set only when another project has the same folder name.
    private var parentFolder: String? {
        guard let folder, ambiguousFolders.contains(folder), let directory = listener.directory else { return nil }
        return (((directory as NSString).deletingLastPathComponent) as NSString).lastPathComponent
    }

    /// The process without a version suffix, such as `next-server` for `next-server (v16.5.3)`.
    private var process: String { listener.name.components(separatedBy: " (")[0] }

    /// Dev servers are recognised by project; everything else by its own name.
    private var title: String { listener.kind == .dev ? folder ?? process : process }

    private var subtitle: String? {
        switch listener.kind {
        case .dev: folder == nil ? nil : parentFolder.map { "in \($0)" } ?? process
        case .docker: listener.container?.image
        case .other: folder
        }
    }

    private var memory: String {
        ByteCountFormatter.string(fromByteCount: Int64(listener.memoryKB) * 1024, countStyle: .memory)
    }

    /// Only what's worth noticing: heavy use, or a process that has been up for days.
    private var highlight: (text: String, isWarning: Bool)? {
        guard listener.container == nil, listener.kind == .dev else { return nil }
        if listener.cpu >= 50 { return ("\(Int(listener.cpu))% CPU", true) }
        if listener.memoryKB >= 1_048_576 { return (memory, true) }
        if let days = listener.uptime.split(separator: " ").first, days.hasSuffix("d") { return (String(days), false) }
        return nil
    }

    private var warning: String? {
        if listener.isDockerHost && listener.container == nil { return "This runs Docker, so every container is cut off." }
        let others = store.otherPorts(of: listener)
        return others.isEmpty ? nil : "Also closes " + others.map(String.init).joined(separator: ", ")
    }

    var body: some View {
        HStack(spacing: 8) {
            Text(String(listener.port))
                .font(.system(.body, design: .monospaced)).foregroundStyle(.secondary)
                .frame(width: 48, alignment: .leading)
            if isConfirming { confirmation } else { summary }
        }
        .frame(minHeight: 28)
        .padding(.horizontal, 8)
        .background(isHovered || isConfirming ? AnyShapeStyle(.quaternary.opacity(0.6)) : AnyShapeStyle(.clear),
                    in: RoundedRectangle(cornerRadius: 6))
        .padding(.horizontal, 6)
        .contentShape(Rectangle())
        .onHover { isHovered = $0 }
        .contextMenu {
            Button("Open") { open() }
            Button("\(verb)…") { store.confirming = listener.id }
            Divider()
            moreItems
        }
    }

    private var confirmation: some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 1) {
                Text("\(verb) \(title)?").lineLimit(1).truncationMode(.middle)
                if let warning {
                    Text(warning).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 4)
            Button("Cancel") { store.confirming = nil }
            Button(store.stubborn.contains(listener.id) ? "Force kill" : verb, role: .destructive) {
                Task { await store.kill(listener) }
            }
            .buttonStyle(.borderedProminent).tint(.red)
        }
        .controlSize(.small)
        .padding(.vertical, 4)
    }

    private var summary: some View {
        HStack(spacing: 6) {
            Text(title).fontWeight(.medium).lineLimit(1).truncationMode(.middle).layoutPriority(1)
            if let subtitle {
                Text(subtitle).font(.caption).foregroundStyle(.secondary).lineLimit(1).truncationMode(.tail)
            }
            Spacer(minLength: 4)
            if isStopping {
                ProgressView().controlSize(.small)
            } else {
                // Actions stay in place while hidden, so an open menu survives the pointer leaving the row.
                ZStack(alignment: .trailing) {
                    status.opacity(isHovered ? 0 : 1)
                    actions.opacity(isHovered ? 1 : 0)
                        .frame(width: isHovered ? nil : 0, alignment: .trailing).clipped()
                }
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAction(named: "Open") { open() }
        .accessibilityAction(named: verb) { store.confirming = listener.id }
    }

    private var status: some View {
        HStack(spacing: 6) {
            if let highlight {
                Text(highlight.text).font(.caption)
                    .foregroundStyle(highlight.isWarning ? AnyShapeStyle(.orange) : AnyShapeStyle(.secondary))
            }
            if listener.isNetworkExposed {
                Image(systemName: "wifi").font(.caption2).foregroundStyle(.tertiary)
                    .accessibilityLabel("Reachable from your network")
            }
        }
    }

    private var actions: some View {
        HStack(spacing: 6) {
            Button("Open") { open() }.help(listener.url.absoluteString)
            Button(verb) { store.confirming = listener.id }
            Menu { moreItems } label: { Image(systemName: "ellipsis") }
                .menuStyle(.borderlessButton).menuIndicator(.hidden)
        }
        .controlSize(.small)
        .fixedSize()
    }

    @ViewBuilder
    private var moreItems: some View {
        Button("Copy URL") {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(listener.url.absoluteString, forType: .string)
        }
        if let directory = listener.directory, !listener.isDockerHost {
            Menu("Open folder in") {
                ForEach(FolderApp.installed) { app in
                    Button(app.name) { app.open(directory) }
                }
            }
        }
        Section(listener.isNetworkExposed ? "Reachable from your network" : "This Mac only") {
            if let container = listener.container {
                Text(container.status)
            } else {
                Text("Up \(listener.uptime)")
                Text("\(listener.cpu, specifier: "%.1f")% CPU, \(memory)")
                Text("PID \(String(listener.pid))")
            }
            if let directory = listener.directory, !listener.isDockerHost {
                Text((directory as NSString).abbreviatingWithTildeInPath)
            }
        }
    }

    private func open() { NSWorkspace.shared.open(listener.url) }
}
