import SwiftUI
import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationWillFinishLaunching(_ notification: Notification) {
        // Don't restore a "no windows" state from a previous session.
        UserDefaults.standard.set(false, forKey: "NSQuitAlwaysKeepsWindows")
        NSApp.setActivationPolicy(.regular)
    }
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.activate(ignoringOtherApps: true)
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}

@main
struct MacSweepApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @State private var model = AppModel()

    var body: some Scene {
        Window("MacSweep", id: "main") {
            RootView()
                .environment(model)
                .frame(minWidth: 1020, minHeight: 680)
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1180, height: 760)
        .commands {
            CommandGroup(after: .newItem) {
                Button("Scan") { Task { await model.scanAll() } }
                    .keyboardShortcut("r")
                    .disabled(model.busy)
            }
        }
    }
}

// MARK: - Root

struct RootView: View {
    @Environment(AppModel.self) private var model
    @State private var open: Category?

    private var bands: [Band] {
        if let open { return [Band(color: open.color, share: 1)] }
        let total = Double(model.grandTotal)
        guard total > 0 else { return [] }
        return Category.allCases.compactMap { c in
            let share = Double(model.total(c)) / total
            return share > 0 ? Band(color: c.color, share: share) : nil
        }
    }

    var body: some View {
        ZStack {
            Backdrop(tint: open?.color ?? Theme.mint)

            // One planet for the whole app: it slides aside when a category opens.
            GeometryReader { g in
                let stage = g.size.height - 130 // room above the dock
                let side = min(g.size.width * 0.68, stage * 1.2)
                DustPlanet(phase: model.phase, bands: bands, usedFraction: model.usedFraction, showsGauge: open == nil)
                    .frame(width: side, height: side)
                    .scaleEffect(open == nil ? 1 : 0.8)
                    .position(x: open == nil ? g.size.width * 0.69 : g.size.width * 0.02,
                              y: open == nil ? stage * 0.52 : g.size.height * 0.74)
                    .opacity(open == nil ? 1 : 0.5)
            }
            .ignoresSafeArea()

            VStack(spacing: 0) {
                ZStack {
                    if let open {
                        CategoryView(category: open, close: { go(nil) })
                            .id(open)
                            .transition(.asymmetric(insertion: .opacity.combined(with: .offset(y: 24)).animation(.smooth(duration: 0.5).delay(0.12)),
                                                    removal: .opacity.animation(.easeOut(duration: 0.12))))
                    } else {
                        HomeView(open: go)
                            .transition(.asymmetric(insertion: .opacity.combined(with: .offset(x: -24)).animation(.smooth(duration: 0.5).delay(0.12)),
                                                    removal: .opacity.animation(.easeOut(duration: 0.12))))
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                Dock(open: open, go: go)
            }
        }
        .foregroundStyle(Theme.bone)
        .preferredColorScheme(.dark)
    }

    private func go(_ c: Category?) {
        withAnimation(.smooth(duration: 0.6)) { open = c }
    }
}

// MARK: - Home

struct HomeView: View {
    @Environment(AppModel.self) private var model
    let open: (Category?) -> Void
    @State private var confirm = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Spacer()
            Group {
                switch model.phase {
                case .idle:
                    copy("MacSweep", "See what's\nfilling your Mac",
                         "\(fmt(model.disk.free)) free of \(fmt(model.disk.total)). Scanning only looks, it never deletes.")
                case .scanning:
                    number("Scanning", model.grandTotal, scanningLine)
                case .results:
                    if model.smartJunk > 0 {
                        number("Ready to clean", model.smartJunk,
                               "Out of \(fmt(model.grandTotal)) found. Open a category below to choose what goes.")
                    } else if model.grandTotal > 0 {
                        number("Worth a look", model.grandTotal, "Nothing is selected yet. Open a category below to choose what goes.")
                    } else {
                        copy("Scan finished", "Nothing to\nclean", "\(fmt(model.disk.free)) free of \(fmt(model.disk.total)).")
                    }
                case .cleaning:
                    copy("Cleaning", "Sweeping up", "Hang on, this takes a moment.")
                case .done:
                    if let r = model.report {
                        number(r.permanent ? "Deleted" : "Moved to the Trash", r.bytes, doneLine(r))
                    }
                }
            }
            .transition(.asymmetric(insertion: .opacity.combined(with: .offset(y: 14)).animation(.smooth(duration: 0.5).delay(0.18)),
                                    removal: .opacity.animation(.easeOut(duration: 0.15))))

            buttons.padding(.top, 28)
            Spacer()
        }
        .frame(width: 400, alignment: .leading)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.leading, 52)
        .alert("Move \(fmt(model.smartJunk)) to the Trash?", isPresented: $confirm) {
            Button("Move to Trash", role: .destructive) {
                Task { await model.clean(Category.allCases.filter(\.isSafe)) }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This covers the selected caches, logs, Xcode junk and developer caches. Quit open apps first. You can put anything back until you empty the Trash.")
        }
    }

