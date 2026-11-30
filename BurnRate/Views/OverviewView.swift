import SwiftUI

struct PanelMoney: View {
    let amount: Double
    let currency: String
    @Environment(\.locale) private var locale

    var body: some View {
        Text(DisplayFormat.money(amount, currency, locale: locale))
    }
}

struct OverviewView: View {
    let overview: Overview
    let currency: String
    let ratesLoading: Bool
    @Environment(\.renderPanelSnapshot) private var snapshot
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var grown = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .firstTextBaseline, spacing: 2) {
                    MonthlyFigure(amount: overview.monthly, currency: currency, pulsing: ratesLoading)
                        .font(.system(size: 24, weight: .bold)).tracking(-0.6)
                        .frame(height: 24)
                    Text("/\(Text("overview.monthly"))").font(.system(size: 11, weight: .medium))
                        .foregroundStyle(PanelStyle.muted)
                }
                HStack(alignment: .firstTextBaseline, spacing: 0) {
                    PanelMoney(amount: overview.daily, currency: currency)
                    Text("overview.daily").foregroundStyle(PanelStyle.muted)
                    dot
                    PanelMoney(amount: overview.spent + overview.topups, currency: currency)
                    Text("overview.cumulative").foregroundStyle(PanelStyle.muted).padding(.leading, 2)
                    dot
                    Text(overview.active.count.formatted(.number))
                    Text("overview.subscriptions").foregroundStyle(PanelStyle.muted).padding(.leading, 2)
                    if !overview.prepaid.isEmpty {
                        dot
                        Text(overview.prepaid.count.formatted(.number))
                        Text("overview.prepaid").foregroundStyle(PanelStyle.muted).padding(.leading, 2)
                    }
                }
                .font(.system(size: 11))
                .foregroundStyle(PanelStyle.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .frame(height: 14)
            }
            .padding(.horizontal, 12)
            .padding(.top, 2)
            .padding(.bottom, 6)

            if !overview.categories.isEmpty {
                categoryBar
            }
        }
        .onAppear {
            withAnimation(reduceMotion ? nil : .timingCurve(0.22, 1, 0.36, 1, duration: 0.6)) {
                grown = true
            }
        }
    }

    private var dot: some View {
        Text("·").foregroundStyle(PanelStyle.muted).padding(.horizontal, 4)
    }

    private var categoryBar: some View {
        let categories = overview.categories
        let total = categories.reduce(0) { $0 + $1.amount }
        return VStack(alignment: .leading, spacing: 4) {
            GeometryReader { proxy in
                let available = proxy.size.width - CGFloat(categories.count - 1) * 1.5
                HStack(spacing: 1.5) {
                    ForEach(categories, id: \.category) { category in
                        Capsule().fill(category.category.panelColor.opacity(0.8))
                            .frame(width: grown || reduceMotion || snapshot ? max(3, available * category.amount / total) : 0)
                    }
                }
                .clipShape(Capsule())
            }
            .frame(height: 4)
            CategoryLegend {
                ForEach(categories, id: \.category) { category in
                    HStack(spacing: 2) {
                        Circle().fill(category.category.panelColor).frame(width: 4, height: 4)
                        Text(category.category.label).font(.system(size: 11)).foregroundStyle(PanelStyle.muted)
                    }
                    .frame(height: 16.5)
                    .fixedSize()
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.top, 4)
        .padding(.bottom, 6)
    }
}

private struct MonthlyFigure: View {
    let amount: Double
    let currency: String
    let pulsing: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.renderPanelSnapshot) private var snapshot
    @State private var started: Date?

    var body: some View {
        if snapshot || reduceMotion { PanelMoney(amount: amount, currency: currency) }
        else {
            TimelineView(.animation(minimumInterval: 1.0 / 60, paused: started == nil && !pulsing)) { timeline in
                let progress = started.map { min(1, max(0, timeline.date.timeIntervalSince($0) / 0.6)) } ?? 1
                let pulse = 0.75 + 0.25 * cos(.pi * timeline.date.timeIntervalSinceReferenceDate)
                PanelMoney(amount: amount * (1 - pow(1 - progress, 3)), currency: currency)
                    .opacity(pulsing ? pulse : 1)
            }
            .task {
                started = .now
                try? await Task.sleep(for: .milliseconds(600))
                started = nil
            }
        }
    }
}

private struct CategoryLegend: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? PanelStyle.width - 24
        let frames = positions(for: width, subviews: subviews)
        return CGSize(width: width, height: frames.last?.maxY ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (view, frame) in zip(subviews, positions(for: bounds.width, subviews: subviews)) {
            view.place(at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY),
                       anchor: .topLeading, proposal: ProposedViewSize(frame.size))
        }
    }

    private func positions(for width: CGFloat, subviews: Subviews) -> [CGRect] {
        var x: CGFloat = 0
        var y: CGFloat = 0
        return subviews.map { view in
            let size = view.sizeThatFits(.unspecified)
            if x > 0, x + size.width > width {
                x = 0
                y += size.height
            }
            let frame = CGRect(origin: CGPoint(x: x, y: y), size: size)
            x += size.width + 10
            return frame
        }
    }
}

private extension ServiceCategory {
    var panelColor: Color {
        switch self {
        case .ai: Color(red: 232/255, green: 168/255, blue: 56/255)
        case .dev: Color(red: 91/255, green: 141/255, blue: 239/255)
        case .cloud: Color(red: 77/255, green: 212/255, blue: 172/255)
        case .domain: Color(red: 245/255, green: 158/255, blue: 11/255)
        case .productivity: Color(red: 139/255, green: 124/255, blue: 246/255)
        case .design: Color(red: 236/255, green: 108/255, blue: 156/255)
        case .entertainment: Color(red: 74/255, green: 222/255, blue: 128/255)
        case .storage: Color(red: 34/255, green: 211/255, blue: 238/255)
        case .communication: Color(red: 167/255, green: 139/255, blue: 250/255)
        case .other: Color(red: 107/255, green: 114/255, blue: 128/255)
        }
    }
}
