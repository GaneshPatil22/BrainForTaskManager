import Foundation

/// Recurring commitments: the scheduled half of the product (`docs/15-planner.md`).
///
/// **Everything here is calendar arithmetic on wall-calendar days, never on
/// `Date`.** "The first Saturday of March" is a question about a calendar, not
/// about an instant, so DST, leap seconds and zone offsets cannot reach the
/// expansion logic at all. A day becomes an instant only at the boundary,
/// through `start(in:)`, and only when something needs a real timestamp.
///
/// **Commitments never enter `ranked`.** They are scheduled; captured items are
/// ranked. Nine daily commitments in the ranked list would make "the one thing
/// to do next" a habit checkbox every day of the year.

// MARK: - Weekday

/// Deliberately numbered to match `Calendar`'s `weekday` component, where
/// Sunday is 1. A different numbering here would buy nothing and cost an
/// off-by-one at every boundary.
public enum Weekday: Int, Hashable, Sendable, Codable, CaseIterable {
    case sunday = 1, monday, tuesday, wednesday, thursday, friday, saturday

    public var name: String {
        switch self {
        case .sunday: "Sunday"
        case .monday: "Monday"
        case .tuesday: "Tuesday"
        case .wednesday: "Wednesday"
        case .thursday: "Thursday"
        case .friday: "Friday"
        case .saturday: "Saturday"
        }
    }
}

// MARK: - WeekdaySet

/// One or more weekdays. **Never empty**, and that is the whole reason this
/// type exists rather than a bare `Set<Weekday>`.
///
/// A commitment that recurs on no days at all is not a commitment; it is a row
/// that silently never fires. `RecurrenceRule.weeklyOnDays` therefore takes
/// this instead of a set, so the empty case cannot be constructed, cannot be
/// decoded, and cannot reach `matches`.
public struct WeekdaySet: Hashable, Sendable, Codable {
    public let days: Set<Weekday>

    /// Nil for an empty set. The only way in.
    public init?(_ days: Set<Weekday>) {
        guard !days.isEmpty else { return nil }
        self.days = days
    }

    /// Monday to Friday. The office-work shape.
    public static let weekdays = WeekdaySet([.monday, .tuesday, .wednesday, .thursday, .friday])!
    public static let weekend = WeekdaySet([.saturday, .sunday])!
    public static let everyDay = WeekdaySet(Set(Weekday.allCases))!

    public func contains(_ weekday: Weekday) -> Bool { days.contains(weekday) }

    /// Ascending from Sunday, matching `Weekday`'s own numbering.
    public var sorted: [Weekday] { days.sorted { $0.rawValue < $1.rawValue } }

    /// Decoding enforces the same invariant as `init?`: a stored empty set is
    /// corrupt data, not a commitment that never fires.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        let decoded = try container.decode(Set<Weekday>.self)
        guard let set = WeekdaySet(decoded) else {
            throw DecodingError.dataCorruptedError(
                in: container, debugDescription: "a WeekdaySet cannot be empty")
        }
        self = set
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(days)
    }
}

// MARK: - CalendarDay

/// A day on the wall calendar: no time, no zone, no offset.
///
/// Month lengths and leap years come from `Foundation`, not from arithmetic
/// written here — getting February wrong is a classic, and there is no reason
/// to reimplement it.
public struct CalendarDay: Hashable, Sendable, Codable, Comparable, CustomStringConvertible {
    public let year: Int
    public let month: Int
    public let day: Int

