import SwiftUI

/// Calm floating First-Run Welcome & Starter Board Gallery (`EXP10`, `docs/features/workspace/onboarding-and-starter-boards.md`).
/// Zero account wall: opens right on top of the live floating canvas and installs any curated `.summon.json` board in < 150 ms.
struct OnboardingStarterBoardView: View {
    let store: CanvasStore
    let isFirstRun: Bool
    let onOpenSettings: () -> Void
    let onDismiss: () -> Void

    @State private var installingBoardId: String? = nil
    @Environment(\.resolvedTheme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(isFirstRun ? "Welcome to Summon" : "Curated Starter Boards")
                        .font(.system(size: 18, weight: .bold, design: theme.traits.titleFont.swiftUIDesign))
                        .foregroundStyle(theme.textPrimary)
                    Text(
                        isFirstRun
                            ? "Press \(KeyCodeTranslator.displayString(for: store.settings.shortcut)) anytime to summon or hide. Pick a curated board to start in seconds, or begin blank."
                            : "Install any starter template safely as a brand-new profile without modifying your existing boards."
                    )
                    .font(.system(size: 12.5))
                    .foregroundStyle(theme.textSecondary)
                }
                Spacer()
                Button(action: onDismiss) {
                    Image(systemName: "xmark")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(theme.textSecondary)
                        .frame(width: 24, height: 24)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Dismiss Starter Boards")
            }

            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                ForEach(StarterBoardCatalog.allBoards) { board in
                    starterTile(board)
                }
            }

            Divider()

            HStack(spacing: 12) {
                if isFirstRun {
                    Button("Start With Blank Canvas") {
                        store.markOnboardingCompleted()
                        onDismiss()
                    }
                    .buttonStyle(.bordered)
                }

                #if DIRECT_DISTRIBUTION
                if isFirstRun && !AutoPasteService.hasAccessibilityPermission {
                    Button {
                        AutoPasteService.requestAccessibilityPermission(openSystemSettings: true)
                    } label: {
                        Label("Optional: Enable Auto-Paste", systemImage: "hand.raised")
                            .font(.system(size: 11.5))
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(theme.accent)
                }
                #endif

                Spacer()

                if isFirstRun && store.accountUIState == .signedOut {
                    Button("Already have a Summon account? Sign in") {
                        store.markOnboardingCompleted()
                        onDismiss()
                        onOpenSettings()
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 11.5))
                    .foregroundStyle(theme.textSecondary)
                } else if !isFirstRun {
                    Button("Done", action: onDismiss)
                        .buttonStyle(.borderedProminent)
                }
            }
        }
        .padding(20)
        .frame(width: 680)
        .contentPanelSurface(cornerRadius: 18, elevation: 24)
    }

    private func starterTile(_ board: StarterBoardDescriptor) -> some View {
        let accent = ColorPalette.color(fromHex: board.accentHex)
        let isBusy = installingBoardId == board.id

        return Button {
            guard installingBoardId == nil else { return }
            installingBoardId = board.id
            Task { @MainActor in
                let result = await StarterBoardCatalog.installStarterBoardAsync(board, into: store)
                installingBoardId = nil
                if case .success = result {
                    onDismiss()
                }
            }
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    Image(systemName: board.symbolName)
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundStyle(accent)
                        .frame(width: 26, height: 26)
                        .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(accent.opacity(0.16)))

                    VStack(alignment: .leading, spacing: 1) {
                        Text(board.title)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(theme.textPrimary)
                            .lineLimit(1)
                        Text(board.audience)
                            .font(.system(size: 10.5))
                            .foregroundStyle(theme.textSecondary)
                            .lineLimit(1)
                    }
                    Spacer()
                    if isBusy {
                        ProgressView().controlSize(.small)
                    } else {
                        Image(systemName: "plus.circle.fill")
                            .font(.system(size: 14))
                            .foregroundStyle(accent.opacity(0.85))
                    }
                }

                Text(board.summary)
                    .font(.system(size: 11))
                    .foregroundStyle(theme.textSecondary)
                    .lineLimit(3)
                    .multilineTextAlignment(.leading)
            }
            .padding(11)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Color.primary.opacity(theme.isDark ? 0.06 : 0.04))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(accent.opacity(0.28), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }
}
