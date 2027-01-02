import SwiftUI
import UniformTypeIdentifiers

struct ValentineOutlineTabView: View {
    let headingTree: [ValentineHeadingNode]
    let activeHeadingID: String?
    @Binding var collapsedNodeIDs: Set<String>
    let onSelect: (ValentineHeadingNode) -> Void
    let onMove: (String, ValentineHeadingNode, ValentineMarkdownOutlineParser.SectionDropPosition) -> Void

    @State private var draggedHeadingID: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text("TABLE DES MATIÈRES")
                    .font(.system(size: 10.5, weight: .semibold))
                    .tracking(0.6)
                    .foregroundStyle(.secondary)

                if headingTree.isEmpty {
                    VStack(spacing: 8) {
                        Image(systemName: "text.alignleft")
                            .font(.system(size: 20, weight: .light))
                            .foregroundStyle(.tertiary)

                        Text("Aucun titre")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(.secondary)

                        Text("Utilisez # à ###### dans votre texte pour structurer le document.")
                            .font(.system(size: 11))
                            .foregroundStyle(.tertiary)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 24)
                    .padding(.horizontal, 12)
                    .background(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(Color.primary.opacity(0.045))
                    )
                } else {
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(headingTree) { node in
                            ValentineHeadingBranchView(
                                node: node,
                                depth: 0,
                                activeHeadingID: activeHeadingID,
                                collapsedNodeIDs: $collapsedNodeIDs,
                                draggedHeadingID: $draggedHeadingID,
                                onSelect: onSelect,
                                onMove: onMove
                            )
                        }
                    }
                    .padding(6)
                    .background(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(Color.primary.opacity(0.045))
                    )
                }
            }
            .padding(.horizontal, 12)
            .padding(.top, 8)
            .padding(.bottom, 14)
        }
        .scrollEdgeEffectStyle(.soft, for: .top)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// MARK: - Branche et ligne récursives

private struct ValentineInsertionLine: View {
    let color: Color
    let leadingPadding: CGFloat

    var body: some View {
        HStack(spacing: 0) {
            Circle()
                .fill(color)
                .frame(width: 6, height: 6)
            Rectangle()
                .fill(color)
                .frame(height: 2)
        }
        .padding(.leading, leadingPadding)
        .padding(.trailing, 6)
        .allowsHitTesting(false)
    }
}

private struct ValentineHeadingBranchView: View {
    let node: ValentineHeadingNode
    let depth: Int
    let activeHeadingID: String?
    @Binding var collapsedNodeIDs: Set<String>
    @Binding var draggedHeadingID: String?
    let onSelect: (ValentineHeadingNode) -> Void
    let onMove: (String, ValentineHeadingNode, ValentineMarkdownOutlineParser.SectionDropPosition) -> Void

    private var hasChildren: Bool {
        !node.children.isEmpty
    }

    private var isExpanded: Bool {
        !collapsedNodeIDs.contains(node.id)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ValentineHeadingRowView(
                node: node,
                depth: depth,
                hasChildren: hasChildren,
                isExpanded: isExpanded,
                isActive: activeHeadingID == node.id,
                draggedHeadingID: $draggedHeadingID,
                onToggleExpand: toggleCollapse,
                onSelect: { onSelect(node) },
                onMove: onMove
            )

            if hasChildren && isExpanded {
                ForEach(node.children) { child in
                    ValentineHeadingBranchView(
                        node: child,
                        depth: depth + 1,
                        activeHeadingID: activeHeadingID,
                        collapsedNodeIDs: $collapsedNodeIDs,
                        draggedHeadingID: $draggedHeadingID,
                        onSelect: onSelect,
                        onMove: onMove
                    )
                }
            }
        }
    }

    private func toggleCollapse() {
        withAnimation(.easeInOut(duration: 0.14)) {
            if collapsedNodeIDs.contains(node.id) {
                collapsedNodeIDs.remove(node.id)
            } else {
                collapsedNodeIDs.insert(node.id)
            }
        }
    }
}

private struct ValentineHeadingRowView: View {
    @ObservedObject private var typography = ValentineTypographySettings.shared
    let node: ValentineHeadingNode
    let depth: Int
    let hasChildren: Bool
    let isExpanded: Bool
    let isActive: Bool
    @Binding var draggedHeadingID: String?
    let onToggleExpand: () -> Void
    let onSelect: () -> Void
    let onMove: (String, ValentineHeadingNode, ValentineMarkdownOutlineParser.SectionDropPosition) -> Void

    @State private var isHovering = false
    @State private var dropPosition: ValentineMarkdownOutlineParser.SectionDropPosition?
    @State private var rowHeight: CGFloat = 28

    private var rowAccentColor: Color {
        Color(nsColor: typography.snapshot.accentColor)
    }

