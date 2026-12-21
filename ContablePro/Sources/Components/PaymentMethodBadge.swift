import SwiftUI

extension PaymentMethod {
    var brandPrimary: Color {
        switch self {
        case .binance: return Color(red: 0.95, green: 0.73, blue: 0.18)       // #F3BA2F
        case .nequi: return Color(red: 0.85, green: 0.00, blue: 0.51)         // #DA0081
        case .usdt: return Color(red: 0.15, green: 0.63, blue: 0.48)          // #26A17B
        case .paypal: return Color(red: 0.00, green: 0.44, blue: 0.73)        // #0070BA
        case .bancolombia: return Color(red: 0.99, green: 0.85, blue: 0.14)   // #FDDA24
        case .daviplata: return Color(red: 0.93, green: 0.11, blue: 0.15)     // #ED1C27
        case .zelle: return Color(red: 0.43, green: 0.12, blue: 0.83)         // #6D1ED4
        case .efectivo: return Color(red: 0.13, green: 0.77, blue: 0.37)      // #22C55E
        case .transferencia: return Color(red: 0.39, green: 0.40, blue: 0.95) // #6366F1
        }
    }

    var brandSecondary: Color {
        switch self {
        case .binance: return Color(red: 0.12, green: 0.13, blue: 0.16)
        case .nequi: return Color(red: 0.13, green: 0.00, blue: 0.13)
        case .usdt: return Color(red: 0.06, green: 0.25, blue: 0.19)
        case .paypal: return Color(red: 0.00, green: 0.19, blue: 0.53)
        case .bancolombia: return Color(red: 0.08, green: 0.10, blue: 0.18)
        case .daviplata: return Color(red: 0.38, green: 0.04, blue: 0.06)
        case .zelle: return Color(red: 0.20, green: 0.05, blue: 0.42)
        case .efectivo: return Color(red: 0.05, green: 0.26, blue: 0.14)
        case .transferencia: return Color(red: 0.15, green: 0.16, blue: 0.38)
        }
    }
}

/// Custom vector-drawn branded icon badge for each payment method.
struct PaymentMethodIcon: View {
    let method: PaymentMethod
    var size: CGFloat = 36

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [method.brandPrimary.opacity(0.28), method.brandSecondary],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .overlay(
                    RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
                        .stroke(method.brandPrimary.opacity(0.55), lineWidth: 1.2)
                )

            glyph
                .frame(width: size * 0.58, height: size * 0.58)
        }
        .frame(width: size, height: size)
    }

    @ViewBuilder
    private var glyph: some View {
        switch method {
        case .binance:
            BinanceGlyph()
                .fill(method.brandPrimary)
        case .nequi:
            NequiGlyph()
                .fill(method.brandPrimary)
        case .usdt:
            Text("₮")
                .font(.system(size: size * 0.52, weight: .black, design: .rounded))
                .foregroundStyle(method.brandPrimary)
        case .paypal:
            ZStack {
                Text("P")
                    .font(.system(size: size * 0.46, weight: .black, design: .rounded))
                    .italic()
                    .foregroundStyle(Color(red: 0.00, green: 0.61, blue: 0.87))
                    .offset(x: size * 0.07, y: size * 0.05)
                Text("P")
                    .font(.system(size: size * 0.46, weight: .black, design: .rounded))
                    .italic()
                    .foregroundStyle(.white)
                    .offset(x: -size * 0.05, y: -size * 0.04)
            }
        case .bancolombia:
            VStack(spacing: size * 0.06) {
                Capsule().fill(Color(red: 0.99, green: 0.85, blue: 0.14)).frame(height: size * 0.10)
                Capsule().fill(Color(red: 0.00, green: 0.44, blue: 0.85)).frame(height: size * 0.10)
                Capsule().fill(Color(red: 0.92, green: 0.18, blue: 0.24)).frame(height: size * 0.10)
            }
            .padding(.horizontal, size * 0.04)
        case .daviplata:
            Text("D")
                .font(.system(size: size * 0.50, weight: .black, design: .rounded))
                .foregroundStyle(.white)
        case .zelle:
            Text("Z")
                .font(.system(size: size * 0.50, weight: .black, design: .rounded))
                .foregroundStyle(Color(red: 0.78, green: 0.62, blue: 1.0))
        case .efectivo:
            Image(systemName: "banknote.fill")
                .resizable()
                .scaledToFit()
                .foregroundStyle(method.brandPrimary)
        case .transferencia:
            Image(systemName: "arrow.left.arrow.right.circle.fill")
                .resizable()
                .scaledToFit()
                .foregroundStyle(method.brandPrimary)
        }
    }
}

