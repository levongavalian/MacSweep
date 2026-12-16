import SwiftUI
import Observation

struct CleanReport: Equatable {
    let bytes: Int64
    let skipped: Int
    let permanent: Bool
}

enum Phase: Equatable { case idle, scanning, results, cleaning, done }

@MainActor
@Observable
final class AppModel {
    var results: [Category: [CleanItem]] = [:]
    var denied: Set<Category> = []
    var scanning: Set<Category> = []
    var phase: Phase = .idle
    var report: CleanReport?
    var disk = Scanner.diskUsage()

    var busy: Bool { phase == .scanning || phase == .cleaning }

    func total(_ c: Category) -> Int64 { results[c]?.reduce(0) { $0 + $1.size } ?? 0 }
    func selectedTotal(_ c: Category) -> Int64 {
        results[c]?.filter(\.selected).reduce(0) { $0 + $1.size } ?? 0
    }
    var smartJunk: Int64 { Category.allCases.filter(\.isSafe).reduce(0) { $0 + selectedTotal($1) } }
    var grandTotal: Int64 { Category.allCases.reduce(0) { $0 + total($1) } }

    var usedFraction: Double {
        disk.total > 0 ? Double(disk.total - disk.free) / Double(disk.total) : 0
    }

    func scanAll() async {
        guard !busy else { return }
        withAnimation(.smooth) {
            report = nil
            results = [:]
            phase = .scanning
            scanning = Set(Category.allCases)
        }
        // Hold the scan on screen long enough for one full sweep of the planet.
        async let sweep: Void? = try? await Task.sleep(for: .seconds(2))
        await withTaskGroup(of: (Category, ScanResult).self) { group in
            for c in Category.allCases {
                group.addTask(priority: .userInitiated) { (c, Scanner.scan(c)) }
            }
            for await (c, r) in group { store(c, r) }
        }
        _ = await sweep
        disk = Scanner.diskUsage()
        withAnimation(.smooth(duration: 0.8)) { phase = .results }
    }

    private func store(_ c: Category, _ r: ScanResult) {
        withAnimation(.smooth(duration: 0.6)) {
            results[c] = r.items
            scanning.remove(c)
            if r.denied { denied.insert(c) } else { denied.remove(c) }
        }
    }

    func toggle(_ c: Category, _ id: UUID) {
        guard let i = results[c]?.firstIndex(where: { $0.id == id }) else { return }
        withAnimation(.snappy(duration: 0.25)) { results[c]?[i].selected.toggle() }
    }

    func setAll(_ c: Category, _ on: Bool) {
        guard var list = results[c] else { return }
        for i in list.indices { list[i].selected = on }
        withAnimation(.snappy(duration: 0.3)) { results[c] = list }
    }

    func clean(_ categories: [Category]) async {
        guard !busy else { return }
        withAnimation(.smooth) { phase = .cleaning }
        async let pull: Void? = try? await Task.sleep(for: .seconds(1.8))
        var bytes: Int64 = 0
        var skipped = 0
        for c in categories {
            let items = results[c]?.filter(\.selected) ?? []
            guard !items.isEmpty else { continue }
            let permanent = c == .trash
            let r = await Task.detached(priority: .userInitiated) { Scanner.clean(items, permanently: permanent) }.value
            bytes += r.bytes
            skipped += items.count - r.cleaned.count
            withAnimation(.smooth(duration: 0.6)) { results[c]?.removeAll { r.cleaned.contains($0.id) } }
        }
        // What was just cleaned is now in the Trash, so refresh that total.
        if !categories.contains(.trash) {
            store(.trash, await Task.detached { Scanner.scan(.trash) }.value)
        }
        _ = await pull
        disk = Scanner.diskUsage()
        withAnimation(.bouncy(duration: 0.7)) {
            report = CleanReport(bytes: bytes, skipped: skipped, permanent: categories == [.trash])
            phase = .done
        }
    }

    func dismissReport() {
        withAnimation(.smooth) { report = nil; phase = .results }
    }
}
