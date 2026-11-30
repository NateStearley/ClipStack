import SwiftUI

/// The contents of the picker panel.
struct PickerView: View {
    static let width: CGFloat = 340
    static let headerHeight: CGFloat = 34
    static let rowHeight: CGFloat = 52
    static let footerHeight: CGFloat = 28
    static let visibleRows = 6

    /// Panel height for a history of `count` entries.
    static func height(forItemCount count: Int) -> CGFloat {
        let rows = max(2, min(count, visibleRows))
        return headerHeight + CGFloat(rows) * rowHeight + 8 + footerHeight
    }

    let model: PickerModel
    let onPaste: (Int) -> Void
    let onClear: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            if model.store.items.isEmpty {
                ContentUnavailableView(
                    "Nothing copied yet",
                    systemImage: "clipboard",
                    description: Text("Copy something with ⌘C and it appears here.")
                )
                .controlSize(.small)
                .frame(maxHeight: .infinity)
            } else {
                list
            }
            Divider()
            footer
        }
        .frame(width: Self.width)
    }

    private var header: some View {
        HStack {
            Text("Clipboard").font(.headline)
            Spacer()
            if !model.store.items.isEmpty {
                Button("Clear all", action: onClear)
                    .buttonStyle(.plain)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 12)
        .frame(height: Self.headerHeight - 1)
    }

    private var list: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(Array(model.store.items.enumerated()), id: \.element.id) { index, item in
                        ClipRow(item: item, index: index, isSelected: index == model.selectedIndex)
                            .frame(height: Self.rowHeight)
                            .contentShape(Rectangle())
                            .onTapGesture { onPaste(index) }
                            .id(item.id)
                    }
                }
                .padding(.horizontal, 6)
                .padding(.vertical, 4)
            }
            .onChange(of: model.selectedItem?.id, initial: true) { _, id in
                if let id { proxy.scrollTo(id) }
            }
        }
    }

    private var footer: some View {
        Text(model.notice ?? "↑↓ choose   ↩ paste   ⇧↩ plain   ⌫ delete   esc close")
            .font(.caption)
            .foregroundStyle(model.notice == nil ? AnyShapeStyle(.secondary) : AnyShapeStyle(.orange))
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .padding(.horizontal, 10)
            .frame(height: Self.footerHeight - 1)
    }
}

private struct ClipRow: View {
    let item: ClipItem
    let index: Int
    let isSelected: Bool

    var body: some View {
        HStack(spacing: 10) {
            preview
            Spacer(minLength: 0)
            if index < 9 {
                Text("⌘\(index + 1)")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(isSelected ? AnyShapeStyle(.white.opacity(0.8)) : AnyShapeStyle(.tertiary))
            }
        }
        .padding(.horizontal, 8)
        .frame(maxHeight: .infinity)
        .foregroundStyle(isSelected ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
        .background {
            if isSelected {
                RoundedRectangle(cornerRadius: 7).fill(Color.accentColor)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }

    @ViewBuilder
    private var preview: some View {
        switch item.kind {
        case .text(let text):
            // Only the start of a long copy is ever visible.
            Text(String(text.prefix(300)).trimmingCharacters(in: .whitespacesAndNewlines))
                .font(.system(size: 13))
                .lineLimit(2)
                .truncationMode(.tail)
        case .image(let data):
            if let image = NSImage(data: data) {
                Image(nsImage: image)
                    .resizable()
                    .scaledToFit()
                    .frame(maxWidth: 90, maxHeight: 40)
                    .clipShape(RoundedRectangle(cornerRadius: 4))
                Text("Image").font(.system(size: 13))
            } else {
                Label("Image", systemImage: "photo")
            }
        case .files(let urls):
            Image(nsImage: NSWorkspace.shared.icon(forFile: urls.first?.path(percentEncoded: false) ?? ""))
                .resizable()
                .frame(width: 28, height: 28)
            VStack(alignment: .leading, spacing: 1) {
                Text(urls.first?.lastPathComponent ?? "File")
                    .font(.system(size: 13))
                    .lineLimit(1)
                    .truncationMode(.middle)
                if urls.count > 1 {
                    Text("and \(urls.count - 1) more").font(.caption).opacity(0.7)
                }
            }
        }
    }
}