    private var scanningLine: String {
        guard let c = Category.allCases.first(where: model.scanning.contains) else { return "Adding it all up" }
        return "Looking through \(c.title)"
    }

    private func doneLine(_ r: CleanReport) -> String {
        var s = r.permanent ? "That space is free again." : "Empty the Trash to get the space back."
        if r.skipped > 0 { s += " \(r.skipped) \(r.skipped == 1 ? "item was" : "items were") in use or protected, so left alone." }
        return s
    }

    private func copy(_ label: String, _ title: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(label).font(.system(size: 14, weight: .medium)).foregroundStyle(Theme.mint)
            Text(title).font(Theme.display(40)).lineSpacing(2).fixedSize(horizontal: false, vertical: true)
            Text(text).font(.system(size: 15)).foregroundStyle(Theme.muted).lineSpacing(3)
                .frame(maxWidth: 330, alignment: .leading).fixedSize(horizontal: false, vertical: true)
        }
    }

    private func number(_ label: String, _ bytes: Int64, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(label).font(.system(size: 14, weight: .medium)).foregroundStyle(Theme.mint)
            Text(fmt(bytes)).font(Theme.display(62)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.6)
                .contentTransition(.numericText(value: Double(bytes)))
                .animation(.smooth(duration: 0.7), value: bytes)
            Text(text).font(.system(size: 15)).foregroundStyle(Theme.muted).lineSpacing(3)
                .frame(maxWidth: 330, alignment: .leading).fixedSize(horizontal: false, vertical: true)
        }
    }

    @ViewBuilder private var buttons: some View {
        HStack(spacing: 10) {
            switch model.phase {
            case .idle:
                Button("Scan my Mac") { Task { await model.scanAll() } }.buttonStyle(PrimaryButton())
            case .scanning, .cleaning:
                Color.clear.frame(height: 46)
            case .results:
                if model.smartJunk > 0 {
                    Button("Clean \(fmt(model.smartJunk))") { confirm = true }.buttonStyle(PrimaryButton())
                }
                Button("Scan again") { Task { await model.scanAll() } }.buttonStyle(QuietButton())
            case .done:
                Button("Done") { model.dismissReport() }.buttonStyle(PrimaryButton())
                if model.report?.permanent == false {
                    Button("Review Trash") { model.dismissReport(); open(.trash) }.buttonStyle(QuietButton())
                }
            }
        }
    }
}

// MARK: - Dock

/// Navigation and results in one: each category's bar is its share of everything found.
struct Dock: View {
    @Environment(AppModel.self) private var model
    let open: Category?
    let go: (Category?) -> Void

    var body: some View {
        HStack(spacing: 4) {
            ForEach(Category.allCases) { c in
                DockItem(category: c, active: open == c) { go(open == c ? nil : c) }
            }
        }
        .padding(8)
        .background(RoundedRectangle(cornerRadius: 22).fill(Theme.ink.opacity(0.72)))
        .overlay(RoundedRectangle(cornerRadius: 22).strokeBorder(Theme.line))
        .padding(.horizontal, 24).padding(.bottom, 22)
    }
}

