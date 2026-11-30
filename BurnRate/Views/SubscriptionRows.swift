import SwiftUI

struct SubscriptionRows: View {
    struct Drag {
        let id: String
        let direction: PanelRowGesture.Direction
        let scrollStart: CGFloat
        var translation: CGSize
    }

    private struct ScrollEdges: Equatable {
        var offset: CGFloat = 0
        var bottom = false
    }

    let store: AppStore
    let items: [Subscription]
    let location: PanelLocation
    let currency: String
    let rates: [String: Double]
    let dueSoon: Int
    let onEdit: (Subscription) -> Void
    let onTopups: (Subscription) -> Void

    @AppStorage("sort_by") private var sort = SortOrder.nextBilling
    @State private var swipeID: String?
    @State private var drag: Drag?
    @State private var edges = ScrollEdges()
    @State private var error: String?

    private var active: Bool { location == .active }

    private var sorted: [Subscription] {
        let mode = active ? sort : location == .prepaid ? .manual : .nextBilling
        return items.sorted { a, b in
            if a.isPinned != b.isPinned { return a.isPinned }
            switch mode {
            case .manual: return a.sortOrder < b.sortOrder
            case .nextBilling: return a.nextBilling < b.nextBilling
            case .amount:
                return Currency.convert(Billing.monthly(a.amount, a.cycle), from: a.currency, rates: rates) >
                    Currency.convert(Billing.monthly(b.amount, b.cycle), from: b.currency, rates: rates)
            }
        }
    }

