import SwiftUI

/// Sizes shared by the picker's view and its window.
enum PickerMetrics {
    static let width: CGFloat = 360
    static let headerHeight: CGFloat = 42
    static let rowHeight: CGFloat = 48
    static let footerHeight: CGFloat = 34
    static let visibleRows = 6
    static let listPadding: CGFloat = 6

    /// Newer versions of macOS use rounder windows and menus.
    static var cornerRadius: CGFloat {
        if #available(macOS 26, *) { 20 } else { 12 }
    }

    /// Keeps the highlight's corners parallel to the panel's.
    static var rowCornerRadius: CGFloat { cornerRadius - listPadding }

    /// Panel height for a history of `count` entries.
    static func height(forItemCount count: Int) -> CGFloat {
        // The empty state needs room for its icon and explanation.
        let rows = count == 0 ? 3 : min(max(count, 2), visibleRows)
        return headerHeight + CGFloat(rows) * rowHeight + 2 * listPadding + footerHeight
    }
}

/// The contents of the picker panel. The glass behind it belongs to the window.
struct PickerView: View {
    let model: PickerModel
    let onPaste: (Int) -> Void
    let onClear: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            header
            if model.store.items.isEmpty {
                emptyState
            } else {
                list
            }
            footer
        }
        .frame(width: PickerMetrics.width)
    }

    private var header: some View {
        HStack {
            Text("Clipboard")
                .font(.headline)
            Spacer()
            if !model.store.items.isEmpty {
                Button("Clear All", action: onClear)
                    .buttonStyle(.accessoryBarAction)
                    .buttonBorderShape(.capsule)
                    .controlSize(.small)
            }
        }
        .padding(.leading, PickerMetrics.listPadding + 10)
        .padding(.trailing, PickerMetrics.listPadding + 4)
        .padding(.top, 4)
        .frame(height: PickerMetrics.headerHeight)
    }

    /// Built by hand: at this size `ContentUnavailableView` leaves out its icon.
    private var emptyState: some View {
        VStack(spacing: 6) {
            Image(systemName: "list.clipboard")
                .font(.system(size: 32))
                .foregroundStyle(.secondary)
                .padding(.bottom, 4)
                .accessibilityHidden(true)
            Text("Nothing Copied Yet")
                .font(.headline)
            Text("Copy something with ⌘C and it appears here.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .multilineTextAlignment(.center)
        .padding(.horizontal, 20)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var list: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(Array(model.store.items.enumerated()), id: \.element.id) { index, item in
                        ClipRow(
                            item: item,
                            preview: model.store.previews[item.id],
                            index: index,
                            isSelected: index == model.selectedIndex
                        )
                            .onTapGesture { onPaste(index) }
                            .id(item.id)
                    }
                }
            }
            // Margins, unlike padding, stay put when the list scrolls to a row.
            .contentMargins(.horizontal, PickerMetrics.listPadding, for: .scrollContent)
            .padding(.vertical, PickerMetrics.listPadding)
            .onChange(of: model.selectedItem?.id, initial: true) { _, id in
                if let id { proxy.scrollTo(id) }
            }
        }
    }

    @ViewBuilder
    private var footer: some View {
        Group {
            if let notice = model.notice {
                Label(notice, systemImage: "exclamationmark.triangle.fill")
                    .symbolRenderingMode(.multicolor)
            } else {
                HStack(spacing: 12) {
                    KeyHint(keys: "↩", action: "Paste")
                    KeyHint(keys: "⇧↩", action: "Plain Text")
                    KeyHint(keys: "⌫", action: "Delete")
                    Spacer()
                    KeyHint(keys: "esc", action: "Close")
                }
            }
        }
        .font(.caption)
        .foregroundStyle(.secondary)
        .lineLimit(1)
        .minimumScaleFactor(0.8)
        .padding(.horizontal, PickerMetrics.listPadding + 10)
        .padding(.bottom, 4)
        .frame(height: PickerMetrics.footerHeight)
    }
}

