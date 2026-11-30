import Foundation

struct PriceTier: Identifiable {
    let name: String
    let amount: Double
    var currency = "USD"
    var cycle = BillingCycle.monthly

    var id: String { name }
}

enum ServiceCategory: String, CaseIterable, Codable {
    case ai, dev, cloud, domain, productivity, design, entertainment, storage, communication, other

    var label: LocalizedStringResource {
        switch self {
        case .ai: "category.ai"
        case .dev: "category.dev"
        case .cloud: "category.cloud"
        case .domain: "category.domain"
        case .productivity: "category.productivity"
        case .design: "category.design"
        case .entertainment: "category.entertainment"
        case .storage: "category.storage"
        case .communication: "category.communication"
        case .other: "category.other"
        }
    }
}

struct ServicePreset: Identifiable {
    let name: String
    let iconKey: String
    let amount: Double
    var currency = "USD"
    var cycle = BillingCycle.monthly
    var billingType = BillingType.recurring
    let category: ServiceCategory
    var tiers: [PriceTier] = []

    var id: String { name }

    static func matching(name: String, iconKey: String?) -> Self? {
        all.first { $0.name == name || $0.iconKey == iconKey }
    }

    static func search(_ query: String, favorites: Set<String>) -> [Self] {
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
            .folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .current)
        let sorted = all.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        guard !text.isEmpty else { return sorted }
        return sorted.compactMap { preset -> (Self, Int)? in
            let name = preset.name.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .current)
            let category = String(localized: preset.category.label)
            if name.contains(text) { return (preset, name.hasPrefix(text) ? 0 : 1) }
            if preset.category.rawValue.contains(text) || category.localizedStandardContains(text) { return (preset, 2) }

            let words = name.split(whereSeparator: { !$0.isLetter && !$0.isNumber })
            let abbreviated = text.filter { !$0.isWhitespace }
            if abbreviated.count >= 2, let first = abbreviated.first, words.contains(where: { $0.first == first }) {
                var remaining = abbreviated[...]
                for character in name where character == remaining.first {
                    remaining.removeFirst()
                    if remaining.isEmpty { return (preset, 3 + name.count - abbreviated.count) }
                }
            }

