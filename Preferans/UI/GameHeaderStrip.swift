import SwiftUI
import CardGameUI
import PreferansEngine

// MARK: - Header strip
//
// Phase and turn information share a flexible column. Frequently used table
// controls stay directly available with full-size touch targets.

extension ProjectionGameScreen {
    var headerStrip: some View {
        headerStripWithSidebarToggle(false)
    }

    func headerStripWithSidebarToggle(_ showsToggle: Bool) -> some View {
        HStack(alignment: .center, spacing: 8) {
            phaseChip
            Spacer(minLength: 8)
            // Each icon owns its touch target; labels can wrap alongside it.
            HStack(spacing: 0) {
                if projection.lastCompletedTrick != nil {
                    lastTrickButton
                }
                scoresheetButton
                if onLeaveTable != nil {
                    leaveButton
                }
                overflowMenu
                if showsToggle {
                    TableIconButton(
                        systemImage: isScoreSidebarOpen ? "chevron.right.square" : "sidebar.right",
                        tint: isScoreSidebarOpen ? theme.accentStrong : theme.textPrimary,
                        accessibilityLabel: isScoreSidebarOpen ? Text("Hide score panel") : Text("Show score panel"),
                        accessibilityID: UIIdentifiers.toggleScoreSidebar
                    ) {
                        withAnimation(reduceSidebarMotion ? nil : .easeInOut(duration: 0.22)) {
                            isScoreSidebarOpen.toggle()
                        }
                    }
                }
            }
        }
        .alert(
            "Leave this table?",
            isPresented: $showLeaveConfirm
        ) {
            Button("Leave table", role: .destructive) {
                onLeaveTable?()
            }
            Button("Stay", role: .cancel) {}
        } message: {
            Text(leaveTableMessage)
        }
    }

    private var lastTrickButton: some View {
        TableIconButton(
            systemImage: "arrow.counterclockwise.circle.fill",
            tint: theme.accentStrong,
            accessibilityLabel: Text("Last trick"),
            accessibilityID: UIIdentifiers.buttonLastTrick
        ) {
            activeSheet = .lastTrick
        }
    }

    /// One-tap exit from the live table. Always reachable so the user is
    /// never trapped — confirms before tearing down the match so a
    /// mistapped exit doesn't lose the deal.
    private var leaveButton: some View {
        TableIconButton(
            systemImage: "xmark.circle.fill",
            accessibilityLabel: Text("Leave table"),
            accessibilityID: UIIdentifiers.buttonLeaveTable
        ) {
            showLeaveConfirm = true
        }
    }

    /// Surfaces the scoresheet directly in the header instead of burying it
    /// in the overflow menu — it's the most-wanted info during a match.
    private var scoresheetButton: some View {
        TableIconButton(
            systemImage: "tablecells.fill",
            style: .capsule,
            accessibilityLabel: Text("Scoresheet"),
            accessibilityID: UIIdentifiers.buttonScoreSheet
        ) {
            activeSheet = .score
        }
    }

    private var phaseChip: some View {
        let finalWinner = pendingAdvance?.finalTrickWinner
        return VStack(alignment: .leading, spacing: 2) {
            (finalWinner == nil ? Text(Localized.phaseTitle(projection.phase)) : Text("Deal complete"))
                .font(.caption.weight(.bold))
                .foregroundStyle(finalWinner == nil ? theme.textPrimary : theme.accentStrong)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier(UIIdentifiers.phaseTitle)
            if let finalWinner {
                Text("Last trick: \(projection.displayName(for: finalWinner))")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(theme.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier(UIIdentifiers.phaseMessage)
            } else if let winner = pendingAdvance?.trickWinner {
                Text("\(projection.displayName(for: winner)) took the trick")
                    .font(.caption)
                    .foregroundStyle(theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier(UIIdentifiers.phaseMessage)
            } else if !shouldShowCenterDealCTA {
                Localized.statusText(projection)
                    .font(.caption)
                    .foregroundStyle(theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier(UIIdentifiers.phaseMessage)
            } else {
                // Idle state: the centered Deal CTA already says everything
                // the message would. Keep the AX node so XCUI tests that
                // sample phase.message in idle still find a label, but make
                // it invisible so the chip stays compact.
                AccessibilityProbe(Localized.statusText(projection), accessibilityID: UIIdentifiers.phaseMessage)
                    .font(.caption)
                    .lineLimit(1)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .feltSurface(.chip, radius: TableTheme.Radius.pill)
    }

    private var overflowMenu: some View {
        SwiftUI.Menu {
            extraMenu

            Button {
                activeSheet = .log
            } label: {
                Label("Activity log", systemImage: "scroll")
            }
            .accessibilityIdentifier(UIIdentifiers.buttonActivityLog)
            Button {
                activeSheet = .rules
            } label: {
                Label("rules.reference.title", systemImage: "book.closed")
            }
            .accessibilityIdentifier(UIIdentifiers.buttonRulesReference)
            Divider()
            Button {
                activeSheet = .settings
            } label: {
                Label("Settings", systemImage: "gearshape")
            }
            if onLeaveTable != nil {
                Divider()
                Button(role: .destructive) {
                    showLeaveConfirm = true
                } label: {
                    Label("Leave table", systemImage: "rectangle.portrait.and.arrow.right")
                }
            }
        } label: {
            TableIconLabel(systemImage: "ellipsis.circle.fill")
                .accessibilityLabel("Menu")
        }
        .accessibilityIdentifier(UIIdentifiers.overflowMenu)
    }
}
