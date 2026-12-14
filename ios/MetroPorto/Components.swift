import SwiftUI

extension Color {
    init(hex: String) {
        let s = hex.trimmingCharacters(in: CharacterSet(charactersIn: "#"))
        let v = UInt64(s, radix: 16) ?? 0x888888
        self.init(.sRGB,
                  red: Double((v >> 16) & 0xFF) / 255,
                  green: Double((v >> 8) & 0xFF) / 255,
                  blue: Double(v & 0xFF) / 255,
                  opacity: 1)
    }
}

struct LineBadge: View {
    let route: Route?
    let fallback: String
    var size: CGFloat = 15

    var body: some View {
        Text(route?.short ?? fallback)
            .font(.system(size: size, weight: .heavy, design: .rounded))
            .foregroundStyle(Color(hex: route?.text ?? "#FFFFFF"))
            .frame(minWidth: size * 1.6, minHeight: size * 1.6)
            .padding(.horizontal, 3)
            .background(Color(hex: route?.color ?? "#888888"), in: RoundedRectangle(cornerRadius: 5, style: .continuous))
            .accessibilityLabel("Linha \(route?.short ?? fallback)")
    }
}

/// Hora "08:05" com o "+1" (dia seguinte) mais pequeno.
struct TimeText: View {
    let seconds: Int
    var font: Font = .title2

    var body: some View {
        let parts = TimeUtil.hm(seconds).components(separatedBy: " ")
        HStack(alignment: .firstTextBaseline, spacing: 2) {
            Text(parts[0]).font(font.weight(.bold)).monospacedDigit()
            if parts.count > 1 {
                Text(parts[1]).font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
            }
        }
    }
}