            // Permit misspellings in service names, including adjacent swapped letters.
            let limit = min(3, Int(Double(text.count) * 0.4))
            guard limit > 0 else { return nil }
            let candidates = words.map(String.init) + [name, preset.category.rawValue]
            let matched = candidates.filter { abs($0.count - text.count) <= limit }
                .map { editDistance(Array(text), Array($0)) }.min()
            guard let matched, matched <= limit else { return nil }
            return (preset, 5 + matched)
        }.sorted { lhs, rhs in
            let left = favorites.contains(lhs.0.name)
            let right = favorites.contains(rhs.0.name)
            return left == right ? lhs.1 < rhs.1 : left
        }.map(\.0)
    }

    private static func editDistance(_ query: [Character], _ name: [Character]) -> Int {
        var rows = (0...query.count).map { index in [index] + Array(repeating: 0, count: name.count) }
        rows[0] = Array(0...name.count)
        for (x, letter) in query.enumerated() {
            for (y, other) in name.enumerated() {
                rows[x + 1][y + 1] = min(rows[x][y + 1] + 1, rows[x + 1][y] + 1, rows[x][y] + (letter == other ? 0 : 1))
                if x > 0, y > 0, query[x - 1] == other, name[y - 1] == letter {
                    rows[x + 1][y + 1] = min(rows[x + 1][y + 1], rows[x - 1][y - 1] + 1)
                }
            }
        }
        return rows[query.count][name.count]
    }

    static let all: [Self] = [
        .init(name: "ChatGPT", iconKey: "OpenAI", amount: 8, category: .ai, tiers: [
            .init(name: "Go", amount: 8),
            .init(name: "Plus", amount: 20),
            .init(name: "Pro 5x", amount: 100),
            .init(name: "Pro 20x", amount: 200),
        ]),
        .init(name: "Claude", iconKey: "Claude", amount: 20, category: .ai, tiers: [
            .init(name: "Pro", amount: 20),
            .init(name: "Max 5x", amount: 100),
            .init(name: "Max 20x", amount: 200),
        ]),
        .init(name: "Google AI", iconKey: "Gemini", amount: 8, category: .ai, tiers: [
            .init(name: "Plus", amount: 8),
            .init(name: "Pro", amount: 20),
            .init(name: "Ultra", amount: 100),
        ]),
        .init(name: "Grok", iconKey: "Grok", amount: 30, category: .ai, tiers: [
            .init(name: "Premium", amount: 8),
            .init(name: "Premium+", amount: 22),
            .init(name: "SuperGrok", amount: 30),
        ]),
        .init(name: "Cursor", iconKey: "Cursor", amount: 20, category: .ai, tiers: [
            .init(name: "Pro", amount: 20),
            .init(name: "Ultra", amount: 200),
        ]),
        .init(name: "Midjourney", iconKey: "Midjourney", amount: 10, category: .ai, tiers: [
            .init(name: "Basic", amount: 10),
            .init(name: "Standard", amount: 30),
            .init(name: "Pro", amount: 60),
        ]),
        .init(name: "Perplexity", iconKey: "Perplexity", amount: 20, category: .ai),
        .init(name: "GitHub Copilot", iconKey: "GithubCopilot", amount: 10, category: .ai),
        .init(name: "OpenRouter", iconKey: "OpenRouter", amount: 10, billingType: .prepaid, category: .ai),
        .init(name: "DeepSeek API", iconKey: "DeepSeek", amount: 10, billingType: .prepaid, category: .ai),
        .init(name: "Mistral Vibe", iconKey: "Mistral", amount: 14.99, category: .ai),
        .init(name: "Devin (Windsurf)", iconKey: "Devin", amount: 20, category: .ai),
        .init(name: "ElevenLabs", iconKey: "ElevenLabs", amount: 6, category: .ai),
        .init(name: "Suno", iconKey: "Suno", amount: 10, category: .ai),
        .init(name: "v0", iconKey: "V0", amount: 30, category: .ai),
        .init(name: "Z.ai", iconKey: "ZAI", amount: 20, category: .ai),
        .init(name: "Jimeng", iconKey: "Jimeng", amount: 69, currency: "CNY", category: .ai),
        .init(name: "Codex", iconKey: "Codex", amount: 20, category: .ai),
        .init(name: "Antigravity", iconKey: "Antigravity", amount: 20, category: .ai),
        .init(name: "Claude Code", iconKey: "ClaudeCode", amount: 20, category: .ai),
        .init(name: "Google AI Studio", iconKey: "AiStudio", amount: 19.99, billingType: .prepaid, category: .ai),
        .init(name: "Manus", iconKey: "Manus", amount: 39, category: .ai),
        .init(name: "OpenClaw", iconKey: "OpenClaw", amount: 20, category: .ai),
        .init(name: "Qoder", iconKey: "Qoder", amount: 19, category: .ai),
        .init(name: "Lovable", iconKey: "Lovable", amount: 20, category: .ai),
        .init(name: "BaiLian", iconKey: "Bailian", amount: 30, currency: "CNY", billingType: .prepaid, category: .ai),
        .init(name: "Stability", iconKey: "Stability", amount: 20, category: .ai),
        .init(name: "DALL-E", iconKey: "Dalle", amount: 20, category: .ai),
        .init(name: "Coze", iconKey: "Coze", amount: 39, currency: "CNY", category: .ai),
        .init(name: "Typeless", iconKey: "Typeless", amount: 20, category: .ai),
        .init(name: "NanoBanana", iconKey: "NanoBanana", amount: 20, category: .ai),
        .init(name: "GitHub", iconKey: "Github", amount: 4, category: .dev),
        .init(name: "Vercel", iconKey: "Vercel", amount: 20, category: .dev),
        .init(name: "Railway", iconKey: "Railway", amount: 5, category: .dev),
        .init(name: "Supabase", iconKey: "Supabase", amount: 25, category: .dev),
        .init(name: "PlanetScale", iconKey: "PlanetScale", amount: 29, category: .dev),
        .init(name: "Cloudflare", iconKey: "Cloudflare", amount: 20, category: .dev),
        .init(name: "DigitalOcean", iconKey: "DigitalOcean", amount: 12, category: .dev),
        .init(name: "Heroku", iconKey: "Heroku", amount: 5, category: .dev),
        .init(name: "Docker", iconKey: "Docker", amount: 5, category: .dev),
        .init(name: "Sentry", iconKey: "Sentry", amount: 26, category: .dev),
        .init(name: "AWS", iconKey: "Aws", amount: 50, category: .cloud),
        .init(name: "Google Cloud", iconKey: "GoogleCloud", amount: 50, category: .cloud),
        .init(name: "Azure", iconKey: "Azure", amount: 50, category: .cloud),
        .init(name: "Huawei Cloud", iconKey: "HuaweiCloud", amount: 100, currency: "CNY", category: .cloud),
        .init(name: "Notion", iconKey: "Notion", amount: 10, category: .productivity),
        .init(name: "Linear", iconKey: "Linear", amount: 8, category: .productivity),
        .init(name: "Slack", iconKey: "Slack", amount: 8.75, category: .productivity),
        .init(name: "1Password", iconKey: "OnePassword", amount: 2.99, category: .productivity),
        .init(name: "Raycast Pro", iconKey: "Raycast", amount: 8, category: .productivity),
        .init(name: "DeepL", iconKey: "DeepL", amount: 8.74, category: .productivity),
        .init(name: "Hugging Face", iconKey: "HuggingFace", amount: 9, category: .productivity),
        .init(name: "Figma", iconKey: "Figma", amount: 15, category: .design),
        .init(name: "Framer", iconKey: "Framer", amount: 20, category: .design),
        .init(name: "Obsidian Sync", iconKey: "Obsidian", amount: 8, category: .productivity),
        .init(name: "Zotero", iconKey: "Zotero", amount: 120, cycle: .yearly, category: .productivity),
        .init(name: "Overleaf", iconKey: "Overleaf", amount: 21, category: .productivity, tiers: [
            .init(name: "Standard", amount: 21),
            .init(name: "Pro", amount: 42),
            .init(name: "Student", amount: 10),
        ]),
        .init(name: "Adobe", iconKey: "Adobe", amount: 22.99, category: .design),
        .init(name: "ZenMux", iconKey: "ZenMux", amount: 20, category: .dev),
        .init(name: "Copilot", iconKey: "Copilot", amount: 20, category: .dev),
        .init(name: "Spotify", iconKey: "Spotify", amount: 10.99, category: .entertainment),
        .init(name: "Netflix", iconKey: "Netflix", amount: 15.49, category: .entertainment),
        .init(name: "YouTube Premium", iconKey: "YouTube", amount: 13.99, category: .entertainment),
        .init(name: "Apple Music", iconKey: "AppleMusic", amount: 10.99, category: .entertainment),
        .init(name: "Apple One", iconKey: "Apple", amount: 19.95, category: .entertainment),
        .init(name: "Disney+", iconKey: "Disney", amount: 13.99, category: .entertainment),
        .init(name: "Emby Premiere", iconKey: "Emby", amount: 4.99, category: .entertainment, tiers: [
            .init(name: "Monthly", amount: 4.99),
            .init(name: "Yearly", amount: 54, cycle: .yearly),
        ]),
        .init(name: "iCloud+", iconKey: "iCloud", amount: 2.99, category: .storage),
        .init(name: "Google One", iconKey: "Google", amount: 2.99, category: .storage),
        .init(name: "Dropbox", iconKey: "Dropbox", amount: 11.99, category: .storage),
        .init(name: "Namecheap", iconKey: "Namecheap", amount: 12.98, cycle: .yearly, category: .domain),
        .init(name: "Zoom", iconKey: "Zoom", amount: 13.33, category: .communication),
        .init(name: "Discord Nitro", iconKey: "Discord", amount: 9.99, category: .communication),
        .init(name: "Telegram Premium", iconKey: "Telegram", amount: 4.99, category: .communication),
        .init(name: "Qwen (通义千问)", iconKey: "Qwen", amount: 30, currency: "CNY", category: .ai),
        .init(name: "Doubao (豆包)", iconKey: "Doubao", amount: 20, currency: "CNY", category: .ai),
        .init(name: "Kimi", iconKey: "Kimi", amount: 30, currency: "CNY", category: .ai),
        .init(name: "Minimax", iconKey: "Minimax", amount: 30, currency: "CNY", category: .ai),
        .init(name: "Kling (可灵)", iconKey: "Kling", amount: 66, currency: "CNY", category: .ai),
        .init(name: "腾讯云", iconKey: "TencentCloud", amount: 100, currency: "CNY", category: .cloud),
        .init(name: "阿里云", iconKey: "AlibabaCloud", amount: 100, currency: "CNY", category: .cloud),
        .init(name: "Bilibili 大会员", iconKey: "Bilibili", amount: 25, currency: "CNY", category: .entertainment),
        .init(name: "网易云音乐", iconKey: "NetEaseMusic", amount: 15, currency: "CNY", category: .entertainment),
        .init(name: "爱奇艺", iconKey: "iQIYI", amount: 25, currency: "CNY", category: .entertainment),
        .init(name: "腾讯视频", iconKey: "TencentVideo", amount: 25, currency: "CNY", category: .entertainment),
        .init(name: "微信读书", iconKey: "WeChat", amount: 19, currency: "CNY", category: .entertainment),
        .init(name: "百度网盘", iconKey: "BaiduNetdisk", amount: 25, currency: "CNY", category: .storage),
        .init(name: "腾讯会议", iconKey: "TencentMeeting", amount: 25, currency: "CNY", category: .productivity),
        .init(name: "迅雷", iconKey: "Thunder", amount: 25, currency: "CNY", category: .productivity),
    ]
}