    var body: some View {
        let sorted = sorted
        let projected = projectedOrder(sorted)

        VStack(spacing: 0) {
            if items.isEmpty {
                empty
            } else {
                if active {
                    HStack {
                        if dueSoon > 0 {
                            Text("list.dueSoon \(dueSoon)").foregroundStyle(PanelStyle.accent.opacity(0.7))
                                .fontWeight(.medium)
                        }
                        Spacer()
                        Button {
                            sort = switch sort {
                            case .manual: .nextBilling
                            case .nextBilling: .amount
                            case .amount: .manual
                            }
                        } label: {
                            Text(sort.label).tracking(0.25).foregroundStyle(PanelStyle.muted)
                                .padding(.horizontal, 6).frame(height: 28)
                        }
                        .buttonStyle(PanelButtonStyle())
                    }
                    .font(.system(size: 11))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 2)
                }

                PanelScroll {
                    LazyVStack(spacing: 0) {
                        ForEach(Array(sorted.enumerated()), id: \.element.id) { index, item in
                            row(item, index: index, order: sorted, projected: projected)
                        }
                    }
                    .scrollTargetLayout()
                    .padding(.horizontal, 6)
                    .padding(.bottom, 8)
                }
                .coordinateSpace(.named("subscriptionRows"))
                .scrollTargetBehavior(.viewAligned(limitBehavior: .alwaysByOne))
                .scrollIndicators(.hidden)
                .frame(height: CGFloat(min(7, items.count) * 44 + 8))
                .onScrollGeometryChange(for: ScrollEdges.self) { geometry in
                    let offset = max(0, geometry.contentOffset.y + geometry.contentInsets.top)
                    return ScrollEdges(offset: offset, bottom: geometry.contentSize.height - geometry.containerSize.height - offset > 1)
                } action: { previous, current in
                    edges = current
                    if previous.offset != current.offset { swipeID = nil }
                }
                .overlay(alignment: .top) {
                    if edges.offset > 1 {
                        LinearGradient(colors: [.white, .white.opacity(0)], startPoint: .top, endPoint: .bottom)
                            .frame(height: 20).allowsHitTesting(false)
                    }
                }
                .overlay(alignment: .bottom) {
                    if edges.bottom {
                        LinearGradient(colors: [.white.opacity(0), .white], startPoint: .top, endPoint: .bottom)
                            .frame(height: 20).allowsHitTesting(false)
                    }
                }
            }
        }
        .alert("app.unavailable", isPresented: Binding(
            get: { error != nil }, set: { if !$0 { error = nil } }
        )) { Button("app.ok", role: .cancel) {} } message: { Text(error ?? "") }
    }

    private var empty: some View {
        let title: LocalizedStringResource = active ? "list.empty" :
            location == .archived ? "list.emptyArchived" : "list.emptyPrepaid"
        let hint: LocalizedStringResource = active ? "list.emptyHint" :
            location == .archived ? "list.emptyArchivedHint" : "list.emptyPrepaidHint"
        return VStack(spacing: 4) {
            if active {
                PanelGlyph(symbol: "macwindow.badge.plus", size: 36)
                    .frame(width: 36, height: 36)
                    .foregroundStyle(PanelStyle.primary.opacity(0.25)).padding(.bottom, 8)
            }
            Text(title).font(.system(size: 12)).foregroundStyle(PanelStyle.tertiary)
            Text(hint).font(.system(size: 11)).foregroundStyle(PanelStyle.muted)
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 24)
        .padding(.top, 20)
        .padding(.bottom, 24)
    }

    private func row(_ item: Subscription, index: Int, order: [Subscription], projected: [Subscription]) -> some View {
        let currentDrag = drag?.id == item.id ? drag : nil
        let reordering = currentDrag?.direction == .reorder
        let open = swipeID == item.id
        let x = currentDrag?.direction == .swipe
            ? PanelRowGesture.swipeOffset(currentDrag!.translation.width, open: open)
            : open ? -PanelRowGesture.reveal : 0
        let newIndex = projected.firstIndex { $0.id == item.id } ?? index
        let y = reordering ? currentDrag!.translation.height + edges.offset - currentDrag!.scrollStart
            : CGFloat(newIndex - index) * 44

        return ZStack(alignment: .trailing) {
            Button {
                withAnimation(.easeOut(duration: 0.24)) {
                    swipeID = nil
                    perform { try store.delete(item) }
                }
            } label: {
                PanelGlyph(symbol: "trash", size: 17)
                    .frame(width: PanelRowGesture.reveal, height: 44)
                    .foregroundStyle(PanelStyle.danger)
            }
            .buttonStyle(.plain)
            .opacity(min(abs(x) / PanelRowGesture.reveal, 1))
            .allowsHitTesting(x < -2)
            .accessibilityHidden(x >= -2)
            .accessibilityLabel(Text("form.delete"))

            SubscriptionLine(item: item, today: store.today, dragging: reordering, onTap: {
                if drag == nil {
                    if open { withAnimation(PanelStyle.ease) { swipeID = nil } }
                    else { onEdit(item) }
                }
            }, onTopups: { onTopups(item) })
                .contextMenu {
                    Button("form.edit") { onEdit(item) }
                    Button(item.isPinned ? "list.unpin" : "list.pin") { perform { try store.togglePin(item) } }
                    if item.billingType == .prepaid {
                        Button("form.viewHistory") { onTopups(item) }
                    }
                    Button("form.delete", role: .destructive) { withAnimation(PanelStyle.ease) { swipeID = item.id } }
                }
                .gesture(DragGesture(minimumDistance: 6, coordinateSpace: .named("subscriptionRows"))
                    .onChanged { value in
                        if drag == nil {
                            guard let direction = PanelRowGesture.direction(value.translation, canReorder: active),
                                  direction != .ignored else { return }
                            if swipeID != item.id || direction == .reorder { swipeID = nil }
                            drag = Drag(id: item.id, direction: direction, scrollStart: edges.offset, translation: value.translation)
                        }
                        if drag?.id == item.id { drag?.translation = value.translation }
                    }
                    .onEnded { _ in
                        guard let drag, drag.id == item.id else { return }
                        let moved = projectedOrder(order)
                        withAnimation(PanelStyle.ease) {
                            self.drag = nil
                            if drag.direction == .swipe {
                                swipeID = PanelRowGesture.opens(at: PanelRowGesture.swipeOffset(drag.translation.width, open: open))
                                    ? item.id : nil
                            } else if moved.map(\.id) != order.map(\.id) {
                                perform {
                                    try store.reorder(moved)
                                    sort = .manual
                                }
                            }
                        }
                    })
                .offset(x: x)
        }
        .frame(height: 44)
        .offset(y: y)
        .zIndex(reordering ? 1 : 0)
        .animation(reordering ? nil : PanelStyle.ease, value: newIndex)
        .transition(.offset(x: -30).combined(with: .opacity))
    }

    private func projectedOrder(_ order: [Subscription]) -> [Subscription] {
        guard let drag, drag.direction == .reorder, let index = order.firstIndex(where: { $0.id == drag.id }) else {
            return order
        }
        let item = order[index]
        let translation = drag.translation.height + edges.offset - drag.scrollStart
        let target = PanelRowGesture.target(start: index, translation: translation, count: order.count)
        let pinnedCount = order.prefix(while: \.isPinned).count
        let constrained = item.isPinned ? min(target, pinnedCount - 1) : max(target, pinnedCount)
        var next = order
        next.remove(at: index)
        next.insert(item, at: constrained)
        return next
    }

    private func perform(_ action: () throws -> Void) {
        do { try action() } catch { self.error = error.localizedDescription }
    }
}

