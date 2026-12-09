import SwiftUI
import AppKit

/// Lightweight Floating Git Diff Review Sheet for Summon's AI Chat / Task window.
/// Shows changed files, +/- stats, syntax-tinted unified diffs, 1-click Copy Diff, Open in Finder/Terminal,
/// and an inline **"Send Review Note to Agent"** box so builders can steer an agent without leaving the HUD.
struct AIGitDiffSheetView: View {
    let snapshot: AIGitDiffSnapshot
    let isRefreshing: Bool
    let onRefresh: () -> Void
    let onCopyDiff: (String, String) -> Void
    let onSendReviewNote: (_ filePath: String?, _ note: String) -> Void
    let onDismiss: () -> Void

    @State private var selectedFilePath: String?
    @State private var reviewNoteDraft: String = ""
    @FocusState private var isNoteFocused: Bool
    @Environment(\.resolvedTheme) private var theme

    private var activeFile: AIGitChangedFile? {
        if let path = selectedFilePath, let hit = snapshot.files.first(where: { $0.path == path }) {
            return hit
        }
        return snapshot.files.first
    }

    private var activeDiffText: String {
        if let file = activeFile, let diff = snapshot.diffByPath[file.path], !diff.isEmpty {
            return diff
        }
        return snapshot.rawDiff
    }

    var body: some View {
        VStack(spacing: 0) {
            // Top Header
            HStack(spacing: 10) {
                Image(systemName: "arrow.triangle.branch")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(theme.iconAccent)

                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 6) {
                        Text("Workspace Changes")
                            .font(.system(size: 13.5, weight: .semibold))
                            .foregroundStyle(theme.textPrimary)
                        if let branch = snapshot.branchName, !branch.isEmpty {
                            Text(branch)
                                .font(LumenFontRegistry.monoFont(size: 10.5, weight: .medium))
                                .foregroundStyle(theme.textSecondary)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 1.5)
                                .background(Capsule().fill(theme.subtleFill))
                        }
                    }
                    HStack(spacing: 8) {
                        Text("\(snapshot.files.count) \(snapshot.files.count == 1 ? "file" : "files")")
                            .font(LumenFontRegistry.monoFont(size: 10.5, weight: .regular))
                            .foregroundStyle(theme.textSecondary)
                        Text("+\(snapshot.totalAdditions)")
                            .font(LumenFontRegistry.monoFont(size: 10.5, weight: .semibold))
                            .foregroundStyle(Color.green)
                        Text("-\(snapshot.totalDeletions)")
                            .font(LumenFontRegistry.monoFont(size: 10.5, weight: .semibold))
                            .foregroundStyle(Color.red)
                    }
                }

                Spacer()

                Button {
                    onCopyDiff(snapshot.rawDiff, "Copied full git diff")
                } label: {
                    Label("Copy All Diff", systemImage: "doc.on.doc")
                        .font(.system(size: 11, weight: .medium))
                }
                .buttonStyle(SummonSecondaryButtonStyle(compact: true))
                .disabled(snapshot.rawDiff.isEmpty)

