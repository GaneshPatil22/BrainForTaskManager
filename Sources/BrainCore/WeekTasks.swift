import Foundation

/// An item the user planned into a week, with how long it has been waiting.
///
/// Week tasks are the third thing on the day's screen, beside commitments and
/// ranked candidates, and they behave like neither. A commitment recurs; a
/// candidate is ranked. A week task is a one-off the user already decided to
/// do — so it is never scored — but it has no fixed day, so it carries from
/// week to week until it is done, dropped, or old enough to archive.
public struct WeekTask: Hashable, Sendable {
    public let item: Item
    /// 0 for this week, 1 for last week, 2 for the week before that.
    public let weeksOld: Int

    public init(item: Item, weeksOld: Int) {
        self.item = item
        self.weeksOld = weeksOld
    }

    /// The day inside its week the user meant to do it on, if they picked one.
    public var plannedDay: CalendarDay? { item.plannedDay }
}

extension Brain {
    /// How old a week task gets before it leaves the main list for the archive.
    ///
    /// **Three, not two.** The product shows "1 week old" and "2 weeks old" as
    /// escalating nudges, so archiving at two would mean the louder of the two
    /// nudges was never seen. A task gets a full week of being conspicuously
    /// late before it is moved out of the way.
    public static let archiveAfterWeeks = 3

    /// Open week tasks for `week` and the weeks before it, not yet archived.
    ///
    /// **Oldest first.** The counter exists to draw the eye to what has been
    /// ignored, so the thing ignored longest is read first. A client is free
    /// to group or re-order; it must not recompute the age.
    public static func weekTasks(
        graph: BrainGraph, on week: CalendarWeek,
        archiveAfterWeeks: Int = Brain.archiveAfterWeeks
    ) -> [WeekTask] {
        collect(graph: graph, on: week) { $0 < archiveAfterWeeks }
    }

    /// Open week tasks old enough to have left the main list.
    ///
    /// Nothing is deleted and nothing is stored to say so: archived means
    /// `weeksOld >= archiveAfterWeeks`, and un-archiving is replanning it into
    /// the current week, which resets the age by construction.
    public static func archivedWeekTasks(
        graph: BrainGraph, on week: CalendarWeek,
        archiveAfterWeeks: Int = Brain.archiveAfterWeeks
    ) -> [WeekTask] {
        collect(graph: graph, on: week) { $0 >= archiveAfterWeeks }
    }

    /// Open items the user planned for one particular day.
    ///
    /// Returned as its own list so the client can render it **beside**
    /// `ranked`, never merged into it: these are scheduled, they carry no rank
    /// and no score, and a list that mixes the two reads as one ordering that
    /// nothing actually computed.
    public static func planned(graph: BrainGraph, on day: CalendarDay) -> [Item] {
        graph.openItems
            .filter { $0.plannedDay == day }
            .sorted { $0.id < $1.id }
    }

    private static func collect(
        graph: BrainGraph, on week: CalendarWeek, where include: (Int) -> Bool
    ) -> [WeekTask] {
        graph.openItems
            .compactMap { item -> WeekTask? in
                guard let planned = item.plannedWeek else { return nil }
                let age = week.weeksSince(planned)
                // A task planned for a *future* week is not yet this week's
                // business, and is not late either.
                guard age >= 0, include(age) else { return nil }
                return WeekTask(item: item, weeksOld: age)
            }
            .sorted {
                if $0.weeksOld != $1.weeksOld { return $0.weeksOld > $1.weeksOld }
                return $0.item.id < $1.item.id
            }
    }
}