private struct SubscriptionLine: View {
    let item: Subscription
    let today: Date
    let dragging: Bool
    let onTap: () -> Void
    let onTopups: () -> Void
    @Environment(\.locale) private var locale
    @State private var hovering = false
    @State private var amountHover = false

    var body: some View {
        let prepaid = item.billingType == .prepaid

        HStack(spacing: 0) {
            Button(action: onTap) {
                HStack(spacing: 10) {
                    ServiceIcon(key: item.iconKey, name: item.name, size: 28, imageData: item.iconImage)
                    VStack(alignment: .leading, spacing: 1) {
                        HStack(spacing: 6) {
                            if item.isPinned {
                                Image(systemName: "pin.fill")
                                    .font(.system(size: 8)).foregroundStyle(PanelStyle.accent)
                            }
                            Text(item.name).fontWeight(.medium).lineLimit(1)
                            if let tier = item.tier {
                                TierPill(name: tier, size: 9)
                            }
                        }
                        if let payment = item.paymentChannel {
                            Text(DisplayFormat.payment(payment, locale: locale))
                                .font(.system(size: 11)).foregroundStyle(PanelStyle.muted).lineLimit(1)
                        }
                    }
                    Spacer(minLength: 10)
                    if !prepaid {
                        let days = Billing.daysUntil(item.nextBillingDate, now: today)
                        let expired = item.isExpired(on: today)
                        VStack(alignment: .trailing, spacing: 1) {
                            PanelMoney(amount: item.amount, currency: item.currency).fontWeight(.semibold)
                            let date = DisplayFormat.billingDate(item.nextBillingDate, relativeTo: today, locale: locale)
                            let countdown = expired ? DisplayFormat.localized("time.expired", locale: locale)
                                : DisplayFormat.countdown(days, locale: locale)
                            Text("\(countdown) · \(date)")
                                .font(.system(size: 11))
                                .foregroundStyle(expired ? PanelStyle.muted :
                                    days < 0 ? PanelStyle.danger : days <= 7 ? PanelStyle.accent : PanelStyle.muted)
                        }
                        .fixedSize()
                    }
                }
                .frame(maxWidth: .infinity, minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(item.name)

            if prepaid {
                Button(action: onTopups) {
                    ZStack(alignment: .trailing) {
                        PanelMoney(amount: item.topups.reduce(0) { $0 + $1.amount }, currency: item.currency)
                            .fontWeight(.semibold).opacity(amountHover ? 0 : 1)
                        HStack(spacing: 2) {
                            Text("form.viewHistory")
                            Image(systemName: "chevron.right").font(.system(size: 8, weight: .semibold))
                        }
                        .font(.system(size: 11)).foregroundStyle(PanelStyle.tertiary).opacity(amountHover ? 1 : 0)
                    }
                    .frame(minHeight: 28)
                    .contentShape(Rectangle())
                }
                .fixedSize()
                .buttonStyle(.plain)
                .accessibilityLabel(Text("form.viewHistory"))
                .onHover { amountHover = $0 }
            }
        }
        .frame(height: 44)
        .padding(.horizontal, 8)
        .background(dragging ? .white : hovering ? PanelStyle.field :
            item.isPinned ? PanelStyle.accent.opacity(0.04) : .white, in: .rect(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12)
            .strokeBorder(dragging ? PanelStyle.border : hovering ? PanelStyle.divider : .clear)
            .allowsHitTesting(false))
        .onHover { hovering = $0 }
        .scaleEffect(dragging ? 0.985 : 1)
        .shadow(color: .black.opacity(dragging ? 0.14 : 0), radius: 12, y: 7)
        .animation(.easeOut(duration: 0.15), value: hovering)
        .animation(.easeOut(duration: 0.15), value: amountHover)
    }
}

struct TierPill: View {
    let name: String
    let size: CGFloat

    var body: some View {
        Text(name.uppercased()).font(.system(size: size, weight: .medium)).tracking(0.4)
            .foregroundStyle(PanelStyle.accent)
            .padding(.horizontal, size == 9 ? 4 : 6)
            .padding(.vertical, size == 9 ? 1 : 2)
            .background(PanelStyle.accent.opacity(0.13), in: Capsule())
            .fixedSize()
    }
}
