import SwiftUI

struct PageBackground: View {
    var style: Style = .page
    @Environment(\.colorScheme) private var colorScheme

    enum Style {
        case page
        case header
    }

    var body: some View {
        GeometryReader { proxy in
            Image("CFBCBackground")
                .resizable()
                .scaledToFill()
                .frame(width: proxy.size.width, height: proxy.size.height, alignment: alignment)
                .clipped()
                .overlay { wash }
                .overlay { grid }
        }
        .ignoresSafeArea()
    }

    private var alignment: Alignment {
        switch style {
        case .page:
            return Alignment(horizontal: .center, vertical: .center)
        case .header:
            return .top
        }
    }

    @ViewBuilder
    private var wash: some View {
        switch style {
        case .page:
            LinearGradient(
                colors: pageWash,
                startPoint: .top,
                endPoint: .bottom
            )
        case .header:
            LinearGradient(
                stops: [
                    .init(color: Color(red: 0, green: 40.0 / 255.0, blue: 170.0 / 255.0).opacity(0.90), location: 0),
                    .init(color: Color(red: 0, green: 34.0 / 255.0, blue: 138.0 / 255.0).opacity(0.86), location: 0.58),
                    .init(color: Color(red: 8.0 / 255.0, green: 28.0 / 255.0, blue: 62.0 / 255.0).opacity(0.90), location: 1)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
        }
    }

    private var pageWash: [Color] {
        if colorScheme == .dark {
            return [
                Color(red: 8.0 / 255.0, green: 14.0 / 255.0, blue: 24.0 / 255.0).opacity(0.88),
                Color(red: 6.0 / 255.0, green: 10.0 / 255.0, blue: 18.0 / 255.0).opacity(0.92)
            ]
        }
        return [
            Color(red: 246.0 / 255.0, green: 249.0 / 255.0, blue: 253.0 / 255.0).opacity(0.84),
            Color(red: 236.0 / 255.0, green: 243.0 / 255.0, blue: 250.0 / 255.0).opacity(0.90)
        ]
    }

    @ViewBuilder
    private var grid: some View {
        if style == .page {
            let gridInk = colorScheme == .dark
                ? Color.white.opacity(0.045)
                : Color(red: 10.0 / 255.0, green: 79.0 / 255.0, blue: 168.0 / 255.0).opacity(0.045)
            Canvas { context, size in
                let ink = GraphicsContext.Shading.color(gridInk)
                var path = Path()
                let step: CGFloat = 52
                var y: CGFloat = 0
                while y <= size.height {
                    path.move(to: CGPoint(x: 0, y: y))
                    path.addLine(to: CGPoint(x: size.width, y: y))
                    y += step
                }
                var x: CGFloat = 0
                while x <= size.width {
                    path.move(to: CGPoint(x: x, y: 0))
                    path.addLine(to: CGPoint(x: x, y: size.height))
                    x += step
                }
                context.stroke(path, with: ink, lineWidth: 1)
            }
            .mask(
                LinearGradient(
                    colors: [Color.black.opacity(0.6), Color.clear],
                    startPoint: .top,
                    endPoint: UnitPoint(x: 0.5, y: 0.78)
                )
            )
            .allowsHitTesting(false)
        }
    }
}

extension View {
    func pageBackdrop() -> some View {
        background {
            PageBackground()
        }
    }

    func surfaceCard(cornerRadius: CGFloat = 14, stroke: Color = Brand.hairline, lineWidth: CGFloat = 1) -> some View {
        background(Brand.card, in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .stroke(stroke, lineWidth: lineWidth)
            }
    }
}
