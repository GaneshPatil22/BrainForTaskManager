import Foundation
import Testing

@testable import BrainCore

/// Weeks, and the tasks planned into them (`docs/15-planner.md`).
///
/// Two things are being defended here. The first is the turn of the year,
/// where the ISO week-numbering year and the calendar year disagree and a
/// naive implementation puts one week's tasks in two different weeks. The
/// second is the separation that made this design worth building: a week task
/// is **scheduled**, so it never enters the ranking, and `plannedDay` is an
/// intention rather than a deadline, so it never goes overdue.
@Suite("Weeks and week tasks")
struct WeekTaskTests {
    static func day(_ y: Int, _ m: Int, _ d: Int) -> CalendarDay {
        CalendarDay(year: y, month: m, day: d)!
    }
    /// The Monday of the week `Fixtures.now` falls in.
    static let thisWeek = CalendarWeek(day(2026, 11, 23))

    // MARK: - CalendarWeek

    @Test("A week is Monday to Sunday")
    func mondayToSunday() {
        let w = CalendarWeek(Self.day(2026, 11, 25))
        #expect(w.start == Self.day(2026, 11, 23))
        #expect(w.end == Self.day(2026, 11, 29))
        #expect(w.start.weekday == .monday)
        #expect(w.end.weekday == .sunday)
        #expect(w.description == "2026-W48")
        #expect(w.contains(Self.day(2026, 11, 23)))
        #expect(w.contains(Self.day(2026, 11, 29)))
        #expect(!w.contains(Self.day(2026, 11, 30)))
    }

    /// Verified against the real ISO calendar: 1 January 2027 is a Friday and
    /// belongs to 2026-W53, and 29 December 2025 is a Monday in 2026-W01.
    @Test("The year boundary uses the ISO week-numbering year, not the calendar year")
    func yearBoundary() {
        let newYear = CalendarWeek(Self.day(2027, 1, 1))
        #expect(newYear.description == "2026-W53", "a Friday in the previous ISO year")
        #expect(newYear.start == Self.day(2026, 12, 28))
        #expect(newYear.end == Self.day(2027, 1, 3))

        let lateDecember = CalendarWeek(Self.day(2025, 12, 29))
        #expect(lateDecember.description == "2026-W01", "a Monday in the next ISO year")

        // Every day of one week must agree about which week it is, which is
        // the whole point: a task planned for the week of New Year must not
        // land in two different weeks depending on the day you ask about.
        let week = CalendarWeek(Self.day(2026, 12, 28))
        for offset in 0...6 {
            #expect(CalendarWeek(week.start.adding(days: offset)) == week)
        }
    }

    @Test("One week after W53 is W01 of the next year, not fifty-two weeks back")
    func arithmeticAcrossTheBoundary() {
        let w53 = CalendarWeek(year: 2026, week: 53)!
        let next = w53.adding(weeks: 1)
        #expect(next.description == "2027-W01")
        #expect(next.weeksSince(w53) == 1)
        #expect(w53 < next, "ordering is by the Monday, not by the week number")
        #expect(w53.weeksSince(next) == -1)
    }

    @Test("A week that does not exist is refused")
    func impossibleWeeks() {
        #expect(CalendarWeek(year: 2026, week: 53) != nil, "2026 is a 53-week year")
        #expect(CalendarWeek(year: 2025, week: 53) == nil, "2025 is not")
        #expect(CalendarWeek(year: 2026, week: 0) == nil)
        #expect(CalendarWeek(year: 2026, week: 54) == nil)
    }

    @Test("Text round-trips, and anything else is refused")
    func parsing() {
        #expect(CalendarWeek("2026-W48") == CalendarWeek(year: 2026, week: 48))
        #expect(CalendarWeek("2026-W53") != nil)
        #expect(CalendarWeek("2025-W53") == nil)
        #expect(CalendarWeek("2026-48") == nil)
        #expect(CalendarWeek("2026-W4") == nil)
        #expect(CalendarWeek("26-W04") == nil)
        #expect(CalendarWeek("") == nil)
        let w = CalendarWeek(Self.day(2026, 11, 23))
        #expect(CalendarWeek(w.description) == w)
    }