struct DockItem: View {
    @Environment(AppModel.self) private var model
    let category: Category
    let active: Bool
    let action: () -> Void
    @State private var hover = false

    private var scanning: Bool { model.scanning.contains(category) }
    private var value: String {
        if scanning { return "Scanning" }
        if model.denied.contains(category) { return "Needs access" }
        guard model.results[category] != nil else { return "Not scanned" }
        let t = model.total(category)
        return t > 0 ? fmt(t) : "Empty"
    }

    var body: some View {
        let share = model.grandTotal > 0 ? Double(model.total(category)) / Double(model.grandTotal) : 0
        Button(action: action) {
            VStack(alignment: .leading, spacing: 7) {
                Image(systemName: category.icon)
                    .font(.system(size: 17, weight: .medium))
                    .foregroundStyle(category.color)
                    .symbolEffect(.bounce, value: active)
                    .symbolEffect(.pulse, isActive: scanning)
                    .frame(height: 22)
                Text(category.title).font(.system(size: 12, weight: .medium)).lineLimit(1).minimumScaleFactor(0.85)
                Text(value).font(.system(size: 12)).monospacedDigit().foregroundStyle(Theme.muted)
                    .lineLimit(1).contentTransition(.numericText())
                GeometryReader { g in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Theme.bone.opacity(0.1))
                        Capsule().fill(category.color).frame(width: share > 0 ? max(4, g.size.width * share) : 0)
                    }
                }
                .frame(height: 3)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 15).fill(active ? category.color.opacity(0.16) : Theme.bone.opacity(hover ? 0.07 : 0)))
            .contentShape(RoundedRectangle(cornerRadius: 15))
        }
        .buttonStyle(.plain)
        .offset(y: hover && !active ? -3 : 0)
        .onHover { h in withAnimation(.snappy(duration: 0.25)) { hover = h } }
        .disabled(model.busy)
        .accessibilityAddTraits(active ? .isSelected : [])
    }
}

// MARK: - Category

struct CategoryView: View {
    @Environment(AppModel.self) private var model
    let category: Category
    let close: () -> Void
    @State private var confirm = false
    @State private var hovered: UUID?

    private var items: [CleanItem] { model.results[category] ?? [] }
    private var selected: Int64 { model.selectedTotal(category) }

