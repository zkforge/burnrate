import SwiftUI
import UniformTypeIdentifiers

struct SubscriptionEditor: View {
    private enum Screen { case services, details, topups }

    private struct Draft {
        var name = ""
        var iconKey: String?
        var iconImage: Data?
        var categoryOverride: ServiceCategory?
        var billingType = BillingType.recurring
        var amount = ""
        var currency = "USD"
        var cycle = BillingCycle.monthly
        var tier: String?
        var nextBilling = Date.now
        var startDate = Date.now
        var autoRenew = true
        var spent = ""
        var paymentMethod = ""
        var lastFour = ""
        var account = ""
        var notes = ""
    }

    let store: AppStore
    let subscriptionID: String?
    let startsAtTopups: Bool
    let onBack: () -> Void

    @Environment(\.locale) private var locale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var screen: Screen
    @State private var goingBack = false
    @State private var draft: Draft
    @State private var showDelete = false
    @State private var hoveredEntry: String?
    @State private var deleteEntry: String?
    @State private var topupAmount = ""
    @State private var initialTopup = ""
    @State private var amountInvalid = false
    @State private var nameInvalid = false
    @State private var errorCount = 0
    @State private var errorMessage: LocalizedStringResource?
    @State private var showImageImporter = false
    @State private var popup: EditorPopup?
    @State private var popupHeight: CGFloat = 190
    @State private var iconHover = false

    init(store: AppStore, subscriptionID: String? = nil, startsAtTopups: Bool = false, onBack: @escaping () -> Void) {
        self.store = store
        self.subscriptionID = subscriptionID
        self.startsAtTopups = startsAtTopups
        self.onBack = onBack

        let item = store.subscriptions.first { $0.id == subscriptionID }
        var draft = Draft(nextBilling: store.today, startDate: store.today)
        if let item {
            draft.name = item.name
            draft.iconKey = item.iconKey
            draft.iconImage = item.iconImage
            draft.categoryOverride = item.categoryOverride
            draft.billingType = item.billingType
            draft.amount = Self.input(item.amount)
            draft.currency = item.currency
            draft.cycle = item.cycle
            draft.tier = item.tier
            draft.nextBilling = item.nextBillingDate
            draft.startDate = item.startBillingDate
            draft.autoRenew = item.autoRenew
            draft.spent = Self.input(item.totalSpentOverride ?? (item.totalSpent * 100).rounded() / 100)
            let channel = (item.paymentChannel ?? "").components(separatedBy: " ····")
            draft.paymentMethod = channel[0]
            draft.lastFour = channel.dropFirst().first ?? ""
            draft.account = item.account ?? ""
            draft.notes = item.notes ?? ""
        }
        _draft = State(initialValue: draft)
        _screen = State(initialValue: item == nil ? .services : startsAtTopups ? .topups : .details)
    }

    private var item: Subscription? { store.subscriptions.first { $0.id == subscriptionID } }

    private var topups: [Topup] { (item?.topups ?? []).sorted { $0.createdAt > $1.createdAt } }