    // MARK: - A planned day implies its week

    @Test("A planned day sets its own week, and wins any disagreement")
    func dayImpliesWeek() {
        var gen = Fixtures.generator()
        let thursday = Self.day(2026, 11, 26)
        let item = Fixtures.item(
            &gen, "call the CA",
            plannedWeek: CalendarWeek(year: 2026, week: 10), plannedDay: thursday)
        #expect(item.plannedWeek == Self.thisWeek, "the day is the more specific intent")
        #expect(item.plannedDay == thursday)
        #expect(item.isWeekTask)
    }

    // MARK: - Scheduled, never ranked

    @Test("A week task never reaches the plan, with or without a planned day")
    func weekTasksAreNotRanked() {
        for plannedDay in [nil, Self.day(2026, 11, 23)] {
            var gen = Fixtures.generator()
            var graph = BrainGraph()
            let planned = Fixtures.item(
                &gen, "write the proposal", effort: .tiny, type: .task,
                plannedWeek: Self.thisWeek, plannedDay: plannedDay)
            let ordinary = Fixtures.item(
                &gen, "pay the electricity bill", effort: .tiny, type: .task)
            graph.insert(planned)
            graph.insert(ordinary)

            let plan = Brain.compute(
                graph: graph, now: Fixtures.now, calendar: Fixtures.calendar)
            #expect(!plan.ranked.contains { $0.item.id == planned.id })
            #expect(!plan.startable.contains { $0.item.id == planned.id })
            #expect(!plan.quickWins.contains { $0.item.id == planned.id })
            #expect(!plan.blocked.contains { $0.item.id == planned.id })
            #expect(plan.next?.item.id != planned.id)
            #expect(plan.ranked.contains { $0.item.id == ordinary.id }, "the control")
        }
    }

    @Test("A week task still blocks, and is still named as the blocker")
    func stillBlocks() throws {
        var gen = Fixtures.generator()
        var graph = BrainGraph()
        let prep = Fixtures.item(
            &gen, "gather the documents", type: .task, plannedWeek: Self.thisWeek)
        let filing = Fixtures.item(&gen, "file the return", effort: .tiny, type: .task)
        graph.insert(prep)
        graph.insert(filing)
        // `from` is the blocker, `to` is what it blocks.
        _ = try graph.addEdge(
            Fixtures.confirmedEdge(&gen, from: prep.id, to: filing.id, kind: .blocks))

        let plan = Brain.compute(graph: graph, now: Fixtures.now, calendar: Fixtures.calendar)
        let blocked = plan.blocked.first { $0.item.id == filing.id }
        #expect(blocked != nil, "the task it blocks is still ranked and still blocked")
        #expect(blocked?.blockers.map(\.id) == [prep.id], "and the week task is named")
        #expect(!plan.ranked.contains { $0.item.id == prep.id }, "but is not itself ranked")
    }

    @Test("Clearing the planned week puts it straight back into the ranking")
    func unplanningRestoresRanking() {
        var gen = Fixtures.generator()
        var graph = BrainGraph()
        var item = Fixtures.item(
            &gen, "write the proposal", effort: .tiny, type: .task, plannedWeek: Self.thisWeek)
        graph.insert(item)
        #expect(
            !Brain.compute(graph: graph, now: Fixtures.now, calendar: Fixtures.calendar)
                .ranked.contains { $0.item.id == item.id })

