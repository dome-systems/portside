import Foundation

struct Container: Equatable {
    let id: String
    let name: String
    let image: String
    let status: String
}

struct Listener: Identifiable, Equatable {
    enum Kind { case dev, docker, other }

    let port: Int
    let pid: Int32
    let executable: String
    let directory: String?
    let hosts: Set<String>
    let uptime: String
    let cpu: Double
    let memoryKB: Int
    var container: Container?

    var id: String { "\(pid):\(port)" }

    var processName: String {
        if executable.contains(".colima/") { return "Colima" }
        return executable.hasPrefix("/") ? (executable as NSString).lastPathComponent : executable
    }

    var name: String { container?.name ?? processName }

    /// Reachable from other machines, rather than only from this Mac.
    var isNetworkExposed: Bool { hosts.contains { !Self.isLoopback($0) } }

    /// The process that forwards ports for every container, so killing it takes all of them down.
    var isDockerHost: Bool {
        [".colima/", ".lima/", "limactl", "com.docker", "Docker.app", "OrbStack", "gvproxy"].contains { executable.contains($0) }
    }

    var isAppleSystem: Bool {
        ["/System/", "/usr/libexec/", "/usr/sbin/", "/Library/Apple/"].contains { executable.hasPrefix($0) }
    }

    var kind: Kind {
        if isDockerHost { return .docker }
        // Tunnels and agent sessions run from project folders but aren't dev servers.
        if ["claude", "cloudflared", "ngrok", "tailscaled"].contains(processName) { return .other }
        return isAppleSystem || executable.contains("/Applications/") ? .other : .dev
    }

    var url: URL {
        let scheme = [443, 8443].contains(port) ? "https" : "http"
        // Wildcard and loopback listeners answer on localhost; otherwise use the bound address.
        let host = hosts.contains { $0 == "*" || Self.isLoopback($0) } ? "localhost" : (hosts.sorted().first ?? "localhost")
        return URL(string: "\(scheme)://\(host):\(port)") ?? URL(string: "http://localhost:\(port)")!
    }

    private static func isLoopback(_ host: String) -> Bool {
        host.hasPrefix("127.") || host == "[::1]" || host == "localhost"
    }
}

enum PortScanner {
    static func scan() -> [Listener] {
        let sockets = listeningSockets()
        guard !sockets.isEmpty else { return [] }
        let pids = sockets.keys.map(String.init).joined(separator: ",")

        var stats: [Int32: (uptime: String, cpu: Double, memoryKB: Int, executable: String)] = [:]
        for line in run("/bin/ps", ["-p", pids, "-o", "pid=,etime=,%cpu=,rss=,comm="]).split(separator: "\n") {
            let parts = line.split(separator: " ", maxSplits: 4, omittingEmptySubsequences: true)
            guard parts.count == 5, let pid = Int32(parts[0]) else { continue }
            stats[pid] = (shortUptime(String(parts[1])), Double(parts[2]) ?? 0, Int(parts[3]) ?? 0,
                          parts[4].trimmingCharacters(in: .whitespaces))
        }
        var directories: [Int32: String] = [:]
        var pid: Int32 = 0
        for line in run("/usr/sbin/lsof", ["-a", "-p", pids, "-d", "cwd", "-Fpn"]).split(separator: "\n") {
            if line.first == "p" { pid = Int32(line.dropFirst()) ?? 0 }
            if line.first == "n" { directories[pid] = String(line.dropFirst()) }
        }

        var listeners = sockets.flatMap { pid, ports in
            ports.map { port, hosts in
                let stat = stats[pid]
                return Listener(port: port, pid: pid, executable: stat?.executable ?? "Unknown",
                                directory: directories[pid].flatMap { $0 == "/" ? nil : $0 }, hosts: hosts,
                                uptime: stat?.uptime ?? "", cpu: stat?.cpu ?? 0, memoryKB: stat?.memoryKB ?? 0)
            }
        }
        .sorted { ($0.port, $0.pid) < ($1.port, $1.pid) }

        if listeners.contains(where: \.isDockerHost) {
            let containers = containersByPort()
            for index in listeners.indices where listeners[index].isDockerHost {
                listeners[index].container = containers[listeners[index].port]
            }
        }
        return listeners
    }

