import SwiftUI

/// First-class floating Spatial Zone Inspector built from the same `CanvasElementEditorShell`,
/// `ElementIdentityFieldsSection`, and `ElementColorAppearanceSection` hierarchy as `CardEditorView`.
struct ZoneEditorView: View {
    let zone: SpatialZone
    let store: CanvasStore

    @State private var titleInput: String = ""
    @State private var descriptionInput: String = ""
    @State private var isAppearanceExpanded: Bool = true
    @State private var editingColorMode: ColorScheme? = nil
    @State private var isConfirmingDelete: Bool = false
    @State private var isHydrating: Bool = false

    @Environment(\.resolvedTheme) private var theme

    var body: some View {
        let scale = store.settings.readingTextScale
        let memberCount = store.memberCount(for: zone)

        CanvasElementEditorShell(
            store: store,
            surface: .zoneEditor(zone.id),
            headerTitle: "Edit Zone",
            accessibilityLabel: "Zone editor for \(zone.elementDisplayTitle)",
            minSize: CGSize(width: 420, height: 420),
            deleteLabel: "Delete Zone",
            onDelete: {
                if memberCount > 0 {
                    isConfirmingDelete = true
                } else {
                    store.deleteZone(zoneId: zone.id, deleteContainedCards: false)
                }
            },
            typeBadge: {
                InspectorTypeBadgePill(
                    label: "Zone",
                    tooltipTitle: "Spatial Zone",
                    tooltipSubtitle: "Groups cards together so you can move or minimize them as a unit"
                ) {
                    Image(systemName: "rectangle.dashed")
                        .font(.system(size: 10.5, weight: .semibold))
                }
            },
            content: {
                // 1. Shared Title & Description fields
                ElementIdentityFieldsSection(
                    titleLabel: "Title",
                    titlePlaceholder: "Zone title",
                    descriptionLabel: "Description (optional)",
                    descriptionPlaceholder: "Shown when hovering this zone's title…",
                    scale: scale,
                    titleInput: $titleInput,
                    descriptionInput: $descriptionInput,
                    onTitleChanged: { newValue in
                        guard !isHydrating else { return }
                        store.updateZoneTitle(zoneId: zone.id, rawInput: newValue)
                    },
                    onDescriptionChanged: { newValue in
                        guard !isHydrating else { return }
                        store.updateZoneDescription(zoneId: zone.id, description: newValue)
                    }
                )

                // 2. Appearance (Surface Style, Quick Tint, Custom Light/Dark Colors & Live Preview)
                appearanceSection(scale: scale, memberCount: memberCount)

                // 3. Layout & Contents
                layoutContentsSection(scale: scale, memberCount: memberCount)

                // 4. Safe delete confirmation when cards are inside this zone
                if isConfirmingDelete {
                    deleteConfirmationWell(scale: scale, memberCount: memberCount)
                }
            }
        )
        .onAppear {
            syncLocalFieldsFromStore()
        }
        .onChange(of: zone.id) { _, _ in
            isConfirmingDelete = false
            syncLocalFieldsFromStore()
        }
        .onChange(of: zone.updatedAt) { _, _ in
            syncExternalMutationsIfNeeded()
        }
    }

    // MARK: - Appearance Section