    var body: some View {
        HStack(alignment: .top, spacing: 4) {
            if hasChildren {
                Button(action: onToggleExpand) {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .rotationEffect(.degrees(isExpanded ? 90 : 0))
                        .frame(width: 16, height: 20)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            } else {
                Color.clear
                    .frame(width: 16, height: 20)
            }

            HStack(spacing: 6) {
                Text(node.title)
                    .font(.system(size: fontSize(for: node.level), weight: fontWeight(for: node.level, isActive: isActive)))
                    .foregroundStyle(.primary)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 1)

                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, minHeight: 20, alignment: .leading)
            .contentShape(Rectangle())
            .onTapGesture {
                onSelect()
            }
        }
        .padding(.leading, CGFloat(depth) * 12 + 4)
        .padding(.trailing, 8)
        .padding(.vertical, 5)
        .background(
            GeometryReader { geo in
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(backgroundColor)
                    .onAppear { rowHeight = geo.size.height }
                    .onChange(of: geo.size.height) { _, newHeight in
                        rowHeight = newHeight
                    }
            }
        )
        .contentShape(Rectangle())
        .overlay(alignment: .top) {
            if dropPosition == .before {
                ValentineInsertionLine(color: rowAccentColor, leadingPadding: CGFloat(depth) * 12 + 4)
                    .offset(y: -2)
            }
        }
        .overlay(alignment: .bottom) {
            if dropPosition == .after {
                ValentineInsertionLine(color: rowAccentColor, leadingPadding: CGFloat(depth) * 12 + 4)
                    .offset(y: 2)
            }
        }
        .opacity(draggedHeadingID == node.id ? 0.4 : 1.0)
        .onHover { hovering in
            isHovering = hovering
        }
        .onDrag {
            draggedHeadingID = node.id
            return NSItemProvider(object: node.id as NSString)
        } preview: {
            HStack(spacing: 6) {
                Image(systemName: "text.alignleft")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(rowAccentColor)
                Text(node.title)
                    .font(.system(size: 11.5, weight: .semibold))
                    .lineLimit(1)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(.regularMaterial, in: Capsule())
        }
        .onDrop(
            of: [.utf8PlainText],
            delegate: ValentineHeadingDropDelegate(
                targetNode: node,
                rowHeight: rowHeight,
                draggedHeadingID: $draggedHeadingID,
                dropPosition: $dropPosition,
                onMove: onMove
            )
        )
    }

    private var backgroundColor: Color {
            if isActive {
                return rowAccentColor.opacity(0.38)
            }
            if isHovering {
                return Color.primary.opacity(0.06)
            }
            return Color.clear
        }

    private func fontSize(for level: Int) -> CGFloat {
        switch level {
        case 1: return 12.5
        case 2: return 12.0
        default: return 11.5
        }
    }

    private func fontWeight(for level: Int, isActive: Bool) -> Font.Weight {
        if isActive { return .semibold }
        return level == 1 ? .semibold : .regular
    }
}

private struct ValentineHeadingDropDelegate: DropDelegate {
    let targetNode: ValentineHeadingNode
    let rowHeight: CGFloat
    @Binding var draggedHeadingID: String?
    @Binding var dropPosition: ValentineMarkdownOutlineParser.SectionDropPosition?
    let onMove: (String, ValentineHeadingNode, ValentineMarkdownOutlineParser.SectionDropPosition) -> Void

    func validateDrop(info: DropInfo) -> Bool {
        guard let sourceID = draggedHeadingID else {
            return info.hasItemsConforming(to: [.utf8PlainText])
        }
        return sourceID != targetNode.id
    }

    func dropEntered(info: DropInfo) {
        updatePosition(for: info)
    }

    func dropUpdated(info: DropInfo) -> DropProposal? {
        updatePosition(for: info)
        return DropProposal(operation: .move)
    }

    func dropExited(info: DropInfo) {
        dropPosition = nil
    }

    func performDrop(info: DropInfo) -> Bool {
        let finalPosition = dropPosition ?? (info.location.y < (rowHeight * 0.5) ? .before : .after)
        defer {
            dropPosition = nil
            draggedHeadingID = nil
        }

        if let sourceID = draggedHeadingID {
            onMove(sourceID, targetNode, finalPosition)
            return true
        }

        guard let provider = info.itemProviders(for: [.utf8PlainText]).first else {
            return false
        }

        provider.loadItem(forTypeIdentifier: UTType.utf8PlainText.identifier, options: nil) { data, _ in
            let resolvedID: String?
            if let rawData = data as? Data {
                resolvedID = String(data: rawData, encoding: .utf8)
            } else if let str = data as? String {
                resolvedID = str
            } else {
                resolvedID = nil
            }

            if let resolvedID {
                DispatchQueue.main.async {
                    onMove(resolvedID, targetNode, finalPosition)
                }
            }
        }
        return true
    }

    private func updatePosition(for info: DropInfo) {
        guard draggedHeadingID != targetNode.id else {
            dropPosition = nil
            return
        }
        let threshold = max(10, rowHeight * 0.5)
        let nextPosition: ValentineMarkdownOutlineParser.SectionDropPosition = info.location.y < threshold ? .before : .after
        if dropPosition != nextPosition {
            dropPosition = nextPosition
        }
    }
}
