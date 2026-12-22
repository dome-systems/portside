import AppKit

/// Installed editors and terminals that can open a project folder.
struct FolderApp: Identifiable {
    let name: String
    let url: URL
    var id: URL { url }

    static let installed: [FolderApp] = [
        ("Cursor", "com.todesktop.230313mzl4w4u92"), ("VS Code", "com.microsoft.VSCode"),
        ("Zed", "dev.zed.Zed"), ("Windsurf", "com.exafunction.windsurf"), ("Sublime Text", "com.sublimetext.4"),
        ("Ghostty", "com.mitchellh.ghostty"), ("iTerm", "com.googlecode.iterm2"),
        ("Warp", "dev.warp.Warp-Stable"), ("Terminal", "com.apple.Terminal"), ("Finder", "com.apple.finder"),
    ].compactMap { name, bundleID in
        NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID).map { FolderApp(name: name, url: $0) }
    }

    func open(_ folder: String) {
        NSWorkspace.shared.open([URL(fileURLWithPath: folder, isDirectory: true)], withApplicationAt: url,
                                configuration: NSWorkspace.OpenConfiguration())
    }
}
