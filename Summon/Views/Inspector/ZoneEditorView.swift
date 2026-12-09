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
        SummonDisclosureSection(
            isExpanded: $isAppearanceExpanded,
            headerPadding: EdgeInsets(top: 12, leading: 12, bottom: 12, trailing: 12),
            contentPadding: EdgeInsets(top: 0, leading: 12, bottom: 12, trailing: 12)
        ) {
            VStack(alignment: .leading, spacing: 12) {
                // Surface Style (Frosted Blur default vs Clean Flat) + Live Preview
                HStack(alignment: .center, spacing: 12) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Surface Style")
                            .font(AppTypography.caption(scale))
                            .foregroundStyle(.secondary)

                        Picker("Surface Style", selection: Binding(
                            get: { zone.surfaceStyle },
                            set: { store.updateZoneSurfaceStyle(zoneId: zone.id, style: $0) }
                        )) {
                            ForEach(SpatialZoneSurfaceStyle.allCases) { style in
                                Text(style.displayName).tag(style)
                            }
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                        .frame(width: 224)

                        Text(zone.surfaceStyle == .frostedBlur
                             ? "Frosted translucent backdrop (default)"
                             : "Crisp matte surface matching Lumen cards")
                            .font(.system(size: 11))
                            .foregroundStyle(theme.textSecondary)
                    }

                    Spacer()

                    liveZonePreview(memberCount: memberCount)
                }

                Divider()

                // Quick Tint Accent chips (border + subtle frosted wash)
                VStack(alignment: .leading, spacing: 6) {
                    Text("Accent Tint")
                        .font(AppTypography.caption(scale))
                        .foregroundStyle(.secondary)

                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 3), spacing: 6) {
                        ForEach(SpatialZoneTint.allCases, id: \.self) { tint in
                            let isSelected = (zone.tint == tint)
                            let swatchColor = tint == .neutral
                                ? theme.textSecondary
                                : ColorPalette.color(fromHex: tint.accentHex)

                            Button {
                                store.updateZoneTint(zoneId: zone.id, tint: tint)
                            } label: {
                                HStack(spacing: 6) {
                                    Circle()
                                        .fill(swatchColor)
                                        .frame(width: 9, height: 9)
                                    Text(tint.displayName)
                                        .font(.system(size: 11.5, weight: .medium))
                                        .foregroundStyle(theme.textPrimary)
                                        .lineLimit(1)
                                    Spacer(minLength: 0)
                                }
                                .padding(.horizontal, 8)
                                .padding(.vertical, 6)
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

                Divider()

                // Shared Light/Dark Color Presets & Custom Background/Text Swatches
                ElementColorAppearanceSection(
                    appearance: zone.surfaceColors,
                    editingColorMode: $editingColorMode,
                    scale: scale,
                    onApplyPreset: { preset in
                        store.applyZoneColorPreset(zoneId: zone.id, preset: preset)
                    },
                    onSetLightBackground: { hex in
                        store.setZoneBackgroundColor(zoneId: zone.id, hex: hex)
                    },
                    onSetLightForeground: { hex in
                        store.setZoneForegroundColor(zoneId: zone.id, hex: hex)
                    },
                    onSetDarkBackground: { hex in
                        store.setZoneDarkBackgroundColor(zoneId: zone.id, hex: hex)
                    },
                    onSetDarkForeground: { hex in
                        store.setZoneDarkForegroundColor(zoneId: zone.id, hex: hex)
                    }
                )
            }
        } label: {
            Text("Appearance")
                .font(AppTypography.bodyMedium(scale))
        }
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color.primary.opacity(0.035))
        )
    }

    @ViewBuilder
    private func liveZonePreview(memberCount: Int) -> some View {
        let fgColor = ZoneSurfaceBackground.resolvedForegroundColor(for: zone, theme: theme)
        let secondaryColor = ZoneSurfaceBackground.resolvedSecondaryColor(for: zone, theme: theme)

        ZStack(alignment: .topLeading) {
            // Subtle wallpaper-like gradient swatch behind preview so frosted blur translucency is immediately visible
            LinearGradient(
                colors: theme.isDark
                    ? [ColorPalette.color(fromHex: "#1E293B"), ColorPalette.color(fromHex: "#312E81")]
                    : [ColorPalette.color(fromHex: "#DBEAFE"), ColorPalette.color(fromHex: "#E0E7FF")],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))

            ZoneSurfaceBackground(
                zone: zone,
                cornerRadius: 9,
                isFocused: false,
                enableLiveBackdrop: false
            )
            .padding(4)

            VStack(alignment: .leading, spacing: 2) {
                Text(zone.elementDisplayTitle)
                    .font(LumenFontRegistry.monoFont(size: 9.5, weight: .semibold))
                    .foregroundStyle(fgColor)
                    .lineLimit(1)
                Text("\(memberCount) \(memberCount == 1 ? "card" : "cards")")
                    .font(LumenFontRegistry.monoFont(size: 8.5, weight: .medium))
                    .foregroundStyle(secondaryColor)
            }
            .padding(.horizontal, 10)
            .padding(.top, 9)
        }
        .frame(width: 118, height: 60)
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
