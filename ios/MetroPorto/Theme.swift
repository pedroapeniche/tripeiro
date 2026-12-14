import SwiftUI

enum Theme {
    static let bg = Color(hex: "#09090C")
    static let red = Color(hex: "#E4002B")
    static let stroke = Color.white.opacity(0.09)
    static let fill = Color.white.opacity(0.06)
    static let dim = Color.white.opacity(0.55)

    static func display(_ size: CGFloat, _ weight: Font.Weight = .heavy) -> Font {
        .system(size: size, weight: weight, design: .rounded)
    }
}

struct GlassCard: ViewModifier {
    var padding: CGFloat = 16
    var radius: CGFloat = 26

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous).strokeBorder(Theme.stroke))
    }
}

extension View {
    func glassCard(padding: CGFloat = 16, radius: CGFloat = 26) -> some View {
        modifier(GlassCard(padding: padding, radius: radius))
    }
}

extension Store {
    func pattern(_ leg: Leg) -> Pattern { data.patterns[leg.pattern] }
    func route(_ leg: Leg) -> Route? { data.routes[data.patterns[leg.pattern].route] }
    func color(_ leg: Leg) -> Color { Color(hex: route(leg)?.color ?? "#888888") }
}

extension TimeUtil {
    static func shortDateTime(_ d: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "pt_PT")
        f.timeZone = calendar.timeZone
        f.dateFormat = ymd(d) == ymd(Date()) ? "'Hoje,' HH:mm" : "EEE d MMM, HH:mm"
        return f.string(from: d)
    }
}

/// Pílula de seleção (Agora / Outra hora / Perto de mim).
struct Pill: View {
    let title: String
    var systemImage: String? = nil
    var selected = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if let systemImage { Image(systemName: systemImage) }
                Text(title).lineLimit(1)
            }
            .font(.subheadline.weight(.semibold))
            .padding(.horizontal, 14)
            .frame(height: 38)
            .background(Capsule().fill(selected ? Color.white : Theme.fill))
            .foregroundStyle(selected ? Color.black : Color.white)
            .overlay(Capsule().strokeBorder(selected ? Color.clear : Theme.stroke))
        }
        .buttonStyle(.plain)
    }
}
