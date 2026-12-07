import SwiftUI

enum Theme {
    static let ink = Color(hex: 0x111111)
    static let muted = Color(hex: 0x9A9A9A)
    static let surface = Color(hex: 0xF2F2F2)
    static let blue = Color(hex: 0x1F8BFF)
    static let red = Color(hex: 0xFF3B1F)
    static let yellow = Color(hex: 0xFFD400)
    static let margin: CGFloat = 20
}

extension Color {
    init(hex: UInt32) {
        self.init(red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255)
    }
}

/// Four sizes, Intern only: display 44, title 32, heading 22, body 15/17.
extension Font {
    static func intern(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        let name = switch weight {
        case .bold, .heavy, .black: "Intern-Bold"
        case .semibold: "Intern-SemiBold"
        case .medium: "Intern-Medium"
        default: "Intern-Regular"
        }
        return .custom(name, size: size)
    }

    static let display = intern(44, .bold)
    static let title = intern(32, .bold)
    static let heading = intern(22, .semibold)
    static let bodyLarge = intern(17)
    static let body = intern(15)
    static let caption = intern(13, .medium)
}

enum Fmt {
    static func usd(_ v: Double?) -> String {
        guard let v else { return "–" }
        return v.formatted(.currency(code: "USD").precision(.fractionLength(0)))
    }

    static func pct(_ v: Double?, sign: Bool = true) -> String {
        guard let v else { return "–" }
        let s = (abs(v) * 100).formatted(.number.precision(.fractionLength(abs(v) < 0.1 ? 1 : 0)))
        return sign ? (v >= 0 ? "+\(s)%" : "−\(s)%") : "\(s)%"
    }

    static func ends(_ iso: String?) -> String {
        guard let d = DateParse.iso(iso) else { return "" }
        let mins = Int(d.timeIntervalSinceNow / 60)
        if mins < 0 { return "Ended" }
        if mins < 60 { return "Ends in \(mins)m" }
        if mins < 60 * 24 { return "Ends in \(mins / 60)h" }
        return "Ends in \(mins / (60 * 24))d"
    }

    /// 1.7M, 62K, 950
    static func count(_ v: Int) -> String {
        v.formatted(.number.notation(.compactName).precision(.significantDigits(1...2)))
    }

    static func ago(_ iso: String?) -> String {
        guard let d = DateParse.iso(iso) else { return "" }
        return d.formatted(.relative(presentation: .named))
    }
}

func changeColor(_ v: Double?) -> Color {
    guard let v else { return Theme.muted }
    return v >= 0 ? Theme.blue : Theme.red
}

func callColor(_ call: String) -> Color {
    switch call {
    case "Buy": Theme.yellow
    case "Sell": Theme.red
    default: Theme.surface
    }
}

/// The tilted rounded label: "Buy", "+6.2%".
struct Sticker: View {
    let text: String
    var fill: Color = Theme.yellow
    var ink: Color = Theme.ink
    var angle: Double = -4
    var size: CGFloat = 15

    var body: some View {
        Text(text)
            .font(.intern(size, .bold))
            .foregroundStyle(ink)
            .padding(.horizontal, size * 1.05)
            .padding(.vertical, size * 0.55)
            .background(fill, in: Capsule())
            .rotationEffect(.degrees(angle))
    }
}

struct CallSticker: View {
    let call: String
    var size: CGFloat = 15
    var angle: Double = -4

    var body: some View {
        Sticker(text: call, fill: callColor(call), ink: call == "Sell" ? .white : Theme.ink, angle: angle, size: size)
    }
}

/// Memory cache in front of URLSession's disk cache. AsyncImage drops loads when a view redraws mid-fetch.
actor ImageLoader {
    static let shared = ImageLoader()
    private let cache = NSCache<NSString, UIImage>()
    private let session: URLSession = {
        let c = URLSessionConfiguration.default
        c.urlCache = URLCache(memoryCapacity: 20 << 20, diskCapacity: 300 << 20)
        c.requestCachePolicy = .returnCacheDataElseLoad
        return URLSession(configuration: c)
    }()

    func image(_ url: URL) async -> UIImage? {
        if let hit = cache.object(forKey: url.absoluteString as NSString) { return hit }
        for attempt in 0..<2 {
            if let (data, _) = try? await session.data(from: url), let img = UIImage(data: data) {
                let thumb = img.preparingThumbnail(of: CGSize(width: 1200, height: 1200 * img.size.height / max(img.size.width, 1))) ?? img
                cache.setObject(thumb, forKey: url.absoluteString as NSString)
                return thumb
            }
            try? await Task.sleep(for: .milliseconds(400 * (attempt + 1)))
        }
        return nil
    }
}

struct RemoteImage: View {
    let url: String?
    var mode: ContentMode = .fit
    @State private var image: UIImage?

    /// Absolute links load as is; relative ones (our studio renders) resolve against the data folder.
    static func resolve(_ s: String) -> URL? {
        if s.hasPrefix("http") { return URL(string: s) }
        let base = UserDefaults.standard.string(forKey: "baseURL") ?? MarketStore.defaultBase
        return URL(string: s, relativeTo: URL(string: base + "/"))?.absoluteURL
    }

