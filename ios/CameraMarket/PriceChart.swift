import Charts
import SwiftUI

/// Weekly median sold price, styled after Liveline: one line, soft fill, a live dot with a value pill,
/// faint grid with labels on the trailing edge, and a dashed forecast past today.
struct PriceChart: View {
    let weeks: [Week]
    let forecast: Forecast?
    @State private var range: Range = .threeMonths

    enum Range: String, CaseIterable, Identifiable {
        case oneMonth = "1M", threeMonths = "3M", sixMonths = "6M", ahead = "Next 3M"
        var id: String { rawValue }
        var weeks: Int { switch self { case .oneMonth: 5; case .threeMonths: 13; case .sixMonths, .ahead: 26 } }
    }

    private struct Point: Identifiable {
        let date: Date
        let usd: Double
        var id: Date { date }
    }

    private var points: [Point] {
        weeks.suffix(range.weeks).compactMap { w in w.medianUsd.map { Point(date: w.date, usd: $0) } }
    }

    private var forecastPoint: Point? {
        guard range == .ahead, let f = forecast, let usd = f.usd, let d = DateParse.day(f.date) else { return nil }
        return Point(date: d, usd: usd)
    }

    private var yDomain: ClosedRange<Double> {
        var vals = points.map(\.usd)
        if range == .ahead, let f = forecast { vals += [f.lowUsd, f.highUsd].compactMap { $0 } }
        let lo = vals.min() ?? 0, hi = vals.max() ?? 1
        let pad = max((hi - lo) * 0.18, hi * 0.03)
        return (lo - pad)...(hi + pad)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            chart.frame(height: 220)
            HStack(spacing: 4) {
                ForEach(Range.allCases) { r in
                    Button { withAnimation(Motion.bounce) { range = r } } label: {
                        Text(r.rawValue)
                            .font(.intern(15, range == r ? .semibold : .medium))
                            .foregroundStyle(range == r ? Theme.ink : Theme.muted)
                            .padding(.horizontal, 14).padding(.vertical, 7)
                            .background(range == r ? Color.white : .clear, in: Capsule())
                            .shadow(color: .black.opacity(range == r ? 0.08 : 0), radius: 2, y: 1)
                    }
                    .buttonStyle(.bouncy)
                }
            }
            .padding(4)
            .background(Theme.surface, in: Capsule())
            .padding(.horizontal, Theme.margin)
        }
    }

    @ViewBuilder private var chart: some View {
        let pts = points
        let last = pts.last
        let domain = yDomain
        Chart {
            ForEach(pts) { p in
                AreaMark(x: .value("Week", p.date), yStart: .value("Floor", domain.lowerBound), yEnd: .value("USD", p.usd))
                    .interpolationMethod(.catmullRom)
                    .foregroundStyle(LinearGradient(colors: [Theme.blue.opacity(0.16), Theme.blue.opacity(0)],
                                                    startPoint: .top, endPoint: .bottom))
                LineMark(x: .value("Week", p.date), y: .value("USD", p.usd), series: .value("Series", "price"))
                    .interpolationMethod(.catmullRom)
                    .foregroundStyle(Theme.blue)
                    .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round))
            }
            if let last, let fp = forecastPoint, let f = forecast, let lo = f.lowUsd, let hi = f.highUsd {
                AreaMark(x: .value("Week", last.date), yStart: .value("Low", last.usd), yEnd: .value("High", last.usd),
                         series: .value("Band", "band"))
                    .foregroundStyle(Theme.blue.opacity(0.08))
                AreaMark(x: .value("Week", fp.date), yStart: .value("Low", lo), yEnd: .value("High", hi),
                         series: .value("Band", "band"))
                    .foregroundStyle(Theme.blue.opacity(0.08))
                ForEach([last, fp]) { p in
                    LineMark(x: .value("Week", p.date), y: .value("USD", p.usd), series: .value("Series", "forecast"))
                        .foregroundStyle(Theme.blue)
                        .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round, dash: [2, 5]))
                }
                PointMark(x: .value("Week", fp.date), y: .value("USD", fp.usd))
                    .symbol { Circle().strokeBorder(Theme.blue, lineWidth: 2).background(Circle().fill(.white)).frame(width: 10, height: 10) }
                    .annotation(position: .trailing, spacing: 6) { valuePill(fp.usd) }
                RuleMark(x: .value("Today", last.date))
                    .foregroundStyle(Theme.muted.opacity(0.25))
                    .lineStyle(StrokeStyle(lineWidth: 1))
            }
            if let last {
                PointMark(x: .value("Week", last.date), y: .value("USD", last.usd))
                    .symbol {
                        ZStack {
                            Circle().fill(Theme.blue.opacity(0.15)).frame(width: 24, height: 24)
                            Circle().fill(Theme.blue).frame(width: 9, height: 9).overlay(Circle().stroke(.white, lineWidth: 2))
                        }
                    }
                    .annotation(position: .trailing, spacing: 8) { if forecastPoint == nil { valuePill(last.usd) } }
            }
        }
        .chartYScale(domain: domain)
        .chartYAxis {
            AxisMarks(position: .trailing, values: .automatic(desiredCount: 4)) { v in
                AxisGridLine(stroke: StrokeStyle(lineWidth: 1)).foregroundStyle(Theme.surface)
                AxisValueLabel { if let d = v.as(Double.self) { Text(Fmt.usd(d)).font(.intern(12)).foregroundStyle(Theme.muted) } }
            }
        }
        .chartXAxis {
            AxisMarks(values: .automatic(desiredCount: 4)) { v in
                AxisValueLabel {
                    if let d = v.as(Date.self) { Text(d, format: .dateTime.month(.abbreviated)).font(.intern(12)).foregroundStyle(Theme.muted) }
                }
            }
        }
        .padding(.leading, Theme.margin)
        .padding(.trailing, 8)
    }

    private func valuePill(_ v: Double) -> some View {
        Text(Fmt.usd(v))
            .font(.intern(12, .semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 8).padding(.vertical, 3)
            .background(Theme.blue, in: Capsule())
    }
}
