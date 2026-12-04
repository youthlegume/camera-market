import SwiftUI

@main
struct CameraMarketApp: App {
    @State private var market = MarketStore()
    @State private var user = UserStore()
    @Environment(\.scenePhase) private var phase

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(market)
                .environment(user)
                .tint(Theme.ink)
                .preferredColorScheme(.light)
                .task { await market.refresh() }
                .onChange(of: phase) { _, p in
                    if p == .active, let g = DateParse.iso(market.market?.generated), g.timeIntervalSinceNow < -3600 {
                        Task { await market.refresh() }
                    }
                }
        }
    }
}

enum Tab: CaseIterable {
    case market, watchlist, library

    var icon: String {
        switch self {
        case .market: "chart.line.uptrend.xyaxis"
        case .watchlist: "bookmark"
        case .library: "camera"
        }
    }
}

struct RootView: View {
    @State private var tab: Tab = .market
    @State private var searching = false

    var body: some View {
        ZStack(alignment: .bottom) {
            Group {
                switch tab {
                case .market: MarketView()
                case .watchlist: WatchlistView()
                case .library: LibraryView()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(.white)
            TabBar(tab: $tab, searching: $searching)
        }
        .sheet(isPresented: $searching) { SearchView() }
    }
}

/// Floating pill of three tabs plus a round search button, as in the Paper mocks.
struct TabBar: View {
    @Binding var tab: Tab
    @Binding var searching: Bool

    var body: some View {
        HStack {
            HStack(spacing: 4) {
                ForEach(Tab.allCases, id: \.self) { t in
                    Button { tab = t } label: {
                        Image(systemName: t.icon)
                            .font(.system(size: 19, weight: .medium))
                            .foregroundStyle(tab == t ? Theme.ink : Theme.muted)
                            .frame(width: 76, height: 50)
                            .background(tab == t ? Color(hex: 0xEFEFEF) : .clear, in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(6)
            .background(.ultraThinMaterial, in: Capsule())
            .overlay(Capsule().stroke(.black.opacity(0.06)))
            .shadow(color: .black.opacity(0.08), radius: 12, y: 8)
            Spacer()
            Button { searching = true } label: {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 19, weight: .medium)).foregroundStyle(Theme.ink)
                    .frame(width: 62, height: 62)
                    .background(.ultraThinMaterial, in: Circle())
                    .overlay(Circle().stroke(.black.opacity(0.06)))
                    .shadow(color: .black.opacity(0.08), radius: 12, y: 8)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, Theme.margin)
        .padding(.bottom, 4)
        .background(alignment: .bottom) {
            LinearGradient(colors: [.white.opacity(0), .white.opacity(0.92)], startPoint: .top, endPoint: .center)
                .frame(height: 140).ignoresSafeArea().allowsHitTesting(false)
        }
    }
}
