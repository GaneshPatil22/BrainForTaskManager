import Foundation

/// A week on the wall calendar, identified the ISO-8601 way.
///
/// **Weeks start on Monday**, which is not a style choice: it has to agree
/// with `WeekdaySet.weekdays` (Monday to Friday), or "this week's office days"
/// and "this week's tasks" would disagree about which week they meant for one
/// day in seven.
///
/// **The year is the ISO week-numbering year, not the calendar year**, and the
/// two differ at every turn of the year. 1 January 2027 is a Friday and belongs
/// to `2026-W53`; 29 December 2025 is a Monday and belongs to `2026-W01`.
/// Deriving the year from `CalendarDay.year` would put a task planned for the
/// week of New Year in two different weeks depending on which day you asked
/// about, which is exactly the class of bug that only shows up in January.
///
/// Week numbers come from `Foundation`'s ISO calendar rather than from
/// arithmetic written here, for the same reason `CalendarDay` does not count
/// the days in February itself.
public struct CalendarWeek: Hashable, Sendable, Codable, Comparable, CustomStringConvertible {
    /// ISO week-numbering year. Not necessarily `start.year`.
    public let year: Int
    /// 1...53. A year has 53 ISO weeks roughly every five or six years; 2026
    /// is one of them.
    public let week: Int

    /// ISO-8601 in UTC, used purely as a calculator. Nothing here looks at a
    /// time of day, and UTC has no DST to perturb a `date(byAdding:)`.
    static let math: Calendar = {
        var c = Calendar(identifier: .iso8601)
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }()

    init(unchecked year: Int, _ week: Int) {
        self.year = year
        self.week = week
    }

    /// Fails on a week that does not exist, such as week 53 of a 52-week year.
    public init?(year: Int, week: Int) {
        guard week >= 1, week <= 53 else { return nil }
        guard
            let date = Self.math.date(
                from: DateComponents(weekday: 2, weekOfYear: week, yearForWeekOfYear: year))
        else { return nil }
        // Round-trip: Foundation will happily roll week 53 into week 1 of the
        // next year rather than refuse it, so the only reliable check is
        // whether what comes back is the week we asked for.
        let got = Self.math.dateComponents([.yearForWeekOfYear, .weekOfYear], from: date)
        guard got.yearForWeekOfYear == year, got.weekOfYear == week else { return nil }
        self.year = year
        self.week = week
    }

    /// The week a day falls in.
    public init(_ day: CalendarDay) {
        guard
            let date = Self.math.date(
                from: DateComponents(year: day.year, month: day.month, day: day.day)),
            case let parts = Self.math.dateComponents(
                [.yearForWeekOfYear, .weekOfYear], from: date),
            let y = parts.yearForWeekOfYear, let w = parts.weekOfYear
        else {
            self.init(unchecked: day.year, 1)
            return
        }
        self.init(unchecked: y, w)
    }

    /// The week an instant falls in, **in the user's zone**.
    public init(_ date: Date, in zone: TimeZone) {
        self.init(CalendarDay(date, in: zone))
    }

    /// The Monday that opens this week.
    public var start: CalendarDay {
        guard
            let date = Self.math.date(
                from: DateComponents(weekday: 2, weekOfYear: week, yearForWeekOfYear: year))
        else { return CalendarDay(unchecked: year, 1, 1) }
        let c = Self.math.dateComponents([.year, .month, .day], from: date)
        return CalendarDay(unchecked: c.year ?? year, c.month ?? 1, c.day ?? 1)
    }

    /// The Sunday that closes it.
    public var end: CalendarDay { start.adding(days: 6) }

    public func contains(_ day: CalendarDay) -> Bool { day >= start && day <= end }

    public func adding(weeks: Int) -> CalendarWeek {
        CalendarWeek(start.adding(days: weeks * 7))
    }

    /// Whole weeks from `other` to this week. Negative when `other` is later.
    ///
    /// Measured between the two Mondays, so it is never confused by a week
    /// number that resets at the turn of the year: `2027-W01` is one week
    /// after `2026-W53`, not fifty-two weeks before it.
    public func weeksSince(_ other: CalendarWeek) -> Int {
        start.daysSince(other.start) / 7
    }

    /// Ordering is by the week's Monday, for the same reason as `weeksSince`:
    /// comparing `(year, week)` as numbers would be right by luck and wrong at
    /// the boundary this type exists to get correct.
    public static func < (a: CalendarWeek, b: CalendarWeek) -> Bool { a.start < b.start }

    /// `2026-W48`. The format the API and the database both store.
    public var description: String { String(format: "%04d-W%02d", year, week) }

    /// Parses `2026-W48`. Nil for anything else, including a week that does
    /// not exist in that year.
    public init?(_ text: String) {
        let parts = text.split(separator: "-")
        guard parts.count == 2, parts[1].first == "W",
            let year = Int(parts[0]), parts[0].count == 4,
            let week = Int(parts[1].dropFirst()), parts[1].count == 3
        else { return nil }
        self.init(year: year, week: week)
    }
}