    /// Gregorian in UTC, used purely as a calculator. The zone is irrelevant
    /// because nothing here ever looks at a time of day; UTC simply has no DST
    /// to perturb a `date(byAdding:)`.
    static let math: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }()

    /// Fails on a day that does not exist, such as 30 February.
    public init?(year: Int, month: Int, day: Int) {
        let comps = DateComponents(year: year, month: month, day: day)
        guard comps.isValidDate(in: Self.math) else { return nil }
        self.year = year
        self.month = month
        self.day = day
    }

    init(unchecked year: Int, _ month: Int, _ day: Int) {
        self.year = year
        self.month = month
        self.day = day
    }

    /// The day an instant falls on **in the user's zone**. This, and
    /// `start(in:)`, are the only places a zone is involved.
    public init(_ date: Date, in zone: TimeZone) {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = zone
        let c = cal.dateComponents([.year, .month, .day], from: date)
        self.init(unchecked: c.year ?? 1970, c.month ?? 1, c.day ?? 1)
    }

    /// Midnight at the start of this day in the given zone.
    public func start(in zone: TimeZone) -> Date {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = zone
        return cal.date(from: DateComponents(year: year, month: month, day: day)) ?? .distantPast
    }

    public var weekday: Weekday {
        guard let date = Self.math.date(from: DateComponents(year: year, month: month, day: day)),
            let w = Weekday(rawValue: Self.math.component(.weekday, from: date))
        else { return .sunday }
        return w
    }

    /// 28, 29, 30 or 31, from `Foundation`.
    public var lastDayOfMonth: Int {
        guard let first = Self.math.date(from: DateComponents(year: year, month: month, day: 1)),
            let range = Self.math.range(of: .day, in: .month, for: first)
        else { return 28 }
        return range.count
    }

    /// Which occurrence of this weekday within the month this day is: the
    /// second Tuesday is 2. Pure arithmetic — no searching needed.
    public var weekdayOrdinal: Int { (day - 1) / 7 + 1 }

    /// 1 for January–March, through 4 for October–December. Calendar quarters,
    /// not the Indian financial year (`docs/15-planner.md`, D3).
    public var quarter: Int { (month - 1) / 3 + 1 }

    /// True for January, April, July and October.
    public var isFirstMonthOfQuarter: Bool { (month - 1) % 3 == 0 }

    public func adding(days: Int) -> CalendarDay {
        guard let base = Self.math.date(from: DateComponents(year: year, month: month, day: day)),
            let moved = Self.math.date(byAdding: .day, value: days, to: base)
        else { return self }
        let c = Self.math.dateComponents([.year, .month, .day], from: moved)
        return CalendarDay(unchecked: c.year ?? year, c.month ?? month, c.day ?? day)
    }

    /// Whole days from `other` to this day. Negative when `other` is later.
    ///
    /// Through `Foundation`, not by multiplying out months: the point of this
    /// type is that nobody has to remember February.
    public func daysSince(_ other: CalendarDay) -> Int {
        guard
            let a = Self.math.date(
                from: DateComponents(year: other.year, month: other.month, day: other.day)),
            let b = Self.math.date(from: DateComponents(year: year, month: month, day: day))
        else { return 0 }
        return Self.math.dateComponents([.day], from: a, to: b).day ?? 0
    }

    public static func < (a: CalendarDay, b: CalendarDay) -> Bool {
        (a.year, a.month, a.day) < (b.year, b.month, b.day)
    }

    /// ISO-8601 date, which is also what the web app uses as its day key.
    public var description: String {
        String(format: "%04d-%02d-%02d", year, month, day)
    }
}

// MARK: - Recurrence

/// The five shapes that cover every commitment in `docs/15-planner.md`.
///
/// **A closed enum, deliberately, rather than RFC 5545 `RRULE`.** Five shapes
/// do not justify a dependency, and a closed set is exhaustively testable —
/// which is the whole argument for keeping this in T0.
public enum RecurrenceRule: Hashable, Sendable, Codable {
    /// Read 10 pages, ukulele, move body, the 3-line journal.
    case daily
    /// The Sunday plan-and-review; the Friday office block.
    ///
    /// **Kept alongside `weeklyOnDays` rather than folded into it.** One day
    /// is the common case, it reads better in `text`, and the storage column
    /// for it (`commitments.rule_weekday`) already exists and already holds
    /// rows — making it sugar would mean a data migration to buy nothing.
    case weeklyOn(Weekday)
    /// Office work on Monday to Friday; gym on Monday, Wednesday, Friday.
    ///
    /// Five separate `weeklyOn` commitments would express Mon-Fri too, at the
    /// cost of five streaks, five rows to edit, and five things to pause for
    /// one week of leave.
    case weeklyOnDays(WeekdaySet)
    /// Rent on the 4th, loan on the 9th. **Clamped**, not skipped: a
    /// commitment on the 31st falls on the 30th in a 30-day month and on the
    /// 28th or 29th in February. Skipping would silently drop a rent payment
    /// in four months of the year.
    case monthlyOnDay(Int)
    /// The monthly review on the first Saturday.
    case monthlyOnNthWeekday(n: Int, weekday: Weekday)
    /// The quarterly review, on the nth weekday of January, April, July or
    /// October.
    case quarterlyOnNthWeekday(n: Int, weekday: Weekday)

