import SwiftUI

/// Direction artistique de Lustra: un degrade "lagon" (sarcelle -> indigo -> violet) pour la marque,
/// une teinte par famille d'outils, des formes arrondies et des chiffres en police ronde.
enum Theme {
    static let lagoon = Color(red: 0.13, green: 0.78, blue: 0.76)
    static let indigo = Color(red: 0.25, green: 0.40, blue: 0.93)
    static let violet = Color(red: 0.42, green: 0.25, blue: 0.85)
    static let accent = indigo

    static let brandColors = [lagoon, indigo, violet]
    static let gradient = LinearGradient(colors: brandColors, startPoint: .topLeading, endPoint: .bottomTrailing)

    static let corner: CGFloat = 14
}

/// Familles d'outils de la barre laterale, chacune avec sa teinte.
enum PageSection: String, CaseIterable {
    case home = "Accueil"
    case clean = "Nettoyage"
    case protect = "Protection"
    case apps = "Applications"
    case speed = "Performance"
    case disk = "Espace disque"
    case lustra = "Lustra"

    var colors: [Color] {
        switch self {
        case .home: Theme.brandColors
        case .clean: [Color(red: 0.13, green: 0.80, blue: 0.74), Color(red: 0.12, green: 0.56, blue: 0.90)]
        case .protect: [Color(red: 0.26, green: 0.80, blue: 0.45), Color(red: 0.08, green: 0.60, blue: 0.60)]
        case .apps: [Color(red: 0.27, green: 0.56, blue: 1.00), Color(red: 0.36, green: 0.30, blue: 0.92)]
        case .speed: [Color(red: 1.00, green: 0.64, blue: 0.22), Color(red: 0.96, green: 0.33, blue: 0.45)]
        case .disk: [Color(red: 0.62, green: 0.40, blue: 0.98), Color(red: 0.32, green: 0.36, blue: 0.93)]
        case .lustra: [Color(red: 0.52, green: 0.57, blue: 0.70), Color(red: 0.32, green: 0.36, blue: 0.50)]
        }
    }

    var color: Color { colors[0] }
    var gradient: LinearGradient { LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing) }
}

/// Pastille d'icone en degrade, utilisee dans les en-tetes, la barre laterale et les raccourcis.
struct IconBadge: View {
    let icon: String
    let section: PageSection
    var size: CGFloat = 46

    var body: some View {
        Image(systemName: icon)
            .font(.system(size: size * 0.46, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(section.gradient, in: RoundedRectangle(cornerRadius: size * 0.26, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: size * 0.26, style: .continuous).strokeBorder(.white.opacity(0.18)))
            .shadow(color: section.color.opacity(0.35), radius: size * 0.16, y: size * 0.06)
    }
}

/// Bouton en pilule pour les zones en degrade (heros).
struct PillButtonStyle: ButtonStyle {
    var filled = true

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.callout.weight(.semibold))
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .foregroundStyle(filled ? AnyShapeStyle(Theme.indigo) : AnyShapeStyle(.white))
            .background {
                if filled { Capsule().fill(.white) } else { Capsule().fill(.white.opacity(0.16)) }
            }
            .overlay(Capsule().strokeBorder(.white.opacity(filled ? 0 : 0.4)))
            .opacity(configuration.isPressed ? 0.8 : 1)
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .contentShape(Capsule())
    }
}

/// Fond doux colore en haut de page: donne une identite a chaque famille sans gener la lecture.
struct SectionWash: View {
    let section: PageSection

    var body: some View {
        LinearGradient(colors: [section.color.opacity(0.13), section.colors[1].opacity(0.04), .clear],
                       startPoint: .top, endPoint: UnitPoint(x: 0.5, y: 0.45))
            .ignoresSafeArea()
            .allowsHitTesting(false)
    }
}

/// Etincelle de la marque, dessinee a la main (les SF Symbols ne peuvent pas servir de logo).
/// Meme geometrie que l'icone de l'app et que docs/logo.svg.
struct SparkleShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        func star(_ cx: CGFloat, _ cy: CGFloat, _ r: CGFloat) {
            let c = CGPoint(x: rect.minX + cx * rect.width, y: rect.minY + cy * rect.height)
            let rx = r * rect.width, ry = r * rect.height
            // Cotes creuses mais pas filiformes: le point de controle est un peu decale du centre (k).
            let k: CGFloat = 0.16
            path.move(to: CGPoint(x: c.x, y: c.y - ry))
            path.addQuadCurve(to: CGPoint(x: c.x + rx, y: c.y), control: CGPoint(x: c.x + k * rx, y: c.y - k * ry))
            path.addQuadCurve(to: CGPoint(x: c.x, y: c.y + ry), control: CGPoint(x: c.x + k * rx, y: c.y + k * ry))
            path.addQuadCurve(to: CGPoint(x: c.x - rx, y: c.y), control: CGPoint(x: c.x - k * rx, y: c.y + k * ry))
            path.addQuadCurve(to: CGPoint(x: c.x, y: c.y - ry), control: CGPoint(x: c.x - k * rx, y: c.y - k * ry))
            path.closeSubpath()
        }
        star(0.42, 0.56, 0.40)
        star(0.78, 0.22, 0.17)
        return path
    }
}

/// Logo texte de la barre laterale.
struct BrandMark: View {
    var body: some View {
        HStack(spacing: 8) {
            SparkleShape()
                .fill(.white)
                .padding(5)
                .frame(width: 26, height: 26)
                .background(Theme.gradient, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
            Text("Lustra").font(.system(.title3, design: .rounded).weight(.bold))
        }
    }
}
