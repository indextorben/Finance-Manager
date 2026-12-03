import SwiftUI
import UIKit

/// Zentrale Gestaltung. Werte stammen aus der Web-App:
/// `public/css/app.css` (Marke, Radien), `public/css/dashboard.css` (--dash-* Farben, hell und dunkel)
/// und `public/js/theme.js` (hell/dunkel folgt dem System).
enum Theme {
    // MARK: Farben (hell | dunkel)
    static let background = Color(light: 0xF6F8FC, dark: 0x101722)   // --dash-bg
    static let surface = Color(light: 0xFFFFFF, dark: 0x18212F)      // --dash-surface
    static let subtle = Color(light: 0xF5F7FB, dark: 0x202C3D)       // --dash-subtle
    static let border = Color(light: 0xE6EAF1, dark: 0x2D394C)       // --dash-border
    static let text = Color(light: 0x202B40, dark: 0xE6ECF5)         // --dash-text
    static let muted = Color(light: 0x667287, dark: 0x9CAEC5)        // --dash-muted
    static let positive = Color(light: 0x247B5E, dark: 0x79C5A8)     // --dash-positive
    static let negative = Color(light: 0xB3444D, dark: 0xEE969E)     // --dash-negative
    static let accent = Color(light: 0x3768CD, dark: 0x8AAEED)       // --dash-accent
    static let brand = Color(hex: 0x2563EB)                          // --brand
    static let brand2 = Color(hex: 0x4F46E5)                         // --brand2
    static let brandGradient = LinearGradient(colors: [brand, brand2], startPoint: .topLeading, endPoint: .bottomTrailing)
    /// Reihenfolge der Diagrammfarben wie `palette` in dashboard-finance.js.
    static let chartPalette: [Color] = [0x3D6BD6, 0x6486C9, 0x8A9BB9, 0xA6B2C9, 0xB8C4D9, 0xD0D8E5].map { Color(hex: $0) }

    // MARK: Radien und Abstände
    static let cardRadius: CGFloat = 15     // .dashboard-panel
    static let controlRadius: CGFloat = 11  // .btn, .form-control
    static let smallRadius: CGFloat = 9
    static let cardPadding: CGFloat = 20
    static let gap: CGFloat = 14            // .metrics-grid
}

extension Color {
    init(hex: UInt32) {
        self.init(.sRGB, red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255, opacity: 1)
    }

    /// Farbe, die mit dem Hell-/Dunkelmodus des Systems wechselt.
    init(light: UInt32, dark: UInt32) {
        self.init(UIColor { traits in
            let hex = traits.userInterfaceStyle == .dark ? dark : light
            return UIColor(red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
                           blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
        })
    }
}

// MARK: - Bausteine

struct CardStyle: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(Theme.cardPadding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.surface, in: RoundedRectangle(cornerRadius: Theme.cardRadius))
            .overlay(RoundedRectangle(cornerRadius: Theme.cardRadius).stroke(Theme.border, lineWidth: 1))
    }
}

struct ThemedList: ViewModifier {
    func body(content: Content) -> some View {
        content
            .scrollContentBackground(.hidden)
            .background(Theme.background)
            .listRowBackground(Theme.surface)
    }
}

extension View {
    /// Karte wie `.dashboard-panel` der Web-App.
    func card() -> some View { modifier(CardStyle()) }
    /// Hintergrund und Zeilenfarbe für `List` und `Form`.
    func themedList() -> some View { modifier(ThemedList()) }
    func themedScreen() -> some View { background(Theme.background.ignoresSafeArea()) }
}

/// Betrag mit Vorzeichenfarbe; Ziffern gleich breit, damit nichts springt.
struct MoneyText: View {
    let text: String
    var tone: Tone = .plain
    enum Tone { case plain, positive, negative, muted }

    var body: some View {
        Text(text)
            .monospacedDigit()
            .foregroundStyle(color)
            .contentTransition(.numericText())
    }

    private var color: Color {
        switch tone {
        case .plain: Theme.text
        case .positive: Theme.positive
        case .negative: Theme.negative
        case .muted: Theme.muted
        }
    }
}

/// Überschrift einer Karte (`.panel-heading`).
struct PanelHeading: View {
    let title: String
    var subtitle: String?
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.headline).foregroundStyle(Theme.text)
            if let subtitle { Text(subtitle).font(.caption).foregroundStyle(Theme.muted) }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

/// Primäre Schaltfläche mit Markenverlauf (`.btn-primary`).
struct PrimaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, minHeight: 44)
            .background(Theme.brandGradient, in: RoundedRectangle(cornerRadius: Theme.controlRadius))
            .opacity(isEnabled ? (configuration.isPressed ? 0.85 : 1) : 0.45)
    }
}

/// Kleine gefüllte Schaltfläche (`btn-primary btn-sm`).
struct CompactPrimaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .labelStyle(.titleAndIcon)
            .font(.footnote.weight(.semibold))
            .lineLimit(1).fixedSize()
            .foregroundStyle(.white)
            .padding(.horizontal, 12).padding(.vertical, 7)
            .background(Theme.brandGradient, in: RoundedRectangle(cornerRadius: 10))
            .opacity(configuration.isPressed ? 0.8 : 1)
    }
}

