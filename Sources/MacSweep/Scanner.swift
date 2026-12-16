import Foundation

struct CleanItem: Identifiable, Hashable, Sendable {
    let id = UUID()
    let url: URL
    let size: Int64
    var selected: Bool
    var name: String { url.lastPathComponent }
    var parentPath: String {
        url.deletingLastPathComponent().path.replacingOccurrences(of: Scanner.home.path, with: "~")
    }
}

enum Category: String, CaseIterable, Identifiable, Sendable {
    case caches, logs, xcode, devCaches, downloads, largeFiles, trash

    var id: String { rawValue }

    var title: String {
        switch self {
        case .caches: "User Caches"
        case .logs: "Logs"
        case .xcode: "Xcode Junk"
        case .devCaches: "Developer Caches"
        case .downloads: "Old Downloads"
        case .largeFiles: "Large Files"
        case .trash: "Trash"
        }
    }

    var icon: String {
        switch self {
        case .caches: "shippingbox"
        case .logs: "doc.text"
        case .xcode: "hammer"
        case .devCaches: "terminal"
        case .downloads: "arrow.down.circle"
        case .largeFiles: "externaldrive"
        case .trash: "trash"
        }
    }

    var subtitle: String {
        switch self {
        case .caches: "Files apps keep to load faster. They rebuild them when needed."
        case .logs: "Records apps write for troubleshooting."
        case .xcode: "Build leftovers, device support files and simulator caches."
        case .devCaches: "npm, Gradle, pnpm, CocoaPods and ~/.cache."
        case .downloads: "Downloads you haven't changed in over 90 days."
        case .largeFiles: "Single files over 500 MB in your home folder."
        case .trash: "Already thrown away. Emptying is permanent."
        }
    }

    /// Safe categories are included in Smart Clean and pre-selected.
    var isSafe: Bool {
        switch self {
        case .caches, .logs, .xcode, .devCaches: true
        default: false
        }
    }
}

struct ScanResult: Sendable {
    let items: [CleanItem]
    let denied: Bool
}

enum Scanner {
    /// MACSWEEP_HOME points the app at a stand-in home folder, for testing without touching real files.
    static let home = URL(fileURLWithPath: ProcessInfo.processInfo.environment["MACSWEEP_HOME"] ?? NSHomeDirectory())
    static let fm = FileManager.default

    static func scan(_ category: Category) -> ScanResult {
        ScanResult(items: items(in: category), denied: isDenied(category))
    }

    /// True when macOS refuses access, which is different from the folder being empty.
    private static func isDenied(_ category: Category) -> Bool {
        let dir: URL
        switch category {
        case .trash: dir = home.appending(path: ".Trash")
        case .downloads: dir = home.appending(path: "Downloads")
        default: return false
        }
        do { _ = try fm.contentsOfDirectory(atPath: dir.path); return false }
        catch { return (error as? CocoaError)?.code == .fileReadNoPermission }
    }

    private static func items(in category: Category) -> [CleanItem] {
        let items: [CleanItem]
        switch category {
        case .caches:
            // Apple's own caches are often in use or protected, so they start unselected.
            items = children(of: home.appending(path: "Library/Caches"), selected: true).map {
                var item = $0
                item.selected = !item.name.hasPrefix("com.apple.")
                return item
            }
        case .logs:
            items = children(of: home.appending(path: "Library/Logs"), selected: true)
        case .xcode:
            let dev = home.appending(path: "Library/Developer")
            items = children(of: dev.appending(path: "Xcode/DerivedData"), selected: true)
                + children(of: dev.appending(path: "Xcode/iOS DeviceSupport"), selected: true)
                + children(of: dev.appending(path: "Xcode/watchOS DeviceSupport"), selected: true)
                + whole([dev.appending(path: "CoreSimulator/Caches")], selected: true)
        case .devCaches:
            items = whole([
                home.appending(path: ".npm/_cacache"),
                home.appending(path: ".gradle/caches"),
                home.appending(path: "Library/pnpm/store"),
                home.appending(path: ".cocoapods/repos"),
            ], selected: true)
                // ~/.cache can hold big downloads such as AI models, so these start unselected.
                + children(of: home.appending(path: ".cache"), selected: false)
        case .downloads:
            let cutoff = Date().addingTimeInterval(-90 * 86_400)
            items = children(of: home.appending(path: "Downloads"), selected: false).filter {
                let d = (try? $0.url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
                return (d ?? .distantFuture) < cutoff
            }
        case .largeFiles:
            items = largeFiles(minBytes: 500 * 1_024 * 1_024)
        case .trash:
            items = children(of: home.appending(path: ".Trash"), selected: true)
        }
        return items.filter { $0.size > 0 }.sorted { $0.size > $1.size }
    }

    private static func children(of dir: URL, selected: Bool) -> [CleanItem] {
        guard let kids = try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil, options: []) else { return [] }
        return kids
            .filter { $0.lastPathComponent != ".DS_Store" }
            .map { CleanItem(url: $0, size: size(of: $0), selected: selected) }
    }