    /// Whether this rule puts an occurrence on `day`, ignoring the
    /// commitment's own active window — `Commitment.days(from:through:)` owns
    /// that.
    public func matches(_ day: CalendarDay) -> Bool {
        switch self {
        case .daily:
            true
        case .weeklyOn(let weekday):
            day.weekday == weekday
        case .weeklyOnDays(let set):
            set.contains(day.weekday)
        case .monthlyOnDay(let wanted):
            day.day == min(max(wanted, 1), day.lastDayOfMonth)
        case .monthlyOnNthWeekday(let n, let weekday):
            day.weekday == weekday && day.weekdayOrdinal == n
        case .quarterlyOnNthWeekday(let n, let weekday):
            day.isFirstMonthOfQuarter && day.weekday == weekday && day.weekdayOrdinal == n
        }
    }

    /// One line for the user. Built from the rule, never by a model.
    public var text: String {
        switch self {
        case .daily: "Every day"
        case .weeklyOn(let w): "Every \(w.name)"
        case .weeklyOnDays(let set): Self.weekdaysText(set)
        case .monthlyOnDay(let d): "Monthly on the \(Self.ordinal(d))"
        case .monthlyOnNthWeekday(let n, let w): "Monthly on the \(Self.ordinal(n)) \(w.name)"
        case .quarterlyOnNthWeekday(let n, let w): "Quarterly on the \(Self.ordinal(n)) \(w.name)"
        }
    }

    /// Named shapes first, because "Every weekday" is what a person says and
    /// "Every Monday, Tuesday, Wednesday, Thursday and Friday" is not.
    static func weekdaysText(_ set: WeekdaySet) -> String {
        if set == .everyDay { return "Every day" }
        if set == .weekdays { return "Every weekday" }
        if set == .weekend { return "Every weekend" }
        let names = set.sorted.map(\.name)
        guard let last = names.last, names.count > 1 else { return "Every \(names[0])" }
        return "Every " + names.dropLast().joined(separator: ", ") + " and " + last
    }

    static func ordinal(_ n: Int) -> String {
        let suffix: String
        switch (n % 100, n % 10) {
        case (11...13, _): suffix = "th"
        case (_, 1): suffix = "st"
        case (_, 2): suffix = "nd"
        case (_, 3): suffix = "rd"
        default: suffix = "th"
        }
        return "\(n)\(suffix)"
    }
}

// MARK: - Commitment

public enum CommitmentKind: String, Hashable, Sendable, Codable, CaseIterable {
    /// Read 10 pages, ukulele, move body. Carries a streak.
    case habit
    /// The weekly and monthly reviews. Produces something.
    case ritual
    /// Rent, loan. A reminder on a date — **never an amount to add up**
    /// (`docs/00-charter.md` rejects expense tracking).
    case payment
    /// The Friday 3-hour office block. Time set aside, not a task.
    case block