/// A key cap followed by what the key does.
private struct KeyHint: View {
    let keys: String
    let action: String

    var body: some View {
        HStack(spacing: 4) {
            Text(keys)
                .padding(.horizontal, 5)
                .frame(minWidth: 20, minHeight: 17)
                .background(.quaternary, in: RoundedRectangle(cornerRadius: 5))
            Text(action)
        }
        .accessibilityElement(children: .combine)
    }
}

private struct ClipRow: View {
    let item: ClipItem
    /// Missing for text, and for an image until its thumbnail is ready.
    let preview: ClipPreview?
    let index: Int
    let isSelected: Bool

    @State private var isHovered = false

    var body: some View {
        HStack(spacing: 10) {
            icon
                .frame(width: 32, height: 32)
                .accessibilityHidden(true)
            summary
            Spacer(minLength: 0)
            if index < 9 {
                Text("⌘\(index + 1)")
                    .font(.system(size: 12).monospacedDigit())
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 10)
        .frame(height: PickerMetrics.rowHeight)
        // On the highlight, the system turns primary and secondary text white.
        .environment(\.backgroundProminence, isSelected ? .increased : .standard)
        .foregroundStyle(isSelected ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
        .background {
            RoundedRectangle(cornerRadius: PickerMetrics.rowCornerRadius, style: .continuous)
                .fill(highlight)
        }
        .contentShape(Rectangle())
        .onHover { isHovered = $0 }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }

    private var highlight: AnyShapeStyle {
        if isSelected {
            AnyShapeStyle(Color(nsColor: .selectedContentBackgroundColor))
        } else if isHovered {
            AnyShapeStyle(.quaternary)
        } else {
            AnyShapeStyle(.clear)
        }
    }

    @ViewBuilder
    private var icon: some View {
        switch item.kind {
        case .text:
            if let websiteIcon = preview?.websiteIcon {
                Image(decorative: websiteIcon, scale: 1)
                    .resizable()
                    .interpolation(.high)
                    .scaledToFit()
                    .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                    .frame(width: 20, height: 20)
                    .frame(width: 32, height: 32)
                    // A tile keeps dark and see-through icons visible on the glass.
                    .background(
                        .white.opacity(0.85),
                        in: RoundedRectangle(cornerRadius: 8, style: .continuous)
                    )
            } else {
                symbol(isLink ? "link" : "text.alignleft")
            }
        case .image:
            if let thumbnail = preview?.thumbnail {
                Image(decorative: thumbnail, scale: 1)
                    .resizable()
                    .scaledToFill()
                    .frame(width: 32, height: 32)
                    .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
            } else {
                symbol("photo")
            }
        case .files:
            if let icon = preview?.fileIcon {
                Image(nsImage: icon)
                    .resizable()
            } else {
                symbol("doc")
            }
        }
    }

    private func symbol(_ name: String) -> some View {
        Image(systemName: name)
            .font(.system(size: 14, weight: .medium))
            .foregroundStyle(.secondary)
            .frame(width: 32, height: 32)
            .background(.quaternary, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    @ViewBuilder
    private var summary: some View {
        switch item.kind {
        case .text(let text):
            if isLink {
                titled(text.trimmingCharacters(in: .whitespacesAndNewlines), subtitle: "Link")
            } else {
                // Only the start of a long copy is ever visible.
                Text(String(text.prefix(300)).trimmingCharacters(in: .whitespacesAndNewlines))
                    .font(.system(size: 13))
                    .lineLimit(2)
            }
        case .image:
            titled("Image", subtitle: preview?.dimensions ?? "Picture")
        case .files(let urls):
            titled(
                urls.first?.lastPathComponent ?? "File",
                subtitle: urls.count > 1 ? "and \(urls.count - 1) more" : "File"
            )
        }
    }

    private func titled(_ title: String, subtitle: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(title)
                .font(.system(size: 13))
                .truncationMode(.middle)
            Text(subtitle)
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
        }
        .lineLimit(1)
    }

    private var isLink: Bool { item.linkURL != nil }
}