    var body: some View {
        ZStack {
            if let image {
                // Clear base takes the offered size; the overlay fills it and is clipped to it.
                Color.clear.overlay { Image(uiImage: image).resizable().aspectRatio(contentMode: mode) }.clipped()
            } else {
                Image(systemName: "camera")
                    .font(.system(size: 28, weight: .light))
                    .foregroundStyle(Theme.muted.opacity(0.5))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .task(id: url) {
            guard let url, let u = Self.resolve(url) else { return }
            let loaded = await ImageLoader.shared.image(u)
            withAnimation(.easeOut(duration: 0.2)) { image = loaded }
        }
    }
}

/// Fades the card surface over a photo so text placed on it stays readable.
struct Scrim: View {
    var edge: VerticalEdge = .top
    var length: CGFloat = 0.45

    var body: some View {
        GeometryReader { g in
            LinearGradient(colors: [Theme.surface.opacity(0.94), Theme.surface.opacity(0.7), Theme.surface.opacity(0)],
                           startPoint: edge == .top ? .top : .bottom, endPoint: edge == .top ? .bottom : .top)
                .frame(height: g.size.height * length)
                .frame(maxHeight: .infinity, alignment: edge == .top ? .top : .bottom)
        }
        .allowsHitTesting(false)
    }
}

/// Product photo filling a soft grey tile.
struct PhotoTile: View {
    let url: String?
    var radius: CGFloat = 20

    var body: some View {
        RoundedRectangle(cornerRadius: radius, style: .continuous)
            .fill(Theme.surface)
            .overlay(RemoteImage(url: url, mode: .fill))
            .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
    }
}

struct Sparkline: View {
    let values: [Double?]
    var color: Color = Theme.blue

    var body: some View {
        GeometryReader { geo in
            let pts = values.enumerated().compactMap { i, v in v.map { (i, $0) } }
            if pts.count > 1, let lo = pts.map(\.1).min(), let hi = pts.map(\.1).max() {
                let span = max(hi - lo, hi * 0.02)
                let step = geo.size.width / CGFloat(max(values.count - 1, 1))
                let point: ((Int, Double)) -> CGPoint = { p in
                    CGPoint(x: CGFloat(p.0) * step, y: geo.size.height * (1 - CGFloat((p.1 - lo) / span)) * 0.9 + 2)
                }
                Path { path in
                    path.move(to: point(pts[0]))
                    for p in pts.dropFirst() { path.addLine(to: point(p)) }
                }
                .stroke(color, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                Circle().fill(color).frame(width: 6, height: 6).position(point(pts[pts.count - 1]))
            }
        }
    }
}

struct SectionTitle: View {
    let text: String
    var trailing: String? = nil

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(text).font(.heading).foregroundStyle(Theme.ink)
            Spacer()
            if let trailing { Text(trailing).font(.body).foregroundStyle(Theme.muted) }
        }
        .padding(.horizontal, Theme.margin)
    }
}

struct ChipButton: View {
    let text: String
    var count: Int? = nil
    var selected = false

    var body: some View {
        HStack(spacing: 6) {
            Text(text).font(.intern(15, selected ? .semibold : .medium)).foregroundStyle(selected ? .white : Theme.ink)
            if let count { Text("\(count)").font(.intern(15, .medium)).foregroundStyle(selected ? .white.opacity(0.7) : Theme.muted) }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(selected ? Theme.blue : Theme.surface, in: Capsule())
    }
}

// MARK: Motion

enum Motion {
    /// Release and reveal spring: short, with a visible overshoot.
    static let bounce = Animation.spring(response: 0.32, dampingFraction: 0.55)
    /// Press-down spring: quick and firm.
    static let press = Animation.spring(response: 0.16, dampingFraction: 0.8)
}

/// Squishes on press and springs back with a little overshoot.
struct BouncyButtonStyle: ButtonStyle {
    var scale: CGFloat = 0.95

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? scale : 1)
            .animation(configuration.isPressed ? Motion.press : Motion.bounce, value: configuration.isPressed)
    }
}

extension ButtonStyle where Self == BouncyButtonStyle {
    static var bouncy: BouncyButtonStyle { .init() }
}

/// Pops content in on first appearance: rises, scales up and settles with a bounce.
struct Reveal: ViewModifier {
    var delay: Double
    @State private var shown = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .opacity(shown ? 1 : 0)
            .scaleEffect(shown || reduceMotion ? 1 : 0.94)
            .offset(y: shown || reduceMotion ? 0 : 14)
            .onAppear {
                guard !shown else { return }
                withAnimation(reduceMotion ? .easeOut(duration: 0.2) : Motion.bounce.delay(delay)) { shown = true }
            }
    }
}

extension View {
    /// Staggers by index, capped so rows deep in a list never wait long.
    func reveal(_ index: Int = 0) -> some View {
        modifier(Reveal(delay: Double(min(index, 6)) * 0.035))
    }
}