/// Authentic Binance nested diamond mark.
private struct BinanceGlyph: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let cx = rect.midX
        let cy = rect.midY
        let w = rect.width
        let h = rect.height

        // Center diamond
        path.addPath(diamond(cx: cx, cy: cy, r: w * 0.17))
        // Top chevron
        path.move(to: CGPoint(x: cx, y: rect.minY))
        path.addLine(to: CGPoint(x: cx + w * 0.34, y: cy - h * 0.16))
        path.addLine(to: CGPoint(x: cx + w * 0.22, y: cy - h * 0.05))
        path.addLine(to: CGPoint(x: cx, y: rect.minY + h * 0.22))
        path.addLine(to: CGPoint(x: cx - w * 0.22, y: cy - h * 0.05))
        path.addLine(to: CGPoint(x: cx - w * 0.34, y: cy - h * 0.16))
        path.closeSubpath()

        // Bottom chevron
        path.move(to: CGPoint(x: cx, y: rect.maxY))
        path.addLine(to: CGPoint(x: cx + w * 0.34, y: cy + h * 0.16))
        path.addLine(to: CGPoint(x: cx + w * 0.22, y: cy + h * 0.05))
        path.addLine(to: CGPoint(x: cx, y: rect.maxY - h * 0.22))
        path.addLine(to: CGPoint(x: cx - w * 0.22, y: cy + h * 0.05))
        path.addLine(to: CGPoint(x: cx - w * 0.34, y: cy + h * 0.16))
        path.closeSubpath()

        // Left & right side diamonds
        path.addPath(diamond(cx: rect.minX + w * 0.13, cy: cy, r: w * 0.13))
        path.addPath(diamond(cx: rect.maxX - w * 0.13, cy: cy, r: w * 0.13))
        return path
    }

    private func diamond(cx: CGFloat, cy: CGFloat, r: CGFloat) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: cx, y: cy - r))
        p.addLine(to: CGPoint(x: cx + r, y: cy))
        p.addLine(to: CGPoint(x: cx, y: cy + r))
        p.addLine(to: CGPoint(x: cx - r, y: cy))
        p.closeSubpath()
        return p
    }
}

/// Nequi geometric N + dot emblem.
private struct NequiGlyph: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let w = rect.width
        let h = rect.height

        // Left vertical bar
        path.addRoundedRect(in: CGRect(x: rect.minX + w * 0.16, y: rect.minY + h * 0.15, width: w * 0.18, height: h * 0.70), cornerSize: CGSize(width: 2, height: 2))
        // Right vertical bar
        path.addRoundedRect(in: CGRect(x: rect.maxX - w * 0.34, y: rect.minY + h * 0.15, width: w * 0.18, height: h * 0.70), cornerSize: CGSize(width: 2, height: 2))
        // Diagonal stroke
        path.move(to: CGPoint(x: rect.minX + w * 0.22, y: rect.minY + h * 0.15))
        path.addLine(to: CGPoint(x: rect.minX + w * 0.38, y: rect.minY + h * 0.15))
        path.addLine(to: CGPoint(x: rect.maxX - w * 0.22, y: rect.maxY - h * 0.15))
        path.addLine(to: CGPoint(x: rect.maxX - w * 0.38, y: rect.maxY - h * 0.15))
        path.closeSubpath()

        // Signature accent square dot at bottom-left
        path.addRoundedRect(in: CGRect(x: rect.minX, y: rect.maxY - h * 0.24, width: w * 0.14, height: h * 0.14), cornerSize: CGSize(width: 2, height: 2))
        return path
    }
}

struct PaymentMethodPill: View {
    let method: PaymentMethod

    var body: some View {
        HStack(spacing: 6) {
            PaymentMethodIcon(method: method, size: 22)
            Text(method.displayName)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.white)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(
            Capsule()
                .fill(method.brandPrimary.opacity(0.18))
                .overlay(Capsule().stroke(method.brandPrimary.opacity(0.45), lineWidth: 1))
        )
    }
}

struct PaymentMethodPickerGrid: View {
    @Binding var selection: PaymentMethod

    private let columns = [
        GridItem(.adaptive(minimum: 98), spacing: 10)
    ]

    var body: some View {
        LazyVGrid(columns: columns, spacing: 10) {
            ForEach(PaymentMethod.allCases) { method in
                let isSelected = selection == method
                Button {
                    selection = method
                } label: {
                    HStack(spacing: 8) {
                        PaymentMethodIcon(method: method, size: 26)
                        Text(method.displayName)
                            .font(.caption.weight(.semibold))
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                            .foregroundStyle(.white)
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 8)
                    .background(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(isSelected ? method.brandPrimary.opacity(0.25) : AppTheme.surfaceElevated)
                            .overlay(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .stroke(isSelected ? method.brandPrimary : AppTheme.border, lineWidth: isSelected ? 1.6 : 1)
                            )
                    )
                }
                .buttonStyle(.plain)
            }
        }
    }
}