    /// Whether a missed occurrence follows the user to later days.
    ///
    /// **`docs/15-planner.md` D2a**, which supersedes D2 for these two kinds.
    /// D2 said a missed day never carries, and that is still right for a habit
    /// and a block: yesterday's unread pages are gone, the streak resets, and
    /// nagging about it is how a planner becomes something you stop opening.
    ///
    /// It is wrong for a payment and a ritual. An unpaid rent that silently
    /// disappears from the screen is the opposite of useful, and a skipped
    /// weekly review does not stop being owed just because Sunday ended.
    public var carriesWhenMissed: Bool {
        switch self {
        case .payment, .ritual: true
        case .habit, .block: false
        }
    }
}

/// A standing decision: something the user committed to once, that recurs.
///
/// **One template, instances materialised lazily** (`docs/15-planner.md`, D1).
/// Expanding a year eagerly would be thousands of rows per user, nearly all of
/// them empty. This type is the template; the days come from
/// `days(from:through:)`, and only a day that *carries state* is ever stored.
public struct Commitment: Hashable, Sendable, Identifiable {
    public let id: ULID
    public var title: String
    public var kind: CommitmentKind
    public var rule: RecurrenceRule

    /// **Minutes, not an `EffortBucket`.** A commitment's duration is stated
    /// by the user ("3 hours on Friday"), not inferred from their words, so
    /// there is nothing to classify and no reason to lose precision: the
    /// buckets jump 60 → 240 and would turn three hours into one or four. The
    /// time-budget arithmetic (B-01) needs the real number.
    public var minutes: Int

    public var category: TaskCategory?
    /// Which goal this serves, if any. Lets a habit roll up to a month goal.
    public var goalId: ULID?

    /// No occurrence before this day. Also the floor for a streak.
    public var startOn: CalendarDay
    /// Inclusive. Nil means open-ended.
    public var endOn: CalendarDay?
    /// Paused commitments produce no occurrences and break no streaks.
    public var paused: Bool

    /// Free text the user attached, such as "22k". **Never parsed, never
    /// summed, never totalled.** The moment amounts are added together this
    /// becomes the expense tracking the charter rejects.
    public var note: String?

    public init(
        id: ULID, title: String, kind: CommitmentKind, rule: RecurrenceRule,
        minutes: Int, category: TaskCategory? = nil, goalId: ULID? = nil,
        startOn: CalendarDay, endOn: CalendarDay? = nil, paused: Bool = false,
        note: String? = nil
    ) {
        self.id = id
        self.title = title
        self.kind = kind
        self.rule = rule
        self.minutes = max(0, minutes)
        self.category = category
        self.goalId = goalId
        self.startOn = startOn
        self.endOn = endOn
        self.paused = paused
        self.note = note
    }

    /// Does this commitment fall on `day`? Window and pause included.
    public func falls(on day: CalendarDay) -> Bool {
        guard !paused, day >= startOn else { return false }
        if let endOn, day > endOn { return false }
        return rule.matches(day)
    }

    /// Every day in the closed range this commitment falls on, ascending.
    ///
    /// Walks the range a day at a time. A year of one commitment is 365
    /// `matches` calls, each of them a handful of integer operations; the
    /// clarity is worth more than the cleverness of jumping month to month.
    public func days(from: CalendarDay, through: CalendarDay) -> [CalendarDay] {
        guard !paused, from <= through else { return [] }
        var out: [CalendarDay] = []
        var day = max(from, startOn)
        let last = endOn.map { min(through, $0) } ?? through
        while day <= last {
            if rule.matches(day) { out.append(day) }
            day = day.adding(days: 1)
        }
        return out
    }

    /// The next day on or after `day`, if there is one inside the window.
    ///
    /// Bounded: a `monthlyOnNthWeekday(n: 5, …)` can legitimately skip months,
    /// and an open-ended search on a rule that never matches would not return.
    public func next(onOrAfter day: CalendarDay, within horizon: Int = 400) -> CalendarDay? {
        guard !paused else { return nil }
        var candidate = max(day, startOn)
        for _ in 0..<horizon {
            if let endOn, candidate > endOn { return nil }
            if rule.matches(candidate) { return candidate }
            candidate = candidate.adding(days: 1)
        }
        return nil
    }

    // MARK: Looking back