    @ViewBuilder
    private func appearanceSection(scale: ReadingTextScale, memberCount: Int) -> some View {
        let previewScheme = editingColorMode ?? theme.colorScheme
        let resolvedAppearance = store.resolvedZoneAppearance(for: zone, colorScheme: previewScheme)

        SummonDisclosureSection(
            isExpanded: $isAppearanceExpanded,
            headerPadding: EdgeInsets(top: 12, leading: 12, bottom: 12, trailing: 12),
            contentPadding: EdgeInsets(top: 0, leading: 12, bottom: 12, trailing: 12)
        ) {
            VStack(alignment: .leading, spacing: 12) {
                // 1. Live Appearance Source Bar + Compact Zone Preview
                HStack(alignment: .top, spacing: 10) {
                    ElementAppearanceSourceBar(
                        store: store,
                        resolved: resolvedAppearance,
                        elementKindLabel: "Zone",
                        scale: scale,
                        onSelectWorkspaceTheme: {
                            store.setZoneAppearanceSource(zoneId: zone.id, source: .workspace)
                        },
                        onSelectSpecificTheme: { themeId in
                            store.setZoneAppearanceSource(zoneId: zone.id, source: .theme, themeId: themeId)
                        },
                        onSaveAsCustomTheme: { name in
                            _ = store.saveElementAppearanceAsCustomTheme(name: name, fromZoneId: zone.id)
                        }
                    )

                    liveZonePreview(memberCount: memberCount, appearance: resolvedAppearance)
                }

                Divider()

                // 2. Unified Frost & Editable Blur Bar, Fill Opacity, Light/Dark Colors, Frame Styling, Borders & Typography
                AppearanceKnobsEditor(
                    resolved: resolvedAppearance,
                    isZone: true,
                    editingColorMode: $editingColorMode,
                    scale: scale,
                    onMutateSpec: { mutate in
                        store.mutateZoneCustomAppearance(zoneId: zone.id, mutate)
                    },
                    onApplyColorPreset: { preset in
                        store.applyZoneColorPreset(zoneId: zone.id, preset: preset)
                    }
                )

                Divider()

                // 3. Quick Accent Tint chips (convenient 1-click colored zone frame highlight)
                VStack(alignment: .leading, spacing: 6) {
                    Text("Quick Accent Tint")
                        .font(AppTypography.caption(scale))
                        .foregroundStyle(.secondary)

                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 4), spacing: 6) {
                        ForEach(SpatialZoneTint.allCases, id: \.self) { tint in
                            let isSelected = (zone.tint == tint)
                            let swatchColor = tint == .neutral
                                ? theme.textSecondary
                                : ColorPalette.color(fromHex: tint.accentHex)

                            Button {
                                store.updateZoneTint(zoneId: zone.id, tint: tint)
                            } label: {
                                HStack(spacing: 5) {
                                    Circle()
                                        .fill(swatchColor)
                                        .frame(width: 8, height: 8)
                                    Text(tint.displayName)
                                        .font(.system(size: 11, weight: .medium))
                                        .foregroundStyle(theme.textPrimary)
                                        .lineLimit(1)
                                    Spacer(minLength: 0)
                                }
                                .padding(.horizontal, 7)
                                .padding(.vertical, 5)
                                .background(
                                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                                        .fill(isSelected ? swatchColor.opacity(theme.isDark ? 0.22 : 0.14) : theme.subtleFill)
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                                        .strokeBorder(
                                            isSelected ? theme.accent : theme.border,
                                            lineWidth: isSelected ? 1.6 : 0.8
                                        )
                                )
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("\(tint.displayName) zone tint")
                            .accessibilityAddTraits(isSelected ? .isSelected : [])
                        }
                    }
                }
            }
        } label: {
            HStack(spacing: 6) {
                Text("Appearance")
                    .font(AppTypography.bodyMedium(scale))
                Spacer()
                Text(resolvedAppearance.source == .workspace
                     ? "Workspace"
                     : (resolvedAppearance.source == .theme ? resolvedAppearance.effectiveThemeName : "Custom"))
                    .font(LumenFontRegistry.monoFont(size: 10, weight: .medium))
                    .foregroundStyle(theme.textSecondary)
            }
        }
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color.primary.opacity(0.035))
        )
    }

    @ViewBuilder
    private func liveZonePreview(memberCount: Int, appearance: ResolvedElementAppearance) -> some View {
        let fgColor = ZoneSurfaceBackground.resolvedForegroundColor(for: appearance)
        let secondaryColor = ZoneSurfaceBackground.resolvedSecondaryColor(for: appearance)

        ZStack(alignment: .topLeading) {
            LinearGradient(
                colors: appearance.isDark
                    ? [ColorPalette.color(fromHex: "#1E293B"), ColorPalette.color(fromHex: "#312E81")]
                    : [ColorPalette.color(fromHex: "#DBEAFE"), ColorPalette.color(fromHex: "#E0E7FF")],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))

            ZoneSurfaceBackground(
                zone: zone,
                appearance: appearance,
                cornerRadius: min(appearance.cornerRadius, 12),
                isFocused: false,
                enableLiveBackdrop: false
            )
            .padding(4)

            VStack(alignment: .leading, spacing: 2) {
                Text(zone.elementDisplayTitle)
                    .font(LumenFontRegistry.displayFont(size: 9.5, traits: appearance.typographyTraits, weight: .semibold))
                    .foregroundStyle(fgColor)
                    .lineLimit(1)
                Text("\(memberCount) \(memberCount == 1 ? "card" : "cards")")
                    .font(LumenFontRegistry.monoFont(size: 8.5, weight: .medium))
                    .foregroundStyle(secondaryColor)
            }
            .padding(.horizontal, 10)
            .padding(.top, 9)
        }
        .frame(width: 110, height: 58)
        .accessibilityLabel("Live zone surface preview")
    }

    // MARK: - Layout & Contents Section

    @ViewBuilder
    private func layoutContentsSection(scale: ReadingTextScale, memberCount: Int) -> some View {
        InspectorSectionWell {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Zone State & Contents")
                            .font(AppTypography.bodyMedium(scale))
                            .foregroundStyle(theme.textPrimary)
                        Text(memberCount == 0
                             ? "No cards currently inside this zone"
                             : "\(memberCount) \(memberCount == 1 ? "card" : "cards") grouped in this zone")
                            .font(AppTypography.secondary(scale))
                            .foregroundStyle(theme.textSecondary)
                    }

                    Spacer()

                    Button {
                        store.toggleZoneMinimized(zoneId: zone.id)
                    } label: {
                        Label(
                            zone.isMinimized ? "Expand Zone" : "Minimize Zone",
                            systemImage: zone.isMinimized ? "arrow.up.left.and.arrow.down.right" : "arrow.down.right.and.arrow.up.left"
                        )
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(theme.textPrimary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .adaptiveGlassControl(cornerRadius: 7)
                    }
                    .buttonStyle(.plain)
                }

                Text("Drag a zone to move it together with its cards. Hold Option (⌥) while dragging to move only the zone frame, or hold Shift (⇧) to snap to the grid.")
                    .font(.system(size: 11))
                    .foregroundStyle(theme.textTertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    // MARK: - Delete Confirmation Well

    @ViewBuilder
    private func deleteConfirmationWell(scale: ReadingTextScale, memberCount: Int) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Delete “\(zone.elementDisplayTitle)”?")
                .font(AppTypography.bodyMedium(scale))
                .foregroundStyle(theme.textPrimary)
            Text("This zone contains \(memberCount) \(memberCount == 1 ? "card" : "cards"). Choose whether to keep those cards on the canvas or delete them along with the zone.")
                .font(.system(size: 11.5))
                .foregroundStyle(theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 8) {
                Button {
                    isConfirmingDelete = false
                    store.deleteZone(zoneId: zone.id, deleteContainedCards: false)
                } label: {
                    Text("Delete Zone (Keep Cards)")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(theme.textPrimary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .adaptiveGlassControl(cornerRadius: 7)
                }
                .buttonStyle(.plain)

                Button(role: .destructive) {
                    isConfirmingDelete = false
                    store.deleteZone(zoneId: zone.id, deleteContainedCards: true)
                } label: {
                    Text("Delete Zone & \(memberCount) \(memberCount == 1 ? "Card" : "Cards")")
                }
                .buttonStyle(SummonDestructiveButtonStyle(compact: true))

                Spacer()

                Button("Cancel") {
                    isConfirmingDelete = false
                }
                .buttonStyle(.plain)
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(theme.textSecondary)
            }
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color.red.opacity(theme.isDark ? 0.14 : 0.07))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(Color.red.opacity(0.32), lineWidth: 1)
        )
    }

    // MARK: - Hydration Helpers

    private func syncLocalFieldsFromStore() {
        isHydrating = true
        titleInput = zone.title
        descriptionInput = zone.zoneDescription
        DispatchQueue.main.async {
            isHydrating = false
        }
    }

    private func syncExternalMutationsIfNeeded() {
        guard !isHydrating else { return }
        if titleInput != zone.title {
            titleInput = zone.title
        }
        if descriptionInput != zone.zoneDescription {
            descriptionInput = zone.zoneDescription
        }
    }
}