                Button {
                    NSWorkspace.shared.open(URL(fileURLWithPath: snapshot.directory))
                } label: {
                    Image(systemName: "folder")
                        .font(.system(size: 11.5))
                        .foregroundStyle(theme.textSecondary)
                        .frame(width: 26, height: 24)
                        .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(theme.subtleFill))
                }
                .buttonStyle(.plain)
                .summonTooltip("Reveal repo/worktree in Finder")

                Button(action: onRefresh) {
                    if isRefreshing {
                        ProgressView().controlSize(.mini).frame(width: 26, height: 24)
                    } else {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 11.5))
                            .foregroundStyle(theme.textSecondary)
                            .frame(width: 26, height: 24)
                            .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(theme.subtleFill))
                    }
                }
                .buttonStyle(.plain)
                .disabled(isRefreshing)
                .summonTooltip("Refresh git diff")

                Button(action: onDismiss) {
                    Image(systemName: "xmark")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(theme.textSecondary)
                        .frame(width: 24, height: 24)
                        .background(Circle().fill(theme.subtleFill))
                }
                .buttonStyle(.plain)
                .summonTooltip("Close diff review (Esc)")
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)

            Divider().opacity(0.45)

            // Split View: Changed Files Sidebar + Unified Diff Preview
            HStack(spacing: 0) {
                // Left: Changed Files List
                ScrollView(.vertical, showsIndicators: true) {
                    LazyVStack(alignment: .leading, spacing: 3) {
                        ForEach(snapshot.files) { file in
                            let isSelected = activeFile?.path == file.path
                            Button {
                                selectedFilePath = file.path
                            } label: {
                                HStack(spacing: 6) {
                                    statusBadge(for: file.statusCode)
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(file.fileName)
                                            .font(.system(size: 11.5, weight: isSelected ? .semibold : .medium))
                                            .foregroundStyle(theme.textPrimary)
                                            .lineLimit(1)
                                        if file.path != file.fileName {
                                            Text((file.path as NSString).deletingLastPathComponent)
                                                .font(LumenFontRegistry.monoFont(size: 9.5, weight: .regular))
                                                .foregroundStyle(theme.textTertiary)
                                                .lineLimit(1)
                                                .truncationMode(.head)
                                        }
                                    }
                                    Spacer(minLength: 4)
                                    VStack(alignment: .trailing, spacing: 0) {
                                        if file.additions > 0 {
                                            Text("+\(file.additions)")
                                                .font(LumenFontRegistry.monoFont(size: 9.5, weight: .semibold))
                                                .foregroundStyle(Color.green)
                                        }
                                        if file.deletions > 0 {
                                            Text("-\(file.deletions)")
                                                .font(LumenFontRegistry.monoFont(size: 9.5, weight: .semibold))
                                                .foregroundStyle(Color.red)
                                        }
                                    }
                                }
                                .padding(.horizontal, 8)
                                .padding(.vertical, 6)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(
                                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                                        .fill(isSelected ? theme.accent.opacity(theme.isDark ? 0.16 : 0.10) : Color.clear)
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(8)
                }
                .frame(width: 224)

                Divider().opacity(0.45)

                // Right: Selected File Diff
                VStack(spacing: 0) {
                    if let file = activeFile {
                        HStack(spacing: 8) {
                            Text(file.path)
                                .font(LumenFontRegistry.monoFont(size: 11, weight: .medium))
                                .foregroundStyle(theme.textPrimary)
                                .lineLimit(1)
                                .truncationMode(.head)
                            Spacer()
                            Button {
                                onCopyDiff(activeDiffText, "Copied diff for \(file.fileName)")
                            } label: {
                                Label("Copy File Diff", systemImage: "doc.on.doc")
                                    .font(.system(size: 10.5, weight: .medium))
                            }
                            .buttonStyle(SummonSecondaryButtonStyle(compact: true))
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(theme.subtleFill.opacity(0.6))

                        Divider().opacity(0.35)
                    }

                    ScrollView([.vertical, .horizontal], showsIndicators: true) {
                        if activeDiffText.isEmpty {
                            Text("No text diff available for this file (binary or metadata-only change).")
                                .font(.system(size: 12))
                                .foregroundStyle(theme.textSecondary)
                                .padding(16)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        } else {
                            let lines = activeDiffText.components(separatedBy: .newlines).prefix(600)
                            LazyVStack(alignment: .leading, spacing: 0) {
                                ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                                    diffLineView(line)
                                }
                            }
                            .padding(.vertical, 6)
                            .textSelection(.enabled)
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }

            Divider().opacity(0.45)

            // Bottom Review Note Bar → Sends targeted feedback straight back to the AI agent!
            HStack(spacing: 8) {
                if let file = activeFile {
                    Text("@\(file.fileName)")
                        .font(LumenFontRegistry.monoFont(size: 10.5, weight: .semibold))
                        .foregroundStyle(theme.iconAccent)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 4)
                        .background(RoundedRectangle(cornerRadius: 5, style: .continuous).fill(theme.subtleFill))
                }

                TextField("Leave a review note for the agent (e.g. handle nil edge case, add test)…", text: $reviewNoteDraft)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12))
                    .foregroundStyle(theme.textPrimary)
                    .focused($isNoteFocused)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 6)
                    .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(theme.inputBackground))
                    .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(theme.border, lineWidth: 0.85))
                    .onSubmit { submitNote() }

                Button("Send to Agent") {
                    submitNote()
                }
                .buttonStyle(SummonPrimaryButtonStyle(compact: true))
                .disabled(reviewNoteDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
        }
        .frame(width: 760, height: 500)
        .background(theme.panelSurface)
        .onAppear {
            if selectedFilePath == nil {
                selectedFilePath = snapshot.files.first?.path
            }
        }
        .onExitCommand(perform: onDismiss)
    }

    private func submitNote() {
        let trimmed = reviewNoteDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let targetPath = activeFile?.path
        reviewNoteDraft = ""
        onSendReviewNote(targetPath, trimmed)
        onDismiss()
    }

    @ViewBuilder
    private func statusBadge(for code: String) -> some View {
        let color: Color = {
            switch code {
            case "A", "?": return .green
            case "D": return .red
            case "R": return .purple
            default: return .orange
            }
        }()
        Text(code)
            .font(LumenFontRegistry.monoFont(size: 9.5, weight: .bold))
            .foregroundStyle(color)
            .frame(width: 17, height: 17)
            .background(RoundedRectangle(cornerRadius: 4, style: .continuous).fill(color.opacity(theme.isDark ? 0.18 : 0.12)))
    }

    @ViewBuilder
    private func diffLineView(_ line: String) -> some View {
        let isAdd = line.hasPrefix("+") && !line.hasPrefix("+++")
        let isDel = line.hasPrefix("-") && !line.hasPrefix("---")
        let isHunk = line.hasPrefix("@@")
        let isMeta = line.hasPrefix("diff --git") || line.hasPrefix("index ") || line.hasPrefix("---") || line.hasPrefix("+++")

        let bg: Color = {
            if isAdd { return Color.green.opacity(theme.isDark ? 0.16 : 0.12) }
            if isDel { return Color.red.opacity(theme.isDark ? 0.16 : 0.12) }
            if isHunk { return theme.iconAccent.opacity(theme.isDark ? 0.15 : 0.08) }
            return Color.clear
        }()

        let fg: Color = {
            if isAdd { return theme.isDark ? Color(red: 0.68, green: 0.96, blue: 0.74) : Color(red: 0.07, green: 0.45, blue: 0.19) }
            if isDel { return theme.isDark ? Color(red: 0.99, green: 0.72, blue: 0.72) : Color(red: 0.72, green: 0.11, blue: 0.11) }
            if isHunk { return theme.iconAccent }
            if isMeta { return theme.textTertiary }
            return theme.textPrimary
        }()

        Text(line.isEmpty ? " " : line)
            .font(LumenFontRegistry.monoFont(size: 11, weight: isHunk ? .semibold : .regular))
            .foregroundStyle(fg)
            .padding(.horizontal, 12)
            .padding(.vertical, 1)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(bg)
    }
}
