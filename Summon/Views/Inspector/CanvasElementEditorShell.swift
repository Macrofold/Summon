import SwiftUI

/// Shared movable, resizable floating Inspector window for every editable canvas element (`Card`, `SpatialZone`,
/// and future composable elements). Standardizes window chrome, 120 Hz GPU drag/resize, honest save status,
/// Escape/⌘W dismissal, scrollable body spacing, and destructive footer layout.
struct CanvasElementEditorShell<
    LeadingHeader: View,
    TypeBadge: View,
    TrailingHeader: View,
    Banners: View,
    BodyContent: View,
    FooterMetrics: View
>: View {
    let store: CanvasStore
    let surface: OverlayFocusedSurface
    let headerTitle: String
    let accessibilityLabel: String
    var minSize: CGSize = CGSize(width: 420, height: 440)
    let deleteLabel: String
    let onDelete: () -> Void

    @ViewBuilder let leadingHeader: () -> LeadingHeader
    @ViewBuilder let typeBadge: () -> TypeBadge
    @ViewBuilder let trailingHeader: () -> TrailingHeader
    @ViewBuilder let banners: () -> Banners
    @ViewBuilder let content: () -> BodyContent
    @ViewBuilder let footerMetrics: () -> FooterMetrics

    @Environment(\.resolvedTheme) private var theme

    private var baseFrame: CGRect {
        if let contextual = store.activeEditorAnchorFrame {
            return GeometryAdapter.adaptedEditorFrame(
                stored: contextual,
                usableSize: store.usableCanvasSize
            )
        }
        return GeometryAdapter.adaptedEditorFrame(
            stored: store.settings.editorFrame?.cgRect,
            usableSize: store.usableCanvasSize
        )
    }

    var body: some View {
        let scale = store.settings.readingTextScale

        FloatingOverlayWindow(
            store: store,
            surface: surface,
            layerPriority: 40,
            subOrder: store.floatingWindowZOrderIndex(for: surface),
            baseFrame: baseFrame,
            minSize: minSize,
            elevation: 24,
            margin: 12,
            onCommitFrame: { finalFrame in
                store.commitEditorFrame(finalFrame)
            },
            header: {
                inspectorHeader(scale: scale)
            },
            content: {
                VStack(spacing: 0) {
                    Divider()
                        .opacity(theme.isDark ? 0.5 : 0.7)

                    banners()

                    ScrollView {
                        VStack(alignment: .leading, spacing: 14) {
                            content()

                            Divider().overlay(theme.border)

                            inspectorFooter()
                        }
                        .padding(16)
                    }
                }
            }
        )
        .accessibilityElement(children: .contain)
        .accessibilityLabel(accessibilityLabel)
    }

    @ViewBuilder
    private func inspectorHeader(scale: ReadingTextScale) -> some View {
        HStack(spacing: 8) {
            leadingHeader()

            HStack(spacing: 8) {
                Text(headerTitle)
                    .font(AppTypography.title(scale, traits: theme.traits))
                    .foregroundStyle(theme.textPrimary)

                typeBadge()

                // Honest persistence status indicator (§7.2: never claims saved when persistence failed)
                if store.persistenceError != nil {
                    Button {
                        store.retrySave()
                    } label: {
                        Label("Unsaved — Retry", systemImage: "exclamationmark.triangle.fill")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.orange)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(Color.orange.opacity(0.14)))
                    }
                    .buttonStyle(.plain)
                } else if store.isSaving || store.hasUnsavedChanges {
                    Text("Saving…")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                } else {
                    Text("Saved")
                        .font(.system(size: 11))
                        .foregroundStyle(.tertiary)
                }

                Spacer()
            }

            trailingHeader()

            Button {
                store.closeEditor()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: 26, height: 26)
                    .background(
                        Circle().fill(Color.primary.opacity(0.06))
                    )
            }
            .buttonStyle(.plain)
            .summonTooltip("Close editor (Esc or ⌘W)")
            .accessibilityLabel("Close editor")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }

    @ViewBuilder
    private func inspectorFooter() -> some View {
        HStack {
            Button(role: .destructive, action: onDelete) {
                Label(deleteLabel, systemImage: "trash")
            }
            .buttonStyle(SummonDestructiveButtonStyle(compact: true))

            Spacer()

            footerMetrics()

            if store.persistenceError == nil {
                Text("SAVES AUTOMATICALLY")
                    .font(LumenFontRegistry.monoFont(size: 9.5, weight: .medium))
                    .tracking(0.5)
                    .foregroundStyle(theme.textTertiary)
            }
        }
    }
}

extension CanvasElementEditorShell where LeadingHeader == EmptyView, TrailingHeader == EmptyView, Banners == EmptyView, FooterMetrics == EmptyView {
    init(
        store: CanvasStore,
        surface: OverlayFocusedSurface,
        headerTitle: String,
        accessibilityLabel: String,
        minSize: CGSize = CGSize(width: 420, height: 440),
        deleteLabel: String,
        onDelete: @escaping () -> Void,
        @ViewBuilder typeBadge: @escaping () -> TypeBadge,
        @ViewBuilder content: @escaping () -> BodyContent
    ) {
        self.init(
            store: store,
            surface: surface,
            headerTitle: headerTitle,
            accessibilityLabel: accessibilityLabel,
            minSize: minSize,
            deleteLabel: deleteLabel,
            onDelete: onDelete,
            leadingHeader: { EmptyView() },
            typeBadge: typeBadge,
            trailingHeader: { EmptyView() },
            banners: { EmptyView() },
            content: content,
            footerMetrics: { EmptyView() }
        )
    }
}