    var body: some View {
        let title: LocalizedStringResource = switch screen {
        case .services: "form.add"
        case .details:
            subscriptionID == nil ? "form.add" : draft.billingType == .prepaid ? "form.editPrepaid" : "form.edit"
        case .topups: "form.topupSection"
        }

        VStack(spacing: 0) {
            PanelHeader(title: title, backTitle: screen == .topups ? "settings.back" : "form.cancel") {
                if screen == .topups && !startsAtTopups { changeScreen(.details, back: true) }
                else { onBack() }
            }
            Group {
                switch screen {
                case .services:
                    PresetSearch(favorites: store.favorites, select: choosePreset, cancel: onBack) { name in
                        attempt { try store.toggleFavorite(name) }
                    }
                case .details:
                    details
                case .topups:
                    topupHistory
                }
            }
            .id(screen)
            .transition(PanelStyle.slide(back: goingBack))
        }
        .frame(maxHeight: .infinity)
        .overlayPreferenceValue(EditorPopupAnchors.self) { anchors in
            if let popup, let anchor = anchors[popup] {
                GeometryReader { geometry in
                    let field = geometry[anchor]
                    let width: CGFloat = popup == .icon ? 220 : 196
                    let x = popup == .icon ? field.minX : field.maxX - width
                    let y = field.maxY + 6 + popupHeight <= geometry.size.height
                        ? field.maxY + 6 : max(4, field.minY - popupHeight - 6)

                    Color.clear.contentShape(Rectangle()).onTapGesture { self.popup = nil }
                    Group {
                        if popup == .icon {
                            IconPicker(choose: { emoji in
                                draft.iconImage = nil
                                draft.iconKey = "emoji:" + emoji
                                self.popup = nil
                            }, importImage: {
                                self.popup = nil
                                showImageImporter = true
                            }, reset: draft.iconImage != nil || draft.iconKey?.hasPrefix("emoji:") == true ? {
                                draft.iconImage = nil
                                if draft.iconKey?.hasPrefix("emoji:") == true {
                                    draft.iconKey = ServicePreset.matching(name: draft.name, iconKey: nil)?.iconKey
                                }
                                self.popup = nil
                            } : nil)
                        } else {
                            BillingCalendar(selection: popup == .nextBilling ? draft.nextBilling : draft.startDate,
                                            today: store.today) { date in
                                if popup == .nextBilling { draft.nextBilling = date }
                                else { draft.startDate = date }
                                let amount = PanelAmount.positive(draft.amount) ?? 0
                                let spent = Billing.billedTotal(amount, cycle: draft.cycle,
                                    start: draft.startDate, nextBilling: draft.nextBilling)
                                draft.spent = amount > 0 ? Self.input((spent * 100).rounded() / 100) : ""
                                self.popup = nil
                            }
                        }
                    }
                    .fixedSize()
                    .id(popup)
                    .onGeometryChange(for: CGFloat.self, of: { $0.size.height }) { popupHeight = $0 }
                    .offset(x: max(4, min(x, geometry.size.width - width - 4)), y: y)
                }
            }
        }
        .fileImporter(isPresented: $showImageImporter, allowedContentTypes: [.image]) { result in
            attempt(error: "form.iconImageError") {
                draft.iconImage = try ServiceIcon.importImage(from: result.get())
            }
        }
        .task(id: errorCount) {
            guard errorCount > 0 else { return }
            do {
                try await Task.sleep(for: .seconds(2))
                errorMessage = nil
            } catch { }
        }
    }

