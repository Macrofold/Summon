import SwiftUI

/// Calm floating First-Run Welcome & Starter Board Gallery (`EXP10`, `docs/features/workspace/onboarding-and-starter-boards.md`).
/// Zero account wall: opens right on top of the live floating canvas and installs any curated `.summon.json` board in < 150 ms.
struct OnboardingStarterBoardView: View {
    let store: CanvasStore
    let isFirstRun: Bool
    let onOpenSettings: () -> Void
    let onDismiss: () -> Void

    @State private var installingBoardId: String? = nil
    @State private var applyBoardTheme: Bool
    @State private var installErrorMessage: String? = nil
    @Environment(\.resolvedTheme) private var theme

    init(
        store: CanvasStore,
        isFirstRun: Bool,
        onOpenSettings: @escaping () -> Void,
        onDismiss: @escaping () -> Void
    ) {
        self.store = store
        self.isFirstRun = isFirstRun
        self.onOpenSettings = onOpenSettings
        self.onDismiss = onDismiss
        self._applyBoardTheme = State(initialValue: true)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 6) {
                    if isFirstRun {
                        SummonBrandLockupView(markSize: 22, wordmarkSize: 16.5)
                    } else {
                        SummonMonoEyebrow(text: "Starter Boards · \(StarterBoardCatalog.allBoards.count) Roles")
                    }
                    Text(isFirstRun ? "Pick a board to start in seconds" : "Curated Starter Boards")
                        .font(LumenFontRegistry.displayFont(size: 18, traits: theme.traits, weight: .bold))
                        .foregroundStyle(theme.textPrimary)
                    HStack(spacing: 6) {
                        if isFirstRun {
                            Text("Press")
                                .font(LumenFontRegistry.uiFont(size: 12))
                                .foregroundStyle(theme.textSecondary)
                            SummonKeycapView(
                                label: KeyCodeTranslator.displayString(for: store.settings.shortcut),
                                height: 20,
                                showFoilEdge: true
                            )
                            Text("anytime to summon or hide, or start blank.")
                                .font(LumenFontRegistry.uiFont(size: 12))
                                .foregroundStyle(theme.textSecondary)
                        } else {
                            Text("Installs as a brand-new profile without modifying your existing boards.")
                                .font(LumenFontRegistry.uiFont(size: 12))
                                .foregroundStyle(theme.textSecondary)
                        }
                    }
                }
                Spacer()
                Button(action: onDismiss) {
                    Image(systemName: "xmark")
                        .font(.system(size: 11.5, weight: .semibold))
                }
                .buttonStyle(SummonGhostIconButtonStyle(size: 28))
                .accessibilityLabel("Dismiss Starter Boards")
            }

            ScrollView {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                    ForEach(StarterBoardCatalog.allBoards) { board in
                        starterTile(board)
                    }
                }
                .padding(.vertical, 2)
            }
            .frame(maxHeight: 410)

            if let installErrorMessage {
                HStack(spacing: 6) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Color.red)
                    Text(installErrorMessage)
                        .font(LumenFontRegistry.uiFont(size: 11.5))
                        .foregroundStyle(theme.textPrimary)
                        .lineLimit(2)
                    Spacer()
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(
                    RoundedRectangle(cornerRadius: LumenTokens.radiusWell, style: .continuous)
                        .fill(Color.red.opacity(theme.isDark ? 0.14 : 0.08))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: LumenTokens.radiusWell, style: .continuous)
                        .strokeBorder(Color.red.opacity(0.32), lineWidth: 1)
                )
            }

            Divider().overlay(theme.border)

            HStack(spacing: 12) {
                if isFirstRun {
                    Button("Start Blank") {
                        store.markOnboardingCompleted()
                        onDismiss()
                    }
                    .buttonStyle(SummonSecondaryButtonStyle(compact: true))
                }

                Toggle("Apply board’s paired theme to this profile", isOn: $applyBoardTheme)
                    .toggleStyle(.checkbox)
                    .font(LumenFontRegistry.uiFont(size: 11.5, weight: .medium))
                    .foregroundStyle(theme.textSecondary)

                #if DIRECT_DISTRIBUTION
                if isFirstRun && !AutoPasteService.hasAccessibilityPermission {
                    Button {
                        AutoPasteService.requestAccessibilityPermission(openSystemSettings: true)
                    } label: {
                        Label("Enable Auto-Paste", systemImage: "hand.raised")
                            .font(LumenFontRegistry.uiFont(size: 11.5, weight: .medium))
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(theme.iconAccent)
                }
                #endif

                Spacer()

                if isFirstRun && store.accountUIState == .signedOut {
                    Button("Sign in…") {
                        store.markOnboardingCompleted()
                        store.requestedSettingsTab = .account
                        onDismiss()
                        onOpenSettings()
                    }
                    .buttonStyle(SummonSecondaryButtonStyle(compact: true))
                } else if !isFirstRun {
                    Button("Done", action: onDismiss)
                        .buttonStyle(SummonPrimaryButtonStyle(compact: true))
                }
            }
        }
        .padding(20)
        .frame(width: 720)
        .contentPanelSurface(cornerRadius: max(12, theme.traits.panelCornerRadius), elevation: 24, isFocused: true)
    }

    private func starterTile(_ board: StarterBoardDescriptor) -> some View {
        let pairedTheme = ThemeCatalog.theme(id: board.themeId)
        let accent = pairedTheme.resolve(for: theme.colorScheme).iconAccent
        let isBusy = installingBoardId == board.id
        let shape = RoundedRectangle(cornerRadius: max(8, min(14, theme.traits.cardCornerRadius)), style: .continuous)

        return Button {
            guard installingBoardId == nil else { return }
            installingBoardId = board.id
            installErrorMessage = nil
            Task { @MainActor in
                let result = await StarterBoardCatalog.installStarterBoardAsync(
                    board,
                    into: store,
                    applyBoardTheme: applyBoardTheme
                )
                installingBoardId = nil
                switch result {
                case .success:
                    onDismiss()
                case .failure(let error):
                    installErrorMessage = error.localizedDescription
                }
            }
        } label: {
            VStack(alignment: .leading, spacing: 7) {
                HStack(spacing: 8) {
                    Image(systemName: board.symbolName)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(accent)
                        .frame(width: 26, height: 26)
                        .background(
                            RoundedRectangle(cornerRadius: LumenTokens.radiusWell, style: .continuous)
                                .fill(accent.opacity(theme.isDark ? 0.18 : 0.11))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: LumenTokens.radiusWell, style: .continuous)
                                .strokeBorder(accent.opacity(0.28), lineWidth: 1)
                        )

                    VStack(alignment: .leading, spacing: 2) {
                        Text(board.title)
                            .font(LumenFontRegistry.displayFont(size: 13.5, traits: theme.traits, weight: .semibold))
                            .foregroundStyle(theme.textPrimary)
                            .lineLimit(1)
                        HStack(spacing: 5) {
                            Text(board.audience)
                                .font(LumenFontRegistry.uiFont(size: 10.5))
                                .foregroundStyle(theme.textSecondary)
                                .lineLimit(1)
                            SummonTagPill(text: pairedTheme.name, tintColor: accent)
                        }
                    }
                    Spacer()
                    if isBusy {
                        ProgressView().controlSize(.small)
                    } else {
                        Image(systemName: "plus")
                            .font(.system(size: 10.5, weight: .bold))
                            .foregroundStyle(theme.textSecondary)
                            .frame(width: 22, height: 22)
                            .background(
                                RoundedRectangle(cornerRadius: LumenTokens.radiusChip, style: .continuous)
                                    .fill(theme.subtleFill)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: LumenTokens.radiusChip, style: .continuous)
                                    .strokeBorder(theme.border, lineWidth: 1)
                            )
                    }
                }

                Text(board.summary)
                    .font(LumenFontRegistry.uiFont(size: 11.5))
                    .foregroundStyle(theme.textSecondary)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(shape.fill(theme.subtleFill.opacity(0.65)))
            .overlay(shape.strokeBorder(theme.border, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }
}
