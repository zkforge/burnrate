import Foundation

enum DisplayFormat {
    static func localized(_ key: String.LocalizationValue, locale: Locale? = nil) -> String {
        guard let locale else { return String(localized: key) }
        let language = locale.identifier.hasPrefix("zh") ? "zh-Hans" : "en"
        let bundle = Bundle.main.url(forResource: language, withExtension: "lproj")
            .flatMap(Bundle.init(url:)) ?? .main
        return String(localized: key, bundle: bundle, locale: locale)
    }

    static func money(_ amount: Double, _ currency: String, locale: Locale = .current) -> String {
        let formatted = amount.formatted(.currency(code: currency).presentation(.narrow)
            .precision(.fractionLength(amount.rounded(.towardZero) == amount ? 0 : 2)).locale(locale))
        return formatted.replacingOccurrences(of: #"[A-Z]{1,3}(?=\p{Sc})"#, with: "", options: .regularExpression)
    }

    static func menuMoney(_ amount: Double, _ currency: String, locale: Locale = .current) -> String {
        money(amount < 10 ? amount : amount.rounded(), currency, locale: locale)
    }

    static func countdown(_ days: Int, locale: Locale? = nil) -> String {
        switch days {
        case ..<0: localized("time.overdue", locale: locale)
        case 0: localized("time.today", locale: locale)
        case 1: localized("time.tomorrow", locale: locale)
        case 2..<14: localized("time.days \(days)", locale: locale)
        case 14..<60: localized("time.weeks \(days / 7)", locale: locale)
        default: localized("time.months \(days / 30)", locale: locale)
        }
    }

    static func billingDate(_ date: Date, relativeTo today: Date, locale: Locale = .current) -> String {
        let format = Date.FormatStyle().month(.abbreviated).day().locale(locale)
        let currentYear = Billing.calendar.isDate(date, equalTo: today, toGranularity: .year)
        return date.formatted(currentYear ? format : format.year())
    }

    static let currencies = ["CNY", "USD", "EUR", "GBP", "JPY", "CAD", "AUD", "KRW", "HKD"]

    static func currencyName(_ code: String, locale: Locale = .current) -> String {
        locale.localizedString(forCurrencyCode: code).map { "\(code) · \($0)" } ?? code
    }

    static let paymentMethods = ["", "Alipay", "WeChat Pay", "Visa", "Mastercard", "PayPal", "Apple Pay", "Google Pay", "Amex", "UnionPay"]
    static let cardMethods = ["Visa", "Mastercard", "Amex", "UnionPay"]

    static func payment(_ channel: String, locale: Locale? = nil) -> String {
        let parts = channel.components(separatedBy: " ····")
        let method = switch parts[0] {
        case "": localized("form.paymentNone", locale: locale)
        case "Alipay": localized("payment.alipay", locale: locale)
        case "WeChat Pay": localized("payment.wechat", locale: locale)
        case "UnionPay": localized("payment.unionpay", locale: locale)
        default: parts[0]
        }
        return ([method] + parts.dropFirst()).joined(separator: " ····")
    }
}
