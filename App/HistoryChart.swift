import SwiftUI

/// Lines over the last minutes, drawn in one go. Swift Charts builds a view for every point, which took
/// most of the dashboard's CPU time; it is only used for the fan curve, which hardly ever changes.
struct HistoryChart: View {
    struct Series {
        let color: Color
        let values: [Double]
        var isFilled = false
    }

    let dates: [Date]
    let series: [Series]
    let range: ClosedRange<Double>
    /// The values that get a grid line and a label.
    let marks: [Double]
    var unit = ""
    /// A dotted line across, for a limit.
    var limit: Double?
    let height: CGFloat

    var body: some View {
        Canvas { context, size in
            let plot = CGRect(x: 0, y: 6, width: size.width - 44, height: size.height - 26)
            func y(_ value: Double) -> CGFloat {
                let part = (value - range.lowerBound) / (range.upperBound - range.lowerBound)
                return plot.maxY - min(max(part, 0), 1) * plot.height
            }
            func across(_ value: Double) -> Path {
                Path { $0.move(to: CGPoint(x: plot.minX, y: y(value))); $0.addLine(to: CGPoint(x: plot.maxX, y: y(value))) }
            }

            for mark in marks where range.contains(mark) {
                context.stroke(across(mark), with: .color(.primary.opacity(0.08)), lineWidth: 1)
                context.draw(label("\(Int(mark))\(unit)"), at: CGPoint(x: size.width, y: y(mark)), anchor: .trailing)
            }
            if let limit {
                context.stroke(across(limit), with: .color(.secondary), style: StrokeStyle(lineWidth: 1, lineCap: .round, dash: [1, 4]))
            }

            guard let first = dates.first, let last = dates.last, last > first else { return }
            let span = last.timeIntervalSince(first)
            let format: Date.FormatStyle = span < 180 ? .dateTime.hour().minute().second() : .dateTime.hour().minute()
            for part in [0.12, 0.37, 0.62, 0.87] {
                context.draw(label(first.addingTimeInterval(span * part).formatted(format)),
                             at: CGPoint(x: plot.width * part, y: size.height), anchor: .bottom)
            }

            let xs = dates.map { plot.width * $0.timeIntervalSince(first) / span }
            for line in series where line.values.count == xs.count {
                let points = zip(xs, line.values).map { CGPoint(x: $0, y: y($1)) }
                let path = smooth(points)
                if line.isFilled {
                    var area = path
                    area.addLine(to: CGPoint(x: points[points.count - 1].x, y: plot.maxY))
                    area.addLine(to: CGPoint(x: points[0].x, y: plot.maxY))
                    context.fill(area, with: .linearGradient(Gradient(colors: [line.color.opacity(0.35), line.color.opacity(0)]),
                                                             startPoint: CGPoint(x: 0, y: plot.minY), endPoint: CGPoint(x: 0, y: plot.maxY)))
                }
                context.stroke(path, with: .color(line.color), style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
            }
        }
        .frame(height: height)
        .accessibilityHidden(true) // the current values stand above the chart
    }

    private func label(_ text: String) -> Text {
        Text(verbatim: text).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
    }

    /// Curves through the middle of each piece, so the line never overshoots its points.
    private func smooth(_ points: [CGPoint]) -> Path {
        Path { path in
            path.move(to: points[0])
            for (a, b) in zip(points, points.dropFirst()) {
                let middle = CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2)
                path.addQuadCurve(to: middle, control: a)
            }
            path.addLine(to: points[points.count - 1])
        }
    }
}
