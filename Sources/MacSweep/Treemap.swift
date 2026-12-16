import SwiftUI

/// Squarified treemap: each tile's area is the item's share of the category.
enum TreemapLayout {
    static func rects(for values: [Double], in bounds: CGRect) -> [CGRect] {
        let sum = values.reduce(0, +)
        guard sum > 0, bounds.width > 0, bounds.height > 0 else { return values.map { _ in .zero } }
        let area = Double(bounds.width * bounds.height)
        let areas: [Double] = values.map { $0 / sum * area }
        var out: [CGRect] = []
        var free = bounds
        var i = 0
        while i < areas.count {
            let side = Double(min(free.width, free.height))
            var row: [Double] = [areas[i]]
            while i + row.count < areas.count, worst(row + [areas[i + row.count]], side) <= worst(row, side) {
                row.append(areas[i + row.count])
            }
            let thickness = side > 0 ? row.reduce(0, +) / side : 0
            var offset = 0.0
            for a in row {
                let length = thickness > 0 ? a / thickness : 0
                out.append(free.width >= free.height
                    ? CGRect(x: free.minX, y: free.minY + offset, width: thickness, height: length)
                    : CGRect(x: free.minX + offset, y: free.minY, width: length, height: thickness))
                offset += length
            }
            if free.width >= free.height {
                free = CGRect(x: free.minX + thickness, y: free.minY, width: max(0, free.width - thickness), height: free.height)
            } else {
                free = CGRect(x: free.minX, y: free.minY + thickness, width: free.width, height: max(0, free.height - thickness))
            }
            i += row.count
        }
        return out
    }

    private static func worst(_ row: [Double], _ side: Double) -> Double {
        let s = row.reduce(0, +)
        guard let hi = row.max(), let lo = row.min(), lo > 0, s > 0 else { return .infinity }
        return max(side * side * hi / (s * s), s * s / (side * side * lo))
    }
}

struct Treemap: View {
    let items: [CleanItem]
    let color: Color
    @Binding var hovered: UUID?
    let toggle: (UUID) -> Void
    @State private var shown = false

    var body: some View {
        let tiles = Array(items.prefix(28))
        GeometryReader { g in
            let rects = TreemapLayout.rects(for: tiles.map { Double($0.size) }, in: CGRect(origin: .zero, size: g.size))
            ZStack(alignment: .topLeading) {
                ForEach(Array(zip(tiles, rects).enumerated()), id: \.element.0.id) { i, pair in
                    tile(pair.0, pair.1, index: i)
                }
            }
        }
        .onAppear { shown = true }
    }

    private func tile(_ item: CleanItem, _ rect: CGRect, index: Int) -> some View {
        let w = max(0, rect.width - 3), h = max(0, rect.height - 3)
        let hot = hovered == item.id
        return Button { toggle(item.id) } label: {
            RoundedRectangle(cornerRadius: min(8, w / 4, h / 4))
                .fill(color.opacity(item.selected ? (hot ? 1 : 0.84) : (hot ? 0.28 : 0.13)))
                .overlay(alignment: .topLeading) {
                    if w > 74, h > 40 {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(item.name).font(.system(size: 12, weight: .semibold)).lineLimit(h > 64 ? 2 : 1)
                            Text(fmt(item.size)).font(.system(size: 11)).monospacedDigit().opacity(0.8)
                        }
                        .multilineTextAlignment(.leading)
                        .foregroundStyle(item.selected ? Theme.ink : Theme.bone)
                        .padding(8)
                    }
                }
                .frame(width: w, height: h)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("\(item.name), \(fmt(item.size))")
        .accessibilityLabel("\(item.name), \(fmt(item.size))")
        .accessibilityAddTraits(item.selected ? .isSelected : [])
        .onHover { hovered = $0 ? item.id : (hovered == item.id ? nil : hovered) }
        .scaleEffect(shown ? 1 : 0.6)
        .opacity(shown ? 1 : 0)
        .animation(.bouncy(duration: 0.5).delay(Double(index) * 0.018), value: shown)
        .animation(.snappy(duration: 0.2), value: hot)
        .offset(x: rect.minX, y: rect.minY)
        .transition(.scale(scale: 0.2).combined(with: .opacity))
    }
}