        item.plannedWeek = nil
        graph.insert(item)
        #expect(
            Brain.compute(graph: graph, now: Fixtures.now, calendar: Fixtures.calendar)
                .ranked.contains { $0.item.id == item.id })
    }

    // MARK: - Planned for today

    @Test("A task planned for today is its own list, and is gone from it tomorrow")
    func plannedToday() {
        var gen = Fixtures.generator()
        var graph = BrainGraph()
        let today = Self.day(2026, 11, 23)
        let item = Fixtures.item(
            &gen, "call the CA", type: .task, plannedDay: today)
        graph.insert(item)

        let plan = Brain.compute(graph: graph, now: Fixtures.now, calendar: Fixtures.calendar)
        #expect(plan.plannedToday.map(\.id) == [item.id])
        #expect(!plan.ranked.contains { $0.item.id == item.id }, "beside the ranking, not in it")

        // The next day it is simply not today's business. It has not become
        // overdue, because `plannedDay` is an intention and not a deadline —
        // it is still this week's task, judged at the end of the week.
        #expect(Brain.planned(graph: graph, on: today.adding(days: 1)).isEmpty)
        #expect(
            Brain.weekTasks(graph: graph, on: Self.thisWeek).map(\.item.id) == [item.id])
    }

    // MARK: - Age and the archive

    @Test("Age is counted in whole weeks, oldest first")
    func ageAndOrder() {
        var gen = Fixtures.generator()
        var graph = BrainGraph()
        let old = Fixtures.item(
            &gen, "two weeks old", type: .task, plannedWeek: Self.thisWeek.adding(weeks: -2))
        let recent = Fixtures.item(
            &gen, "last week", type: .task, plannedWeek: Self.thisWeek.adding(weeks: -1))
        let fresh = Fixtures.item(
            &gen, "this week", type: .task, plannedWeek: Self.thisWeek)
        for i in [fresh, old, recent] { graph.insert(i) }

        let tasks = Brain.weekTasks(graph: graph, on: Self.thisWeek)
        #expect(tasks.map(\.item.title) == ["two weeks old", "last week", "this week"])
        #expect(tasks.map(\.weeksOld) == [2, 1, 0])
    }

    @Test("Three weeks old leaves the main list for the archive")
    func archiveThreshold() {
        var gen = Fixtures.generator()
        var graph = BrainGraph()
        let two = Fixtures.item(
            &gen, "two", type: .task, plannedWeek: Self.thisWeek.adding(weeks: -2))
        let three = Fixtures.item(
            &gen, "three", type: .task, plannedWeek: Self.thisWeek.adding(weeks: -3))
        graph.insert(two)
        graph.insert(three)

        let live = Brain.weekTasks(graph: graph, on: Self.thisWeek)
        let archived = Brain.archivedWeekTasks(graph: graph, on: Self.thisWeek)
        #expect(live.map(\.item.title) == ["two"])
        #expect(archived.map(\.item.title) == ["three"])
        #expect(archived.map(\.weeksOld) == [3])
    }

    @Test("Replanning an archived task into this week resets its age")
    func unarchiving() {
        var gen = Fixtures.generator()
        var graph = BrainGraph()
        var item = Fixtures.item(
            &gen, "long forgotten", type: .task, plannedWeek: Self.thisWeek.adding(weeks: -5))
        graph.insert(item)
        #expect(Brain.archivedWeekTasks(graph: graph, on: Self.thisWeek).count == 1)

        item.plannedWeek = Self.thisWeek
        graph.insert(item)
        #expect(Brain.archivedWeekTasks(graph: graph, on: Self.thisWeek).isEmpty)
        #expect(Brain.weekTasks(graph: graph, on: Self.thisWeek).map(\.weeksOld) == [0])
    }

    @Test("A task planned for a future week is neither this week's nor late")
    func futureWeek() {
        var gen = Fixtures.generator()
        var graph = BrainGraph()
        graph.insert(
            Fixtures.item(
                &gen, "next week", type: .task, plannedWeek: Self.thisWeek.adding(weeks: 1)))
        #expect(Brain.weekTasks(graph: graph, on: Self.thisWeek).isEmpty)
        #expect(Brain.archivedWeekTasks(graph: graph, on: Self.thisWeek).isEmpty)
    }

    @Test("A finished week task leaves the list")
    func doneLeaves() {
        var gen = Fixtures.generator()
        var graph = BrainGraph()
        graph.insert(
            Fixtures.item(
                &gen, "done already", status: .done, type: .task, plannedWeek: Self.thisWeek))
        #expect(Brain.weekTasks(graph: graph, on: Self.thisWeek).isEmpty)
    }
}
