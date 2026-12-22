import Foundation

@MainActor
final class PortStore: ObservableObject {
    @Published var listeners: [Listener] = []
    @Published var hasLoaded = false
    @Published var confirming: String?
    @Published var confirmingAll = false
    @Published var stopping: Set<String> = []
    /// Listeners that ignored a normal kill, so the next one is forced.
    @Published var stubborn: Set<String> = []
    @Published var error: String?

    var onNewExposure: (([Listener]) -> Void)?

    private var timer: Timer?
    private var isScanning = false
    private var knownExposures: Set<String> = []

    /// Scans often while the list is open, and slowly in the background for alerts.
    func startRefreshing(every interval: TimeInterval) {
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: interval, repeats: true) { [weak self] _ in
            Task { @MainActor in await self?.refresh() }
        }
        timer?.tolerance = interval / 5
        Task { await refresh() }
    }

    func clearPrompts() {
        error = nil
        confirming = nil
        confirmingAll = false
    }

    func refresh() async {
        guard !isScanning else { return }
        isScanning = true
        let result = await Task.detached { PortScanner.scan() }.value
        isScanning = false
        reportNewExposures(in: result)
        if result != listeners { listeners = result }
        hasLoaded = true
        let ids = Set(result.map(\.id))
        stubborn.formIntersection(ids)
        if let id = confirming, !ids.contains(id) { confirming = nil }
    }

    func otherPorts(of listener: Listener) -> [Int] {
        listeners.filter {
            guard $0.id != listener.id else { return false }
            if let container = listener.container { return $0.container?.id == container.id }
            return $0.pid == listener.pid
        }
        .map(\.port)
    }

    func kill(_ listener: Listener) async {
        confirming = nil
        error = nil
        guard let container = listener.container else { return await kill([listener]) }
        stopping.insert(listener.id)
        defer { stopping.remove(listener.id) }
        if !(await Task.detached { PortScanner.stopContainer(container.id) }.value) {
            error = "Couldn't stop container \(container.name)."
        }
        await refresh()
    }

    func kill(_ targets: [Listener]) async {
        confirmingAll = false
        error = nil
        let ids = Set(targets.map(\.id))
        stopping.formUnion(ids)
        defer { stopping.subtract(ids) }

        // Re-check first: a pid may have exited and been reused since the list was drawn.
        let live = await Self.listeningIDs()
        var failures: [String] = []
        var signalled: Set<String> = []
        var pids: Set<Int32> = []
        for target in targets where live.contains(target.id) {
            guard pids.insert(target.pid).inserted else { signalled.insert(target.id); continue }
            if Darwin.kill(target.pid, stubborn.contains(target.id) ? SIGKILL : SIGTERM) == 0 || errno == ESRCH {
                signalled.insert(target.id)
            } else {
                failures.append("Couldn't kill \(target.name): \(String(cString: strerror(errno))).")
            }
        }
        var remaining = signalled
        for _ in 0..<6 where !remaining.isEmpty {
            try? await Task.sleep(for: .milliseconds(500))
            remaining.formIntersection(await Self.listeningIDs())
        }
        if !remaining.isEmpty {
            stubborn.formUnion(remaining)
            let ports = targets.filter { remaining.contains($0.id) }.map { String($0.port) }.joined(separator: ", ")
            failures.append("Still running on \(ports). Kill again to force.")
        }
        listeners.removeAll { signalled.contains($0.id) && !remaining.contains($0.id) }
        await refresh()
        if !failures.isEmpty { error = failures.joined(separator: " ") }
    }

    /// Reports each newly exposed listener once. The first scan only sets the baseline.
    private func reportNewExposures(in result: [Listener]) {
        var fresh: [Listener] = []
        for listener in result where listener.isNetworkExposed && !listener.isAppleSystem {
            // Keyed without the pid so that restarting a server doesn't alert again. Apps often
            // pick random ports, so they alert once per app.
            let key = listener.kind == .other ? listener.name : "\(listener.port) \(listener.directory ?? listener.name)"
            if knownExposures.insert(key).inserted { fresh.append(listener) }
        }
        if hasLoaded, !fresh.isEmpty { onNewExposure?(fresh) }
    }

    private static func listeningIDs() async -> Set<String> {
        await Task.detached { PortScanner.listeningIDs() }.value
    }
}
