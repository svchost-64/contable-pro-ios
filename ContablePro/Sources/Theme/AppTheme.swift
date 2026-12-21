import SwiftUI

enum AppTheme {
    static let background = Color(red: 0.05, green: 0.06, blue: 0.09)
    static let surface = Color(red: 0.10, green: 0.11, blue: 0.16)
    static let surfaceElevated = Color(red: 0.14, green: 0.16, blue: 0.22)
    static let border = Color.white.opacity(0.08)

    static let accent = Color(red: 0.39, green: 0.53, blue: 0.95)
    static let accentPurple = Color(red: 0.62, green: 0.38, blue: 0.96)
    static let success = Color(red: 0.16, green: 0.80, blue: 0.54)
    static let warning = Color(red: 0.96, green: 0.70, blue: 0.22)
    static let danger = Color(red: 0.95, green: 0.32, blue: 0.42)

    static let heroGradient = LinearGradient(
        colors: [
            Color(red: 0.18, green: 0.22, blue: 0.46),
            Color(red: 0.11, green: 0.12, blue: 0.22)
        ],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )
}

enum AppFormatters {
    private static let copFormatter: NumberFormatter = {
        let f = NumberFormatter()
        f.numberStyle = .decimal
        f.groupingSeparator = "."
        f.decimalSeparator = ","
        f.maximumFractionDigits = 0
        f.minimumFractionDigits = 0
        return f
    }()

    private static let usdFormatter: NumberFormatter = {
        let f = NumberFormatter()
        f.numberStyle = .decimal
        f.groupingSeparator = ","
        f.decimalSeparator = "."
        f.maximumFractionDigits = 2
        f.minimumFractionDigits = 2
        return f
    }()

    static func money(_ value: Double, currency: String = "USDT") -> String {
        let code = CurrencyCode.from(currency)
        let safe = value.isFinite ? value : 0
        switch code {
        case .cop:
            let rounded = safe.rounded()
            let formatted = copFormatter.string(from: NSNumber(value: rounded)) ?? String(format: "%.0f", rounded)
            return "$\(formatted) COP"
        case .usd:
            let rounded = AccountingMath.roundCents(safe)
            let formatted = usdFormatter.string(from: NSNumber(value: rounded)) ?? String(format: "%.2f", rounded)
            return "$\(formatted) USD"
        case .usdt:
            let rounded = AccountingMath.roundCents(safe)
            let formatted = usdFormatter.string(from: NSNumber(value: rounded)) ?? String(format: "%.2f", rounded)
            return "\(formatted) USDT"
        }
    }

    static func compactAmount(_ value: Double, currency: String = "USDT") -> String {
        let code = CurrencyCode.from(currency)
        if code == .cop {
            let rounded = value.isFinite ? value.rounded() : 0
            return copFormatter.string(from: NSNumber(value: rounded)) ?? String(format: "%.0f", rounded)
        }
        let rounded = AccountingMath.roundCents(value)
        if rounded.truncatingRemainder(dividingBy: 1) == 0 {
            return String(format: "%.0f", rounded)
        }
        let twoDec = String(format: "%.2f", rounded)
        return twoDec.hasSuffix("0") ? String(twoDec.dropLast()) : twoDec
    }

    static func percent(_ value: Double) -> String {
        "\(compactAmount(value))%"
    }

    static func shortMonthDay(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "MMM d"
        return f.string(from: date)
    }

    static func fullDate(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "es_ES")
        f.dateStyle = .medium
        return f.string(from: date)
    }
}

struct GlassCardModifier: ViewModifier {
    var padding: CGFloat = 16

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .background(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(AppTheme.surface)
                    .overlay(
                        RoundedRectangle(cornerRadius: 20, style: .continuous)
                            .stroke(AppTheme.border, lineWidth: 1)
                    )
            )
    }
}

extension View {
    func glassCard(padding: CGFloat = 16) -> some View {
        modifier(GlassCardModifier(padding: padding))
    }
}