    /// Ids of everything listening now. Cheaper than a full scan.
    static func listeningIDs() -> Set<String> {
        Set(listeningSockets().flatMap { pid, ports in ports.keys.map { "\(pid):\($0)" } })
    }

    static func stopContainer(_ id: String) -> Bool {
        guard let docker else { return false }
        return run(docker, ["stop", id], timeout: 30).contains(id)
    }

    private static func listeningSockets() -> [Int32: [Int: Set<String>]] {
        var sockets: [Int32: [Int: Set<String>]] = [:]
        var pid: Int32 = 0
        for line in run("/usr/sbin/lsof", ["-nP", "-iTCP", "-sTCP:LISTEN", "-Fpn"]).split(separator: "\n") {
            if line.first == "p" {
                pid = Int32(line.dropFirst()) ?? 0
            } else if line.first == "n", let colon = line.lastIndex(of: ":"),
                      let port = Int(line[line.index(after: colon)...]) {
                sockets[pid, default: [:]][port, default: []].insert(String(line[..<colon].dropFirst()))
            }
        }
        return sockets
    }

    // Apps opened from Finder don't get the shell's PATH, so look in the usual places.
    private static let docker = ["/opt/homebrew/bin/docker", "/usr/local/bin/docker",
                                 NSHomeDirectory() + "/.docker/bin/docker", NSHomeDirectory() + "/.orbstack/bin/docker"]
        .first { FileManager.default.isExecutableFile(atPath: $0) }

    private static func containersByPort() -> [Int: Container] {
        guard let docker else { return [:] }
        let format = "{{.ID}}\t{{.Names}}\t{{.Image}}\t{{.Status}}\t{{.Ports}}"
        return parseContainers(run(docker, ["ps", "--format", format]))
    }

    /// Reads mappings such as `0.0.0.0:8000-8002->8000-8002/tcp, [::]:5432->5432/tcp`.
    static func parseContainers(_ output: String) -> [Int: Container] {
        var result: [Int: Container] = [:]
        for line in output.split(separator: "\n") {
            let fields = line.split(separator: "\t", omittingEmptySubsequences: false).map(String.init)
            guard fields.count == 5 else { continue }
            let container = Container(id: fields[0], name: fields[1], image: fields[2], status: fields[3])
            for mapping in fields[4].components(separatedBy: ", ") where mapping.hasSuffix("/tcp") {
                guard let arrow = mapping.range(of: "->"),
                      let range = mapping[..<arrow.lowerBound].split(separator: ":").last else { continue }
                let bounds = range.split(separator: "-").compactMap { Int($0) }
                guard let first = bounds.first, let last = bounds.last, first <= last else { continue }
                for port in first...last { result[port] = container }
            }
        }
        return result
    }

    /// Turns ps's `[[dd-]hh:]mm:ss` into its two largest units, such as `3d 4h`.
    static func shortUptime(_ etime: String) -> String {
        let dayParts = etime.split(separator: "-")
        let days = dayParts.count == 2 ? Int(dayParts[0]) ?? 0 : 0
        let clock = (dayParts.last ?? "").split(separator: ":").compactMap { Int($0) }
        guard clock.count >= 2 else { return etime }
        let hours = clock.count == 3 ? clock[0] : 0
        let minutes = clock[clock.count - 2]
        if days > 0 { return "\(days)d \(hours)h" }
        if hours > 0 { return "\(hours)h \(minutes)m" }
        return minutes > 0 ? "\(minutes)m" : "\(clock.last!)s"
    }

    private static func run(_ path: String, _ arguments: [String], timeout: Double = 5) -> String {
        let process = Process()
        let output = Pipe()
        process.executableURL = URL(fileURLWithPath: path)
        process.arguments = arguments
        process.environment = ProcessInfo.processInfo.environment.merging(["LC_ALL": "en_US.UTF-8"]) { $1 }
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        guard (try? process.run()) != nil else { return "" }
        // docker can hang when its VM is down.
        let deadline = DispatchWorkItem { process.terminate() }
        DispatchQueue.global().asyncAfter(deadline: .now() + timeout, execute: deadline)
        let data = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        deadline.cancel()
        return String(decoding: data, as: UTF8.self)
    }
}