    /// Days the commitment fell on but was not completed.
    ///
    /// **`today` is excluded: the day is not over.** A miss is otherwise just
    /// *expected minus actual*, which is why `docs/15-planner.md` D2 needs no
    /// stored row for a missed day — the absence of a completion is the miss.
    public func missed(
        completed: Set<CalendarDay>, from: CalendarDay, through: CalendarDay,
        today: CalendarDay
    ) -> [CalendarDay] {
        days(from: from, through: through)
            .filter { $0 < today && !completed.contains($0) }
    }

    /// Consecutive completed occurrences, counting back from the most recent.
    ///
    /// Today's occurrence, if not yet done, does **not** break the streak —
    /// the day is not over. Lifted from the web app's device-local prototype
    /// (`Website/src/local/repeats.ts`), which had this right.
    public func streak(completed: Set<CalendarDay>, today: CalendarDay) -> Int {
        guard !paused else { return 0 }
        var count = 0
        var day = today
        // A streak cannot reach back past the commitment's own start.
        while day >= startOn {
            if rule.matches(day) {
                if completed.contains(day) {
                    count += 1
                } else if day != today {
                    break
                }
            }
            day = day.adding(days: -1)
        }
        return count
    }

    /// Completed over expected, for the weekly and monthly reviews. `nil` when
    /// nothing was expected — a rate of 0 would read as a failure.
    public func hitRate(
        completed: Set<CalendarDay>, from: CalendarDay, through: CalendarDay
    ) -> Double? {
        let expected = days(from: from, through: through)
        guard !expected.isEmpty else { return nil }
        let hit = expected.filter(completed.contains).count
        return Double(hit) / Double(expected.count)
    }
}

// MARK: - A day's commitments

/// One commitment on one day, with whether it is done. The shape the plan's
/// commitments section is built from.
public struct ScheduledCommitment: Hashable, Sendable {
    public let commitment: Commitment
    /// **The day this is being shown on**, which is not always the day it fell
    /// on. Keeping this meaning is why `originalDay` was added beside it
    /// rather than this one being redefined: every existing caller that reads
    /// `day` as "the day on screen" stays correct.
    public let day: CalendarDay
    /// The day the occurrence actually fell on. Equal to `day` unless carried.
    public let originalDay: CalendarDay
    public let done: Bool

    public init(
        commitment: Commitment, day: CalendarDay, done: Bool,
        originalDay: CalendarDay? = nil
    ) {
        self.commitment = commitment
        self.day = day
        self.originalDay = originalDay ?? day
        self.done = done
    }

    /// This is a miss being carried forward, not today's own occurrence.
    public var isCarried: Bool { originalDay != day }

    /// How many days late. Zero for today's own occurrence.
    public var daysLate: Int { max(0, day.daysSince(originalDay)) }
}

extension Commitment {
    /// How long a missed payment or ritual keeps following the user before it
    /// moves to the archive (`docs/15-planner.md`, D2a).
    ///
    /// **A horizon is not optional here.** "Until done" with no bound means a
    /// payment ticked off in 2029 is still on the screen, and the scan that
    /// finds it grows for as long as the app is installed. Fifteen days is
    /// long enough to cover a holiday and short enough that the list stays
    /// something a person reads rather than scrolls past.
    public static let carryHorizonDays = 15

    /// How far back the archive looks. Bounded for the same reason, one order
    /// of magnitude further out.
    public static let archiveLookBackDays = 365

    /// The kind order payments and rituals are shown in: they are dated for a
    /// reason, so they come before the things that merely recur.
    static let kindOrder: [CommitmentKind: Int] = [
        .payment: 0, .ritual: 1, .block: 2, .habit: 3,
    ]

