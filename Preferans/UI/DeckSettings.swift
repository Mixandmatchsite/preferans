import SwiftUI
import CardGameUI
import PreferansEngine

enum DeckFace: String, CaseIterable {
    case classic, illustrated, largePrint

    var title: LocalizedStringKey {
        switch self {
        case .classic: "Classic"
        case .illustrated: "Illustrated"
        case .largePrint: "Large print"
        }
    }
}

enum DeckBack: String, CaseIterable {
    case theme, sapphire, ruby

    var title: LocalizedStringKey {
        switch self {
        case .theme: "Match table"
        case .sapphire: "Sapphire"
        case .ruby: "Ruby"
        }
    }
}

extension EnvironmentValues {
    @Entry var deckFace: DeckFace = .classic
    @Entry var deckBack: DeckBack = .theme
}

struct DeckAppearance: ViewModifier {
    @AppStorage(SettingsKeys.cardFace) private var face = DeckFace.classic
    @AppStorage(SettingsKeys.cardBack) private var back = DeckBack.theme

    func body(content: Content) -> some View {
        content.environment(\.deckFace, face).environment(\.deckBack, back)
    }
}

struct DeckSettingsLink: View {
    @Environment(\.deckFace) private var face
    @Environment(\.deckBack) private var back
    @Environment(\.tableTheme) private var theme

    var body: some View {
        NavigationLink {
            DeckSettings()
        } label: {
            HStack(spacing: 14) {
                CardView(card: .hidden, size: .compact)
                    .frame(width: 46)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Card design").foregroundStyle(theme.textPrimary)
                    HStack(spacing: 4) {
                        Text(face.title)
                        Text(verbatim: "·")
                        Text(back.title)
                    }
                    .font(.subheadline)
                    .foregroundStyle(theme.textSecondary)
                }
            }
            .padding(.vertical, 6)
        }
        .accessibilityIdentifier("settings.deck")
    }
}

struct DeckSettings: View {
    @AppStorage(SettingsKeys.cardFace) private var face = DeckFace.classic
    @AppStorage(SettingsKeys.cardBack) private var back = DeckBack.theme
    @Environment(\.tableTheme) private var theme
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text("Card faces").font(.headline)
                ForEach(DeckFace.allCases, id: \.self) { option in
                    choice(option.title, selected: option == face, action: { face = option }) {
                        HStack(spacing: sizeClass == .regular ? 5 : -15) {
                            CardView(card: .known(Card(.spades, .ace)), size: previewSize)
                            CardView(card: .known(Card(.clubs, .ten)), size: previewSize)
                            CardView(card: .known(Card(.hearts, .king)), size: previewSize)
                        }
                        .environment(\.deckFace, option)
                    }
                    .accessibilityIdentifier("deck.face." + option.rawValue)
                }
                Text("Card backs").font(.headline).padding(.top, 8)
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10),
                                         count: textSize.isAccessibilitySize ? 1 : 3), spacing: 10) {
                    ForEach(DeckBack.allCases, id: \.self) { option in
                        Button { back = option } label: {
                            VStack(spacing: 10) {
                                CardView(card: .hidden, size: .large)
                                    .environment(\.deckBack, option)
                                    .accessibilityHidden(true)
                                Text(option.title).font(.subheadline.weight(.medium))
                                    .multilineTextAlignment(.center)
                            }
                            .frame(maxWidth: .infinity, minHeight: 140)
                            .padding(.vertical, 6)
                            .overlay(alignment: .topTrailing) {
                                if option == back { checkmark.padding(5) }
                            }
                            .background(tile(selected: option == back))
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(option == back ? .isSelected : [])
                        .accessibilityIdentifier("deck.back." + option.rawValue)
                    }
                }
            }
            .foregroundStyle(theme.textPrimary)
            .frame(maxWidth: 560)
            .padding(16)
            .frame(maxWidth: .infinity)
        }
        .background(theme.base.color.ignoresSafeArea())
        .navigationTitle("Card design")
        .themeNavigationChrome()
    }

    private var previewSize: CardView.Size { sizeClass == .regular ? .large : .standard }

    private var checkmark: some View {
        Image(systemName: "checkmark.circle.fill")
            .font(.title3)
            .symbolRenderingMode(.palette)
            .foregroundStyle(theme.onAccent, theme.accentStrong)
            .accessibilityHidden(true)
    }

    private func choice(_ title: LocalizedStringKey, selected: Bool, action: @escaping () -> Void,
                        @ViewBuilder preview: () -> some View) -> some View {
        Button(action: action) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 12) {
                    preview().accessibilityHidden(true)
                    Text(title).fixedSize()
                    Spacer(minLength: 0)
                    if selected { checkmark }
                }
                VStack {
                    preview().accessibilityHidden(true)
                    HStack { Text(title); if selected { checkmark } }
                }.frame(maxWidth: .infinity)
            }
            .font(.body.weight(.medium))
            .padding(12)
            .background(tile(selected: selected))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(title))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func tile(selected: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        return shape.fill(selected ? theme.accentStrong.opacity(0.13) : theme.panelSwatch.color)
            .overlay(shape.strokeBorder(selected ? theme.accentStrong : theme.textPrimary.opacity(0.14),
                                        lineWidth: selected ? 2 : 1))
    }
}