    private static func whole(_ urls: [URL], selected: Bool) -> [CleanItem] {
        urls.filter { fm.fileExists(atPath: $0.path) }
            .map { CleanItem(url: $0, size: size(of: $0), selected: selected) }
    }

    private static func largeFiles(minBytes: Int64) -> [CleanItem] {
        let keys: [URLResourceKey] = [.isRegularFileKey, .totalFileAllocatedSizeKey, .fileAllocatedSizeKey]
        guard let e = fm.enumerator(at: home, includingPropertiesForKeys: keys,
                                    options: [.skipsHiddenFiles, .skipsPackageDescendants],
                                    errorHandler: { _, _ in true }) else { return [] }
        var out: [CleanItem] = []
        let library = home.appending(path: "Library").path
        for case let url as URL in e {
            if url.path == library { e.skipDescendants(); continue }
            guard let v = try? url.resourceValues(forKeys: Set(keys)), v.isRegularFile == true else { continue }
            let s = Int64(v.totalFileAllocatedSize ?? v.fileAllocatedSize ?? 0)
            if s >= minBytes { out.append(CleanItem(url: url, size: s, selected: false)) }
        }
        return out
    }

    static func size(of url: URL) -> Int64 {
        let keys: Set<URLResourceKey> = [.isDirectoryKey, .totalFileAllocatedSizeKey, .fileAllocatedSizeKey]
        guard let v = try? url.resourceValues(forKeys: keys) else { return 0 }
        if v.isDirectory != true {
            return Int64(v.totalFileAllocatedSize ?? v.fileAllocatedSize ?? 0)
        }
        guard let e = fm.enumerator(at: url, includingPropertiesForKeys: Array(keys),
                                    options: [], errorHandler: { _, _ in true }) else { return 0 }
        var total: Int64 = 0
        for case let f as URL in e {
            if let r = try? f.resourceValues(forKeys: keys) {
                total += Int64(r.totalFileAllocatedSize ?? r.fileAllocatedSize ?? 0)
            }
        }
        return total
    }

    /// Moves items to the Trash (recoverable). For `.trash`, deletes permanently.
    static func clean(_ items: [CleanItem], permanently: Bool) -> (cleaned: Set<UUID>, bytes: Int64) {
        var cleaned: Set<UUID> = []
        var bytes: Int64 = 0
        let root = home.path + "/"
        for item in items where item.url.path.hasPrefix(root) {
            do {
                if permanently {
                    try fm.removeItem(at: item.url)
                } else {
                    try fm.trashItem(at: item.url, resultingItemURL: nil)
                }
                cleaned.insert(item.id)
                bytes += item.size
            } catch { continue }
        }
        return (cleaned, bytes)
    }

    static func diskUsage() -> (total: Int64, free: Int64) {
        let v = try? home.resourceValues(forKeys: [
            .volumeTotalCapacityKey, .volumeAvailableCapacityForImportantUsageKey, .volumeAvailableCapacityKey,
        ])
        // The "important usage" figure is only reported for the startup disk
        let important = v?.volumeAvailableCapacityForImportantUsage ?? 0
        return (Int64(v?.volumeTotalCapacity ?? 0), important > 0 ? important : Int64(v?.volumeAvailableCapacity ?? 0))
    }
}

func fmt(_ bytes: Int64) -> String {
    ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
}