    /// What is committed on one day: the occurrences that fall on it, plus any
    /// payment or ritual missed within the carry horizon.
    ///
    /// - Parameters:
    ///   - completed: days marked **done**. Drives `done` and, elsewhere,
    ///     streaks — where a skip must not count as a success.
    ///   - resolved: days that are **settled one way or another** — done,
    ///     skipped, or moved somewhere else. Only these stop an occurrence
    ///     carrying. Defaults to `completed`, which is correct only for a
    ///     caller that has no concept of skipping; **a caller that stores
    ///     skips and moves must pass this**, or a deliberately skipped payment
    ///     will follow the user for fifteen days.
    ///
    /// Order is stable: kind first, then oldest first inside a kind, so the
    /// thing that has been owed longest is read first and the order never
    /// jitters between calls.
    public static func scheduled(
        _ commitments: [Commitment], on day: CalendarDay,
        completed: (Commitment) -> Set<CalendarDay>,
        resolved: ((Commitment) -> Set<CalendarDay>)? = nil,
        carryHorizonDays: Int = Commitment.carryHorizonDays
    ) -> [ScheduledCommitment] {
        // A local function, not `resolved ?? completed`: coalescing would
        // convert the non-escaping `completed` into a generic parameter the
        // compiler must assume can escape.
        func settled(_ commitment: Commitment) -> Set<CalendarDay> {
            resolved?(commitment) ?? completed(commitment)
        }
        var out: [ScheduledCommitment] = []

        for commitment in commitments where commitment.falls(on: day) {
            out.append(
                ScheduledCommitment(
                    commitment: commitment, day: day,
                    done: completed(commitment).contains(day)))
        }

        for commitment in commitments where commitment.kind.carriesWhenMissed {
            let settledDays = settled(commitment)
            // `day` itself is excluded: today is not over, so it is not a miss.
            for missed in commitment.days(
                from: day.adding(days: -carryHorizonDays), through: day.adding(days: -1))
            where !settledDays.contains(missed) {
                out.append(
                    ScheduledCommitment(
                        commitment: commitment, day: day, done: false, originalDay: missed))
            }
        }

        return out.sorted {
            (kindOrder[$0.commitment.kind] ?? 9, $0.originalDay, $0.commitment.id)
                < (kindOrder[$1.commitment.kind] ?? 9, $1.originalDay, $1.commitment.id)
        }
    }

    /// Payments and rituals missed **longer ago than the carry horizon**: the
    /// archive's half of D2a.
    ///
    /// Derived, never stored. A miss is still expected minus actual, exactly
    /// as D2 established, so nothing here needs a row — which is also why
    /// un-archiving one is an ordinary move to today rather than a new state.
    public static func missedBeyondHorizon(
        _ commitments: [Commitment], on day: CalendarDay,
        resolved: (Commitment) -> Set<CalendarDay>,
        carryHorizonDays: Int = Commitment.carryHorizonDays,
        lookBackDays: Int = Commitment.archiveLookBackDays
    ) -> [ScheduledCommitment] {
        var out: [ScheduledCommitment] = []
        for commitment in commitments where commitment.kind.carriesWhenMissed {
            let settledDays = resolved(commitment)
            for missed in commitment.days(
                from: day.adding(days: -lookBackDays),
                through: day.adding(days: -(carryHorizonDays + 1)))
            where !settledDays.contains(missed) {
                out.append(
                    ScheduledCommitment(
                        commitment: commitment, day: day, done: false, originalDay: missed))
            }
        }
        return out.sorted {
            ($0.originalDay, $0.commitment.id) < ($1.originalDay, $1.commitment.id)
        }
    }

    /// Minutes already committed on a day, counting only what is not done.
    ///
    /// This is the number B-01 subtracts before Brain offers more work: a
    /// planner that recommends a four-hour task into a day with three hours
    /// of commitments left is worse than no planner.
    ///
    /// **Carried items are excluded.** A rent that was due eleven days ago
    /// does not consume today's hours, and counting it would shrink the day
    /// for a payment that takes two minutes to make.
    public static func committedMinutes(_ scheduled: [ScheduledCommitment]) -> Int {
        scheduled.filter { !$0.done && !$0.isCarried }
            .reduce(0) { $0 + $1.commitment.minutes }
    }
}