/// Umrandete Schaltfläche (`btn-outline-*` der Web-App).
struct OutlineButtonStyle: ButtonStyle {
    var tint: Color = Theme.accent
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .labelStyle(.titleAndIcon)
            .font(.footnote.weight(.semibold))
            .lineLimit(1).fixedSize()
            .foregroundStyle(tint)
            .padding(.horizontal, 12).padding(.vertical, 6)
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(tint, lineWidth: 1))
            .opacity(configuration.isPressed ? 0.6 : 1)
    }
}

// MARK: - Kartenlisten und Badges

struct CardListStyle: ViewModifier {
    func body(content: Content) -> some View {
        content
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .background(Theme.background)
            .listRowSpacing(10)
            .contentMargins(.horizontal, 16, for: .scrollContent)
    }
}

extension View {
    /// Zeile als eigene abgerundete Karte (`.card` der Web-App): Hintergrund und Rand pro Zeile, ohne Trennlinie.
    func cardRow() -> some View {
        self.listRowSeparator(.hidden)
            .listRowInsets(EdgeInsets(top: 10, leading: 14, bottom: 10, trailing: 14))
            .listRowBackground(
                RoundedRectangle(cornerRadius: Theme.cardRadius)
                    .fill(Theme.surface)
                    .overlay(RoundedRectangle(cornerRadius: Theme.cardRadius).stroke(Theme.border, lineWidth: 1))
            )
    }
}

extension View {
    /// Jede Zeile als Karte wie die Tabellenzeilen in `.card` der Web-App.
    func themedCards() -> some View { modifier(CardListStyle()) }
}

/// Kleines Etikett wie Bootstrap-`badge` mit abgesetztem Hintergrund.
struct Badge: View {
    let text: String
    var color: Color = Theme.muted
    var body: some View {
        Text(text)
            .font(.caption2.weight(.semibold))
            .padding(.horizontal, 8).padding(.vertical, 3)
            .foregroundStyle(color)
            .background(color.opacity(0.14), in: Capsule())
    }
}

extension Badge {
    /// Farbe je Buchungs-/Rechnungsstatus.
    init(status: String) {
        let titles = ["paid": "Bezahlt", "open": "Offen", "overdue": "Überfällig", "draft": "Entwurf", "cancelled": "Storniert"]
        let colors: [String: Color] = ["paid": Theme.positive, "open": Theme.accent, "overdue": Theme.negative]
        self.init(text: titles[status] ?? status, color: colors[status] ?? Theme.muted)
    }
}

// MARK: - Seitenkopf wie `.page-header` der Web-App

struct PageHeader: View {
    let eyebrow: String?
    let title: String
    var subtitle: String?
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if let eyebrow {
                Text(eyebrow.uppercased()).font(.caption2.weight(.heavy)).tracking(1.2).foregroundStyle(Theme.accent)
            }
            Text(title).font(.largeTitle.weight(.bold)).foregroundStyle(Theme.text).minimumScaleFactor(0.7).lineLimit(2)
            if let subtitle { Text(subtitle).font(.subheadline).foregroundStyle(Theme.muted) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

/// Hinweisfeld wie `.alert.alert-info`.
struct InfoNote: View {
    let text: String
    var body: some View {
        Label(text, systemImage: "info.circle")
            .font(.footnote)
            .foregroundStyle(Theme.accent)
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.accent.opacity(0.12), in: RoundedRectangle(cornerRadius: Theme.controlRadius))
    }
}

extension View {
    /// Zeile ohne Kartenhintergrund (Kopfbereich, Hinweise) in einer Kartenliste.
    func plainRow() -> some View {
        self.listRowBackground(Color.clear).listRowSeparator(.hidden).listRowInsets(EdgeInsets(top: 6, leading: 0, bottom: 6, trailing: 0))
    }
}

/// Kleine Zusammenfassungs-Pille (`badge rounded-pill text-bg-light border`).
struct SummaryChip: View {
    let text: String
    var body: some View {
        Text(text).font(.footnote.weight(.medium)).foregroundStyle(Theme.text)
            .padding(.horizontal, 14).padding(.vertical, 7)
            .background(Theme.surface, in: Capsule())
            .overlay(Capsule().stroke(Theme.border, lineWidth: 1))
    }
}

/// Kachel mit Symbol (`.account-icon`).
struct IconTile: View {
    let systemName: String
    var tint: Color = Theme.accent
    var size: CGFloat = 44
    var body: some View {
        Image(systemName: systemName)
            .font(.system(size: size * 0.42, weight: .semibold))
            .foregroundStyle(tint)
            .frame(width: size, height: size)
            .background(tint.opacity(0.14), in: RoundedRectangle(cornerRadius: size * 0.3))
            .accessibilityHidden(true)
    }
}
