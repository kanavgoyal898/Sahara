/// Which days of the week a schedule runs on.
public struct ScheduleDays: Hashable, Sendable, CustomStringConvertible {
    /// ISO weekdays: 1 is Monday, 7 is Sunday. Never empty.
    public let weekdays: Set<Int>

    public static let daily = ScheduleDays(uncheckedWeekdays: Set(1...7))
    public static let weekdays = ScheduleDays(uncheckedWeekdays: Set(1...5))
    public static let weekends = ScheduleDays(uncheckedWeekdays: [6, 7])

    static let names = ["mon", "tue", "wed", "thu", "fri", "sat", "sun"]

    public init?(_ weekdays: Set<Int>) {
        guard !weekdays.isEmpty, weekdays.allSatisfy({ (1...7).contains($0) }) else { return nil }
        self.weekdays = weekdays
    }

    private init(uncheckedWeekdays: Set<Int>) {
        weekdays = uncheckedWeekdays
    }

    /// Parses `daily`, `weekdays`, `weekends`, or day names such as `mon,wed,fri`
    /// (three letters or full names, any case).
    public static func parse(_ text: String) -> ScheduleDays? {
        let lowered = text.lowercased().filter { !$0.isWhitespace }
        switch lowered {
        case "daily", "everyday", "all": return .daily
        case "weekdays": return .weekdays
        case "weekends": return .weekends
        default: break
        }
        var days = Set<Int>()
        for item in lowered.split(separator: ",") {
            let prefix = String(item.prefix(3))
            guard let index = names.firstIndex(of: prefix), item.count == 3 || fullNames[index] == item else {
                return nil
            }
            days.insert(index + 1)
        }
        return ScheduleDays(days)
    }

    private static let fullNames = ["monday", "tuesday", "wednesday", "thursday", "friday", "saturday", "sunday"]

    /// The same days moved `days` later (negative for earlier), wrapping around the week.
    public func shifted(by days: Int) -> ScheduleDays {
        ScheduleDays(uncheckedWeekdays: Set(weekdays.map { (($0 - 1 + days) % 7 + 7) % 7 + 1 }))
    }

    public var isDaily: Bool { weekdays.count == 7 }

    public var sorted: [Int] { weekdays.sorted() }

    /// File-name friendly: `daily`, `weekdays`, `weekends` or `mon-wed-fri`.
    public var slug: String {
        switch self {
        case .daily: "daily"
        case .weekdays: "weekdays"
        case .weekends: "weekends"
        default: sorted.map { Self.names[$0 - 1] }.joined(separator: "-")
        }
    }

    /// Day letters for `pmset repeat`: M T W R F S U.
    public var pmsetCode: String {
        String(sorted.map { Array("MTWRFSU")[$0 - 1] })
    }

    public var description: String {
        switch self {
        case .daily: "every day"
        case .weekdays: "weekdays"
        case .weekends: "weekends"
        default: sorted.map { Self.names[$0 - 1].capitalized }.joined(separator: ", ")
        }
    }
}