    private var details: some View {
        let preset = ServicePreset.matching(name: draft.name, iconKey: draft.iconKey)
        let tiers = preset?.tiers ?? []
        let recurring = draft.billingType == .recurring

        return VStack(spacing: 0) {
            PanelScroll {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 10) {
                        Button {
                            popupHeight = 190
                            popup = .icon
                        } label: {
                            ServiceIcon(key: draft.iconKey, name: draft.name.isEmpty ? "?" : draft.name, size: 36,
                                imageData: draft.iconImage)
                                .overlay {
                                    if iconHover {
                                        Image(systemName: "pencil").font(.system(size: 14, weight: .semibold))
                                            .foregroundStyle(.white).frame(width: 36, height: 36)
                                            .background(.black.opacity(0.45), in: .rect(cornerRadius: 11))
                                    }
                                }
                        }
                        .buttonStyle(.plain)
                        .onHover { iconHover = $0 }
                        .help(Text("form.editIcon"))
                        .accessibilityLabel(Text("form.editIcon"))
                        .anchorPreference(key: EditorPopupAnchors.self, value: .bounds) { [.icon: $0] }

                        PanelTextField(title: "form.name", text: $draft.name, invalid: nameInvalid)
                            .onChange(of: draft.name) { nameInvalid = false }
                        if recurring, let tier = draft.tier {
                            TierPill(name: tier, size: 11)
                        }
                    }

                    if recurring, let tier = tiers.first(where: { $0.name == draft.tier }) {
                        VStack(spacing: 6) {
                            PanelSegments(values: tiers.map(\.name), selection: Binding(
                                get: { draft.tier ?? tier.name }, set: { name in
                                    if let chosen = tiers.first(where: { $0.name == name }) {
                                        applyTier(chosen)
                                    }
                                }), compact: tiers.count >= 4 || tiers.contains { $0.name.count > 9 }) {
                                    Text($0)
                                }
                            HStack(spacing: 0) {
                                Text("form.selectTier").foregroundStyle(PanelStyle.tertiary)
                                Spacer()
                                PanelMoney(amount: tier.amount, currency: tier.currency).foregroundStyle(PanelStyle.secondary)
                                Text("/\(Text(tier.cycle.label))").foregroundStyle(PanelStyle.muted)
                            }
                            .font(.system(size: 11)).padding(.horizontal, 4)
                        }
                    }

                    VStack(spacing: 6) {
                        SectionLabel(title: "form.pricingSection")
                        FieldCard {
                            FieldRow(label: Text("form.category")) {
                                PanelSelect(title: "form.category", values: [nil] + ServiceCategory.allCases.map(Optional.some),
                                    selection: $draft.categoryOverride) { category in
                                    category.map { Text($0.label) }
                                        ?? Text("form.categoryAutomatic \(Text((preset?.category ?? .other).label))")
                                }
                            }
                            FieldRow(label: Text("form.billingType")) {
                                PanelSegments(values: BillingType.allCases, selection: $draft.billingType) {
                                    Text($0 == .recurring ? "form.billingRecurring" : "form.billingPrepaid")
                                }
                                .fixedSize(horizontal: true, vertical: false)
                            }
                            if recurring {
                                FieldRow(label: Text("form.amount"), invalid: amountInvalid) {
                                    amountField($draft.amount, placeholder: "0.00", fontSize: 15)
                                        .onChange(of: draft.amount) { amountInvalid = false }
                                }
                            }
                            FieldRow(label: Text("form.currency")) {
                                PanelCurrencySelect(title: "form.currency", currency: $draft.currency)
                            }
                            if recurring {
                                FieldRow(label: Text("form.cycle"), last: true) {
                                    PanelSelect(title: "form.cycle", values: BillingCycle.allCases, selection: $draft.cycle) {
                                        Text($0.label)
                                    }
                                }
                            } else if subscriptionID == nil {
                                FieldRow(label: Text("form.amount"), last: true) {
                                    amountField($initialTopup, placeholder: "0", fontSize: 13)
                                }
                            } else {
                                FieldRow(label: Text("form.topupTotal")) {
                                    PanelMoney(amount: topups.reduce(0) { $0 + $1.amount }, currency: draft.currency)
                                }
                                FieldRow(label: Text("form.someRecords \(topups.count)"), last: true) {
                                    Button { changeScreen(.topups) } label: {
                                        HStack(spacing: 2) {
                                            Text("form.viewHistory")
                                            Image(systemName: "chevron.right").font(.system(size: 8, weight: .semibold))
                                        }
                                        .foregroundStyle(PanelStyle.accent).font(.system(size: 12))
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                    }

                    if recurring {
                        VStack(spacing: 6) {
                            SectionLabel(title: "form.billingSection")
                            FieldCard {
                                FieldRow(label: Text("form.autoRenew")) {
                                    PanelSwitch(title: "form.autoRenew", isOn: $draft.autoRenew)
                                }
                                FieldRow(label: Text(draft.autoRenew ? "form.nextBilling" : "form.expiryDate")) {
                                    dateButton(draft.nextBilling, for: .nextBilling)
                                }
                                FieldRow(label: Text("form.startDate")) {
                                    dateButton(draft.startDate, for: .startDate)
                                }
                                FieldRow(label: Text("form.totalSpent"), last: true) {
                                    amountField($draft.spent, placeholder: "0", fontSize: 13)
                                }
                            }
                        }
                    }

                    let card = DisplayFormat.cardMethods.contains(draft.paymentMethod)
                    VStack(spacing: 6) {
                        SectionLabel(title: "form.paymentChannel")
                        FieldCard {
                            FieldRow(label: Text("form.paymentChannel"), last: !card) {
                                let methods = DisplayFormat.paymentMethods
                                PanelSelect(title: "form.paymentChannel",
                                    values: methods.contains(draft.paymentMethod) ? methods : methods + [draft.paymentMethod],
                                    selection: $draft.paymentMethod) {
                                        Text(DisplayFormat.payment($0, locale: locale))
                                    }
                                    .onChange(of: draft.paymentMethod) {
                                        if !DisplayFormat.cardMethods.contains(draft.paymentMethod) { draft.lastFour = "" }
                                    }
                            }
                            if card {
                                FieldRow(label: Text("form.cardLast4"), last: true) {
                                    PanelInput(title: "0000", text: $draft.lastFour, alignment: .trailing)
                                        .monospacedDigit().tracking(1).frame(width: 64)
                                        .accessibilityLabel(Text("form.cardLast4"))
                                        .onChange(of: draft.lastFour) {
                                            draft.lastFour = String(draft.lastFour.filter { "0123456789".contains($0) }.prefix(4))
                                        }
                                }
                            }
                        }
                    }

                    VStack(spacing: 6) {
                        SectionLabel(title: "form.accountSection")
                        FieldCard {
                            PanelInput(title: "form.account", text: $draft.account)
                                .frame(minHeight: 19.5)
                                .padding(.horizontal, 12).padding(.vertical, 7)
                        }
                    }

                    VStack(spacing: 6) {
                        SectionLabel(title: "form.notes")
                        PanelInput(title: "form.notesPlaceholder", text: $draft.notes, lines: 3)
                            .padding(.horizontal, 12).padding(.vertical, 8)
                            .background(PanelStyle.field, in: .rect(cornerRadius: 8))
                            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(PanelStyle.border).allowsHitTesting(false))
                    }
                }
                .padding(.horizontal, 12)
            }
            .scrollIndicators(.visible)

            VStack(spacing: 8) {
                if let errorMessage {
                    Text(errorMessage).font(.system(size: 12)).foregroundStyle(PanelStyle.danger)
                }
                HStack(spacing: 8) {
                    if showDelete, let item {
                        Button {
                            attempt {
                                try store.delete(item)
                                onBack()
                            }
                        } label: {
                            Text("form.deleteConfirm").frame(maxWidth: .infinity, minHeight: 33)
                                .foregroundStyle(PanelStyle.danger)
                        }
                        .buttonStyle(PanelButtonStyle(kind: .danger))
                        Button { showDelete = false } label: {
                            Text("form.cancel").frame(maxWidth: .infinity, minHeight: 33)
                                .foregroundStyle(PanelStyle.secondary)
                        }
                        .buttonStyle(PanelButtonStyle(kind: .secondary))
                    } else {
                        if item != nil {
                            Button { showDelete = true } label: {
                                Text("form.delete").padding(.horizontal, 12).frame(height: 33)
                                    .foregroundStyle(PanelStyle.tertiary)
                            }
                            .buttonStyle(PanelButtonStyle(kind: .secondary))
                        }
                        Button(action: save) {
                            Text("form.save").fontWeight(.semibold)
                                .frame(maxWidth: .infinity, minHeight: 33)
                        }
                        .buttonStyle(PanelButtonStyle(kind: .primary))
                    }
                }
            }
            .padding(.horizontal, 12).padding(.vertical, 10)
        }
    }

    private func amountField(_ text: Binding<String>, placeholder: String, fontSize: CGFloat) -> some View {
        PanelInput(title: LocalizedStringResource(String.LocalizationValue(placeholder)), text: text, alignment: .trailing)
            .font(.system(size: fontSize))
            .accessibilityLabel(Text("form.amount"))
            .onChange(of: text.wrappedValue) { old, proposed in
                if !PanelAmount.accepts(proposed) { text.wrappedValue = old }
            }
    }

    private func dateButton(_ date: Date, for field: EditorPopup) -> some View {
        Button {
            popupHeight = 185
            popup = field
        } label: {
            HStack(spacing: 6) {
                Text(Billing.day(date).replacingOccurrences(of: "-", with: "/"))
                    .foregroundStyle(PanelStyle.secondary)
                PanelGlyph(symbol: "calendar", size: 14).foregroundStyle(PanelStyle.muted)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .anchorPreference(key: EditorPopupAnchors.self, value: .bounds) { [field: $0] }
    }

    private var topupHistory: some View {
        let entries = topups
        let currency = draft.currency
        let calendar = Billing.calendar
        let month = entries.filter { calendar.isDate($0.createdAt, equalTo: store.today, toGranularity: .month) }
        let year = entries.filter { calendar.isDate($0.createdAt, equalTo: store.today, toGranularity: .year) }
        let monthly = DisplayFormat.money(month.reduce(0) { $0 + $1.amount }, currency, locale: locale)
        let yearly = DisplayFormat.money(year.reduce(0) { $0 + $1.amount }, currency, locale: locale)

        return VStack(spacing: 0) {
            HStack(spacing: 10) {
                ServiceIcon(key: draft.iconKey, name: draft.name, size: 36, imageData: draft.iconImage)
                VStack(alignment: .leading, spacing: 1) {
                    Text(draft.name).fontWeight(.medium).lineLimit(1)
                    Group {
                        if entries.isEmpty { Text("form.topupEmpty") }
                        else { Text("form.topupSummary \(entries.count) \(monthly) \(yearly)") }
                    }
                    .font(.system(size: 11)).foregroundStyle(PanelStyle.muted)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 12).padding(.bottom, 10)
            PanelDivider(strong: true).padding(.bottom, 8)

            PanelScroll {
                VStack(spacing: 12) {
                    HStack(spacing: 8) {
                        PanelTextField(title: "0.00", text: $topupAmount, fontSize: 15)
                            .onChange(of: topupAmount) { old, proposed in
                                if !PanelAmount.accepts(proposed) { topupAmount = old }
                            }
                        Button {
                            if let item, let amount = PanelAmount.positive(topupAmount) {
                                attempt {
                                    try store.addTopup(amount: amount, currency: currency, to: item)
                                    topupAmount = ""
                                }
                            }
                        } label: {
                            Text("form.addTopup").font(.system(size: 12, weight: .semibold))
                                .padding(.horizontal, 14).frame(height: 32)
                        }
                        .buttonStyle(PanelButtonStyle(kind: .primary))
                    }

                    if entries.isEmpty {
                        VStack(spacing: 8) {
                            PanelGlyph(symbol: "wallet.bifold", size: 32)
                                .frame(width: 32, height: 32).opacity(0.4)
                            Text("form.topupEmpty").font(.system(size: 12))
                        }
                        .foregroundStyle(PanelStyle.muted)
                        .padding(.top, 20).padding(.bottom, 16)
                    } else {
                        FieldCard {
                            ForEach(entries) { entry in
                                if entry.id != entries.first?.id { PanelDivider() }
                                entryRow(entry)
                            }
                        }
                    }
                    if let errorMessage { Text(errorMessage).font(.system(size: 12)).foregroundStyle(PanelStyle.danger) }
                }
                .padding(.horizontal, 12).padding(.bottom, 8)
            }

            if !entries.isEmpty {
                PanelDivider(strong: true)
                HStack {
                    Text("form.topupTotal").foregroundStyle(PanelStyle.tertiary)
                    Spacer()
                    PanelMoney(amount: entries.reduce(0) { $0 + $1.amount }, currency: currency).fontWeight(.semibold)
                }
                .font(.system(size: 12))
                .padding(.horizontal, 12).padding(.vertical, 10)
            }
        }
    }

    private func entryRow(_ entry: Topup) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text("+\(DisplayFormat.money(entry.amount, entry.currency, locale: locale))").fontWeight(.medium)
                Text(entry.createdAt.ISO8601Format().prefix(10).replacingOccurrences(of: "-", with: "/"))
                    .font(.system(size: 10)).foregroundStyle(PanelStyle.muted)
            }
            Spacer()
            if deleteEntry == entry.id {
                HStack(spacing: 6) {
                    Button("form.delete") {
                        attempt { try store.deleteTopup(entry) }
                        deleteEntry = nil
                    }
                    .foregroundStyle(PanelStyle.danger)
                    Text("|").foregroundStyle(PanelStyle.muted.opacity(0.5))
                    Button("form.cancel") { deleteEntry = nil }.foregroundStyle(PanelStyle.tertiary)
                }
                .font(.system(size: 11, weight: .medium))
                .buttonStyle(.plain)
            } else {
                Button { deleteEntry = entry.id } label: {
                    Image(systemName: "xmark").font(.system(size: 9, weight: .medium))
                        .foregroundStyle(PanelStyle.muted).frame(width: 20, height: 20)
                }
                .buttonStyle(PanelButtonStyle(radius: 10))
                .opacity(hoveredEntry == entry.id ? 1 : 0)
                .accessibilityLabel(Text("form.deleteTopup"))
            }
        }
        .contentShape(Rectangle())
        .padding(.horizontal, 12).padding(.vertical, 8)
        .onHover { hovering in
            if hovering { hoveredEntry = entry.id }
            else if hoveredEntry == entry.id {
                hoveredEntry = nil
                if deleteEntry == entry.id { deleteEntry = nil }
            }
        }
    }

    private func changeScreen(_ target: Screen, back: Bool = false) {
        withAnimation(reduceMotion ? nil : PanelStyle.ease) {
            goingBack = back
            screen = target
        }
    }

    private func choosePreset(_ preset: ServicePreset?, name: String) {
        if let preset {
            draft.name = preset.name
            draft.iconKey = preset.iconKey
            draft.billingType = preset.billingType
            if let tier = preset.tiers.first { applyTier(tier) }
            else {
                draft.amount = Self.input(preset.amount)
                draft.currency = preset.currency
                draft.cycle = preset.cycle
                draft.tier = nil
            }
        } else {
            draft.name = name
        }
        changeScreen(.details)
    }

    private func applyTier(_ tier: PriceTier) {
        draft.tier = tier.name
        draft.amount = Self.input(tier.amount)
        draft.currency = tier.currency
        draft.cycle = tier.cycle
    }

    private static func input(_ amount: Double) -> String {
        amount.formatted(.number.grouping(.never).precision(.significantDigits(1...17)).locale(Locale(identifier: "en_US")))
    }

    private func attempt(error message: LocalizedStringResource = "form.saveError", _ action: () throws -> Void) {
        do {
            try action()
            errorMessage = nil
        } catch {
            errorMessage = message
            errorCount += 1
        }
    }

    private func save() {
        let name = draft.name.trimmingCharacters(in: .whitespacesAndNewlines)
        let recurring = draft.billingType == .recurring
        let amount = recurring ? PanelAmount.positive(draft.amount) : 0
        nameInvalid = name.isEmpty
        amountInvalid = amount == nil
        guard !nameInvalid, let amount else { return }
        let existing = item
        if subscriptionID != nil, existing == nil { onBack(); return }

        let today = Billing.day(store.today)
        let item = existing ?? Subscription(
            name: name, sortOrder: (store.subscriptions.last?.sortOrder ?? 0) + 1, nextBilling: today, startDate: today
        )
        item.name = name
        item.iconKey = draft.iconKey
        item.iconImage = draft.iconImage
        item.categoryOverride = draft.categoryOverride
        item.billingType = draft.billingType
        item.amount = amount
        item.currency = draft.currency
        item.cycle = draft.cycle
        item.tier = recurring ? draft.tier : nil
        item.nextBilling = recurring ? Billing.day(draft.nextBilling) : today
        item.startDate = recurring ? Billing.day(draft.startDate) : today
        item.autoRenew = recurring && draft.autoRenew
        let billed = Billing.billedTotal(amount, cycle: draft.cycle, start: draft.startDate, nextBilling: draft.nextBilling)
        item.totalSpentOverride = recurring ? (draft.spent.isEmpty ? (billed * 100).rounded() / 100 : Double(draft.spent) ?? 0) : nil
        item.paymentChannel = draft.paymentMethod.isEmpty ? nil :
            draft.paymentMethod + (draft.lastFour.count == 4 ? " ····" + draft.lastFour : "")
        item.account = draft.account.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty
        item.notes = draft.notes.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty
        item.updatedAt = .now
        attempt {
            try store.saveSubscription(item, editing: existing != nil, initialTopup: recurring ? 0 : PanelAmount.positive(initialTopup) ?? 0)
            onBack()
        }
    }
}

private extension String {
    var nilIfEmpty: String? { isEmpty ? nil : self }
}