    var body: some View {
        HStack(alignment: .top, spacing: 32) {
            summary.frame(width: 270, alignment: .leading)
            content.frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .padding(.leading, 40).padding(.trailing, 28).padding(.top, 30).padding(.bottom, 16)
        .alert(category == .trash ? "Permanently delete \(fmt(selected))?" : "Move \(fmt(selected)) to the Trash?",
               isPresented: $confirm) {
            Button(category == .trash ? "Delete Forever" : "Move to Trash", role: .destructive) {
                close()
                Task { await model.clean([category]) }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(category == .trash ? "This can't be undone." : "You can put anything back until you empty the Trash.")
        }
    }

    private var summary: some View {
        VStack(alignment: .leading, spacing: 10) {
            Button(action: close) { Label("Overview", systemImage: "chevron.left") }
                .buttonStyle(QuietButton())
                .keyboardShortcut(.cancelAction)
                .padding(.bottom, 14)
            Text(category.title).font(Theme.display(27)).fixedSize(horizontal: false, vertical: true)
            Text(category.subtitle).font(.system(size: 14)).foregroundStyle(Theme.muted).lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)
            if !items.isEmpty {
                Text(fmt(selected)).font(Theme.display(36)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.6)
                    .foregroundStyle(category.color)
                    .contentTransition(.numericText(value: Double(selected)))
                    .padding(.top, 16)
                Text("selected of \(fmt(model.total(category)))").font(.system(size: 13)).foregroundStyle(Theme.muted)
                Button(category == .trash ? "Empty selected" : "Move to Trash") { confirm = true }
                    .buttonStyle(PrimaryButton(tint: category.color))
                    .disabled(selected == 0 || model.busy)
                    .padding(.top, 12)
            }
            Spacer()
        }
    }

    @ViewBuilder private var content: some View {
        if model.denied.contains(category) {
            message("lock", "macOS is blocking this folder",
                    "Turn on MacSweep under Full Disk Access, then reopen the app and scan again.") {
                Button("Open Privacy Settings") {
                    NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles")!)
                }
                .buttonStyle(PrimaryButton(tint: category.color))
            }
        } else if model.results[category] == nil {
            message(category.icon, "Not scanned yet", "One scan covers every category.") {
                Button("Scan my Mac") { close(); Task { await model.scanAll() } }
                    .buttonStyle(PrimaryButton(tint: category.color))
            }
        } else if items.isEmpty {
            message("checkmark", "Nothing here", "This category is already clean.") { EmptyView() }
        } else {
            VStack(spacing: 14) {
                Treemap(items: items, color: category.color, hovered: $hovered) { model.toggle(category, $0) }
                    .frame(minHeight: 150, idealHeight: 230, maxHeight: 250)
                HStack(spacing: 16) {
                    Text("\(items.count) \(items.count == 1 ? "item" : "items")").foregroundStyle(Theme.muted)
                    Spacer()
                    Button("Select all") { model.setAll(category, true) }
                    Button("Select none") { model.setAll(category, false) }
                }
                .buttonStyle(.plain).font(.system(size: 13, weight: .medium))
                ScrollView {
                    LazyVStack(spacing: 2) {
                        ForEach(items) { item in
                            ItemRow(item: item, color: category.color, hovered: $hovered) { model.toggle(category, item.id) }
                        }
                    }
                }
                .scrollIndicators(.automatic)
            }
        }
    }

    private func message<A: View>(_ icon: String, _ title: String, _ text: String, @ViewBuilder action: () -> A) -> some View {
        VStack(spacing: 12) {
            Image(systemName: icon).font(.system(size: 38, weight: .light)).foregroundStyle(category.color)
                .padding(.bottom, 6)
            Text(title).font(Theme.display(20))
            Text(text).font(.system(size: 14)).foregroundStyle(Theme.muted).multilineTextAlignment(.center)
                .frame(maxWidth: 340).padding(.bottom, 10)
            action()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct ItemRow: View {
    let item: CleanItem
    let color: Color
    @Binding var hovered: UUID?
    let toggle: () -> Void

    var body: some View {
        let hot = hovered == item.id
        HStack(spacing: 12) {
            Button(action: toggle) {
                HStack(spacing: 12) {
                    ZStack {
                        Circle().strokeBorder(Theme.bone.opacity(0.35), lineWidth: 1.5)
                        Circle().fill(color).scaleEffect(item.selected ? 1 : 0.01)
                        Image(systemName: "checkmark").font(.system(size: 10, weight: .bold)).foregroundStyle(Theme.ink)
                            .opacity(item.selected ? 1 : 0)
                    }
                    .frame(width: 20, height: 20)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.name).font(.system(size: 13, weight: .medium)).lineLimit(1).truncationMode(.middle)
                        Text(item.parentPath).font(.system(size: 11)).foregroundStyle(Theme.muted).lineLimit(1).truncationMode(.middle)
                    }
                    Spacer(minLength: 12)
                    Text(fmt(item.size)).font(.system(size: 13)).monospacedDigit()
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(item.selected ? .isSelected : [])
            Button { NSWorkspace.shared.activateFileViewerSelecting([item.url]) } label: {
                Image(systemName: "folder").font(.system(size: 13)).frame(width: 26, height: 26).contentShape(Rectangle())
            }
            .buttonStyle(.plain).foregroundStyle(Theme.muted).help("Show in Finder").accessibilityLabel("Show \(item.name) in Finder")
        }
        .padding(.horizontal, 10).padding(.vertical, 7)
        .background(RoundedRectangle(cornerRadius: 10).fill(hot ? color.opacity(0.14) : .clear))
        .onHover { hovered = $0 ? item.id : (hovered == item.id ? nil : hovered) }
    }
}
