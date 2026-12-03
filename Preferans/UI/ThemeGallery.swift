import SwiftUI
import CardGameUI
import PreferansEngine

/// Preferans's table themes in the shared gallery. Each tile shows the
/// table's own cards over that theme's backdrop.
struct ThemeGallery: View {
    var body: some View {
        CardGameUI.ThemeGallery(
            catalog: AppTheme.catalog,
            storageKey: SettingsKeys.appTheme,
            strings: ThemeGalleryStrings(
                title: Text("Make it your table"),
                subtitle: Text("Choose a complete look for your cards and table. Changes apply immediately."),
                navigationTitle: Text("Table themes"),
                selectedValue: Text("Selected"),
                notSelectedValue: Text("Not selected")
            ),
            ids: ThemeGalleryIDs(
                screen: UIIdentifiers.screenThemeGallery,
                optionPrefix: UIIdentifiers.themeOption("")
            )
        ) {
            ThemeTablePreview()
        }
    }
}

/// These are the same cards used at the table, so the preview cannot drift to
/// a different deck. Preview content is decorative; the option owns its label.
private struct ThemeTablePreview: View {
    @Environment(\.tableTheme) private var theme

    var body: some View {
        // The gallery draws the theme's backdrop underneath.
        ZStack {
            Ellipse()
                .strokeBorder(theme.accent.opacity(0.24), lineWidth: 1)
                .padding(.horizontal, 14)
                .padding(.vertical, 26)
            HStack(spacing: -19) {
                CardView(card: .hidden, size: .standard)
                    .rotationEffect(.degrees(-13))
                    .offset(y: 5)
                CardView(card: .known(Card(.spades, .ace)), size: .standard)
                    .rotationEffect(.degrees(-3))
                CardView(card: .known(Card(.hearts, .king)), size: .standard)
                    .rotationEffect(.degrees(10))
                    .offset(y: 4)
            }
            .padding(.top, 8)
        }
        .accessibilityHidden(true)
    }
}

#Preview {
    NavigationStack { ThemeGallery() }.appAppearance()
}
