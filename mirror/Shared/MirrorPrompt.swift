import Foundation

#if canImport(ActivityKit)
import ActivityKit
#endif

struct PromptLibrary: Decodable {
    let items: [PromptItem]
}

struct PromptItem: Codable, Hashable, Identifiable {
    let id: Int
    let day: Int?
    let dailySlot: Int?
    let period: String
    let periodLabel: String
    let sourcePeriod: String?
    let answerType: String
    let tone: String?
    let mode: String?
    let intensity: Int?
    let scene: String?
    let primaryText: String
    let followUpText: String
}

enum MirrorPeriod: String, CaseIterable, Codable {
    case morning
    case afternoon
    case evening

    var label: String {
        switch self {
        case .morning:
            return "早"
        case .afternoon:
            return "中"
        case .evening:
            return "晚"
        }
    }

    var nextBoundaryHour: Int {
        switch self {
        case .morning:
            return 12
        case .afternoon:
            return 18
        case .evening:
            return 5
        }
    }

    static func current(for date: Date = Date(), calendar: Calendar = .current) -> MirrorPeriod {
        let hour = calendar.component(.hour, from: date)

        if hour >= 5 && hour < 12 {
            return .morning
        } else if hour >= 12 && hour < 18 {
            return .afternoon
        } else {
            return .evening
        }
    }
}

enum MirrorPromptStore {
    static func load(from bundle: Bundle = .main) -> [PromptItem] {
        guard let url = bundle.url(forResource: "prompts", withExtension: "json") else {
            return fallbackItems
        }

        do {
            let data = try Data(contentsOf: url)
            return try JSONDecoder().decode(PromptLibrary.self, from: data).items
        } catch {
            return fallbackItems
        }
    }

    static func scheduledPrompt(
        for date: Date = Date(),
        period preferredPeriod: MirrorPeriod? = nil,
        from items: [PromptItem]? = nil,
        calendar: Calendar = .current
    ) -> PromptItem {
        let library = items ?? load()
        let period = preferredPeriod ?? MirrorPeriod.current(for: date, calendar: calendar)
        let periodItems = library.filter { $0.period == period.rawValue }
        let candidates = periodItems.isEmpty ? library : periodItems
        let scheduledDay = scheduledDayIndex(for: date, in: library, calendar: calendar)

        if let exact = candidates
            .filter({ $0.day == scheduledDay })
            .sorted(by: sortForSchedule)
            .first {
            return exact
        }

        let offset = max(scheduledDay - 1, 0)
        return candidates.sorted(by: sortForSchedule)[offset % max(candidates.count, 1)]
    }

    static func prompt(withID id: Int, from items: [PromptItem]? = nil) -> PromptItem? {
        let library = items ?? load()
        return library.first { $0.id == id }
    }

    static func nextTimelineDate(after date: Date = Date(), calendar: Calendar = .current) -> Date {
        let period = MirrorPeriod.current(for: date, calendar: calendar)
        let targetHour = period.nextBoundaryHour

        var components = calendar.dateComponents([.year, .month, .day], from: date)
        components.hour = targetHour
        components.minute = 0
        components.second = 0

        if let sameDay = calendar.date(from: components), sameDay > date {
            return sameDay
        }

        return calendar.date(byAdding: .day, value: 1, to: calendar.date(from: components) ?? date) ?? date.addingTimeInterval(3600)
    }

    private static func scheduledDayIndex(for date: Date, in items: [PromptItem], calendar: Calendar) -> Int {
        let maxDay = items.compactMap(\.day).max() ?? max(items.count / 3, 1)
        let ordinal = calendar.ordinality(of: .day, in: .year, for: date) ?? 1
        return ((ordinal - 1) % max(maxDay, 1)) + 1
    }

    nonisolated private static func sortForSchedule(_ lhs: PromptItem, _ rhs: PromptItem) -> Bool {
        if (lhs.day ?? 0) != (rhs.day ?? 0) {
            return (lhs.day ?? 0) < (rhs.day ?? 0)
        }

        if (lhs.dailySlot ?? 0) != (rhs.dailySlot ?? 0) {
            return (lhs.dailySlot ?? 0) < (rhs.dailySlot ?? 0)
        }

        return lhs.id < rhs.id
    }

    private static let fallbackItems = [
        PromptItem(
            id: 0,
            day: 1,
            dailySlot: 1,
            period: "morning",
            periodLabel: "早",
            sourcePeriod: nil,
            answerType: "默认",
            tone: nil,
            mode: nil,
            intensity: nil,
            scene: nil,
            primaryText: "看完再说",
            followUpText: "你想知道什么"
        )
    ]
}

enum MirrorDeepLink {
    static func promptURL(for prompt: PromptItem, followUp: Bool = true) -> URL {
        var components = URLComponents()
        components.scheme = "mirror"
        components.host = "prompt"
        components.queryItems = [
            URLQueryItem(name: "id", value: String(prompt.id)),
            URLQueryItem(name: "followUp", value: followUp ? "1" : "0")
        ]

        return components.url ?? URL(string: "mirror://prompt?id=\(prompt.id)")!
    }

    static func wakeURL(for period: MirrorPeriod? = nil) -> URL {
        var components = URLComponents()
        components.scheme = "mirror"
        components.host = "wake"

        if let period {
            components.queryItems = [
                URLQueryItem(name: "period", value: period.rawValue)
            ]
        }

        return components.url ?? URL(string: "mirror://wake")!
    }

    static func memoryURL(tag: String) -> URL {
        var components = URLComponents()
        components.scheme = "mirror"
        components.host = "memory"
        components.queryItems = [
            URLQueryItem(name: "tag", value: tag)
        ]

        return components.url ?? URL(string: "mirror://memory")!
    }
}

#if canImport(ActivityKit)
struct MirrorActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var temperatureText: String
        var weatherSymbolName: String
    }

    var sessionID: String
}
#endif
