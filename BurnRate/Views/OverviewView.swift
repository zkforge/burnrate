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
    let burn: Bool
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
        .opacity(burn ? 0 : 1)
        .accessibilityHidden(burn)
        .overlay {
            if burn {
                BurnCounter(daily: overview.daily, currency: currency)
                    .transition(.scale(scale: 0.97).combined(with: .opacity))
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

private struct BurnCounter: View {
    let daily: Double
    let currency: String
    @Environment(\.locale) private var locale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: reduceMotion)) { timeline in
            let date = timeline.date
            let progress = Billing.dayProgress(at: date)
            let digits = daily >= 1 ? min(12, Int(log10(daily)) + 1) : 1
            VStack(alignment: .leading, spacing: 1) {
                Spacer(minLength: 0)
                if daily > 0 {
                    Text("burn.todayLabel").font(.system(size: 11)).foregroundStyle(PanelStyle.muted)
                }
                HStack {
                    HStack(spacing: 0) {
                        let places = currency == "JPY" || currency == "KRW" ? 0 : 2
                        let symbol = DisplayFormat.money(0, currency, locale: locale).filter { !$0.isNumber }
                        Text(symbol).padding(.trailing, 2)
                        ForEach(0..<(digits + places), id: \.self) { index in
                            let place = digits - index - 1
                            if place == -1 {
                                Text(locale.decimalSeparator ?? ".")
                            } else if place >= 0, place < digits - 1, (place + 1).isMultiple(of: 3) {
                                Text(locale.groupingSeparator ?? ",")
                            }
                            let shifted = daily * progress / pow(10, Double(place))
                            let raw = shifted.truncatingRemainder(dividingBy: 10)
                            let position = index == digits + places - 1 ? raw : floor(raw)
                            VStack(spacing: 0) {
                                ForEach(0...10, id: \.self) { digit in
                                    Text(String(digit % 10)).frame(height: 46)
                                }
                            }
                            .offset(y: -46 * position)
                            .frame(height: 46, alignment: .top)
                            .clipped()
                            .opacity(place > 0 && shifted < 1 ? 0.32 : 1)
                        }
                    }
                    .font(.system(size: 36, weight: .bold)).monospacedDigit()
                    .minimumScaleFactor(0.55)
                    .shadow(color: PanelStyle.amber.opacity(0.12), radius: 12)
                    Spacer(minLength: 5)
                    if daily > 0 {
                        ZStack {
                            Circle().stroke(PanelStyle.divider, lineWidth: 3.5)
                            Circle().trim(from: 0, to: progress)
                                .stroke(PanelStyle.accent.opacity(0.7), style: StrokeStyle(lineWidth: 3.5, lineCap: .round))
                                .rotationEffect(.degrees(-90))
                            Text(progress.formatted(.percent.precision(.fractionLength(2)).locale(locale)))
                                .font(.system(size: 11)).monospacedDigit().foregroundStyle(PanelStyle.tertiary)
                        }
                        .frame(width: 52, height: 52)
                        .padding(.trailing, 2)
                    }
                }
                Spacer(minLength: 0)
                if daily > 0 {
                    let time = Billing.calendar.dateComponents([.hour, .minute, .second], from: date)
                    HStack(spacing: 5) {
                        Text(Billing.day(date).replacingOccurrences(of: "-", with: "/") + " " +
                             String(format: "%02d:%02d:%02d", time.hour!, time.minute!, time.second!))
                            .monospacedDigit().foregroundStyle(PanelStyle.tertiary)
                        Text("·")
                        Text("burn.ofDaily \(DisplayFormat.money(daily, currency, locale: locale))")
                    }
                } else {
                    Text("burn.paused")
                }
            }
            .font(.system(size: 11))
            .foregroundStyle(PanelStyle.muted)
            .padding(.horizontal, 12)
            .padding(.bottom, 6)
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
