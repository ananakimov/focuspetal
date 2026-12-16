import Foundation

@main struct Tests {
    static func main() throws {
        let start = Date(timeIntervalSince1970: 86400)
        let day = DateInterval(start: start, duration: 86400)
        func at(_ seconds: Double) -> Date { start.addingTimeInterval(seconds) }
        var a = FocusState()
        a.toggle(at(0)); a.toggle(at(120))
        precondition(a.elapsed(at: at(800)) == 120)
        a.toggle(at(900)); precondition(a.tick(at(2400)))
        precondition(a.next == .rest && a.work(in: day, at: at(2500)) == 1500)
        precondition(a.completed.count == 1)
        a.toggle(at(2500)); precondition(a.mode == .rest)
        precondition(a.tick(at(2900)) && a.next == .focus && a.work(in: day, at: at(2900)) == 1500)
        a.select(.stopwatch)
        a.toggle(at(86370)); a.stop(at(86490))
        precondition(a.work(in: day, at: at(90000)) == 1530)
        precondition(a.work(in: DateInterval(start: at(86400), duration: 86400), at: at(90000)) == 90)
        var loaded = try JSONDecoder().decode(FocusState.self, from: JSONEncoder().encode(a))
        precondition(loaded.completed.count == 1 && loaded.work(in: day, at: at(90000)) == 1530)
        loaded.toggle(at(87000))
        let restored = try JSONDecoder().decode(FocusState.self, from: JSONEncoder().encode(loaded))
        precondition(restored.anchor == at(87000) && restored.elapsed(at: at(87008)) == 8)
        precondition(dailyAverage([0, 0, 0, 0, 0, 420, 0]) == 60)
        precondition(dailyAverage([4200, 0, 0, 0, 0, 0, 0, 0]) == 0)
        let oldJSON = #"{"mode":"stopwatch","pieces":[],"history":[{"from":0,"until":30}],"completed":[]}"#
        let legacy = try JSONDecoder().decode(FocusState.self, from: Data(oldJSON.utf8))
        precondition(legacy.entries.first?.seconds == 30)
        var edited = FocusState()
        edited.select(.stopwatch)
        edited.toggle(at(0)); edited.toggle(at(120)); edited.toggle(at(180)); edited.stop(at(360))
        precondition(edited.entries.count == 1 && edited.entries[0].seconds == 300)
        precondition(edited.editEntry(edited.entries[0], seconds: 150))
        precondition(edited.history[1].until == at(210) && edited.work(in: day, at: at(400)) == 150)
        precondition(edited.editEntry(edited.entries[0], seconds: 18_003))
        precondition(edited.work(in: day, at: at(400)) == 18_003)
        precondition(edited.history[1].until == at(210))
        let restoredEdit = try JSONDecoder().decode(FocusState.self, from: JSONEncoder().encode(edited))
        precondition(restoredEdit.entries[0].seconds == 18_003)
        precondition(restoredEdit.work(in: DateInterval(start: at(86400), duration: 86400), at: at(90000)) == 0)
        precondition(edited.editEntry(edited.entries[0], seconds: 180))
        edited.removeEntry(edited.entries[0])
        precondition(edited.entries.isEmpty && edited.work(in: day, at: at(400)) == 0)
        print("PASS: seven-day average, pause/resume, exact Pomodoro, no break in totals, 2 days, saved history and running state")
    }
}

