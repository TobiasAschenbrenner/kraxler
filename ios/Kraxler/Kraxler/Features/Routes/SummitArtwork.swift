import SwiftUI

struct SummitArtwork: View {
    let illustration: String
    let stamped: Bool
    let reduceMotion: Bool

    static let ink = Color(red: 0.07, green: 0.40, blue: 0.51)

    var body: some View {
        Color.clear
            .aspectRatio(1.46, contentMode: .fit)
            .overlay {
                GeometryReader { bounds in
                    let width = bounds.size.width
                    ZStack(alignment: .bottom) {
                        Circle()
                            .fill(LinearGradient(
                                colors: [Color(red: 1, green: 0.73, blue: 0.45),
                                         Color(red: 1, green: 0.87, blue: 0.64)],
                                startPoint: .top, endPoint: .bottom
                            ))
                            .frame(width: width * 0.57)
                            .padding(.bottom, bounds.size.height * 0.08)
                        Image(illustration)
                            .resizable()
                            .scaledToFit()
                            .frame(width: width * 0.8)
                            .shadow(color: .brown.opacity(0.13), radius: 2, y: 4)
                            .padding(.bottom, 2)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                }
            }
            .overlay(alignment: .topTrailing) {
                postmark
                    .rotationEffect(.degrees(reduceMotion ? 0 : 13))
                    .scaleEffect(stamped || reduceMotion ? 1 : 1.8)
                    .opacity(stamped || reduceMotion ? 1 : 0)
                    .offset(y: -21)
            }
            .accessibilityHidden(true)
    }

    private var postmark: some View {
        VStack(spacing: 2) {
            Image(systemName: "mountain.2.fill").font(.system(size: 21))
            Text("SENT").font(.system(size: 12, weight: .heavy)).tracking(1.4)
        }
        .frame(width: 76, height: 76)
        .overlay {
            Circle().strokeBorder(lineWidth: 2)
            Circle().strokeBorder(lineWidth: 1.2).padding(5)
        }
        .overlay(alignment: .leading) {
            Path { path in
                for y: CGFloat in [7, 15, 23] {
                    path.move(to: CGPoint(x: 0, y: y))
                    path.addCurve(to: CGPoint(x: 41, y: y),
                                  control1: CGPoint(x: 16, y: y - 10),
                                  control2: CGPoint(x: 25, y: y + 10))
                    path.addCurve(to: CGPoint(x: 72, y: y),
                                  control1: CGPoint(x: 54, y: y - 8),
                                  control2: CGPoint(x: 61, y: y - 4))
                }
            }
            .stroke(style: StrokeStyle(lineWidth: 1.4, lineCap: .round))
            .frame(width: 72, height: 30)
            .offset(x: -72)
        }
        .foregroundStyle(Self.ink)
    }
}
