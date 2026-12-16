import Foundation

enum Mode: String, Codable, CaseIterable {
    case stopwatch, focus, rest
    var seconds: Double? { switch self { case .stopwatch: return nil; case .focus: return 1500; case .rest: return 300 } }
    var name: String { switch self { case .stopwatch: return "Секундомер"; case .focus: return "Помодоро"; case .rest: return "Перерыв" } }
}

struct Block: Codable {
    var from: Date, until: Date
    var sessionID: UUID? = nil
    var extraCreditedSeconds: Double? = nil
    func duration(in interval: DateInterval) -> Double {
        max(0, min(interval.end, until).timeIntervalSince(max(interval.start, from)))
    }
}

struct FocusState: Codable {
    var mode: Mode = .focus
    var anchor: Date?
    var pieces: [Block] = []
    var history: [Block] = []
    var completed: [Date] = []
    var next: Mode?

    struct Entry: Identifiable {
        let indices: [Int]
        let from: Date
        let until: Date
        let seconds: Double
        var id: Int { indices[0] }
    }

    var entries: [Entry] {
        var groups: [[Int]] = []
        var bySession: [UUID: Int] = [:]
        for (i, block) in history.enumerated() {
            if let id = block.sessionID, let group = bySession[id] {
                groups[group].append(i)
            } else {
                if let id = block.sessionID { bySession[id] = groups.count }
                groups.append([i])
            }
        }
        return groups.reversed().map { indices in
            let blocks = indices.map { history[$0] }
            return Entry(indices: indices, from: blocks[0].from, until: blocks.last!.until,
                         seconds: blocks.reduce(0) { $0 + $1.until.timeIntervalSince($1.from) + ($1.extraCreditedSeconds ?? 0) })
        }
    }

    mutating func removeEntry(_ entry: Entry) {
        completed.removeAll { $0 == entry.until }
        for i in entry.indices.reversed() { history.remove(at: i) }
    }

    @discardableResult
    mutating func editEntry(_ entry: Entry, seconds: Double) -> Bool {
        guard seconds.isFinite, seconds > 0 else { return false }
        let measured = entry.indices.reduce(0.0) { sum, i in
            sum + history[i].until.timeIntervalSince(history[i].from)
        }
        for i in entry.indices { history[i].extraCreditedSeconds = nil }
        if seconds >= measured {
            // Credit manual additions to the session date, not to a made-up future interval.
            history[entry.id].extraCreditedSeconds = seconds > measured ? seconds - measured : nil
            return true
        }
        var remaining = seconds
        var remove: [Int] = []
        for i in entry.indices {
            let length = history[i].until.timeIntervalSince(history[i].from)
            if remaining <= 0 { remove.append(i) }
            else if remaining < length { history[i].until = history[i].from.addingTimeInterval(remaining) }
            remaining -= length
        }
        for i in remove.reversed() { history.remove(at: i) }
        completed.removeAll { $0 == entry.until }
        return true
    }

    private mutating func savePieces() {
        let id = UUID()
        history += pieces.map { Block(from: $0.from, until: $0.until, sessionID: id) }
    }
    var elapsed: Double { pieces.reduce(0) { $0 + max(0, $1.until.timeIntervalSince($1.from)) } }
    var active: Bool { anchor != nil || !pieces.isEmpty }

    func elapsed(at now: Date) -> Double {
        let span = elapsed + (anchor.map { max(0, now.timeIntervalSince($0)) } ?? 0)
        return min(span, mode.seconds ?? .infinity)
    }

    mutating func select(_ mode: Mode) {
        guard !active else { return }
        self.mode = mode
        next = nil
    }

    mutating func toggle(_ now: Date) {
        if tick(now) { return }
        if let old = anchor {
            append(old, now); anchor = nil
        } else {
            if let next { mode = next; self.next = nil }
            anchor = now
        }
    }

    private mutating func append(_ start: Date, _ end: Date) {
        if end > start { pieces.append(Block(from: start, until: end)) }
    }

    @discardableResult
    mutating func tick(_ now: Date) -> Bool {
        guard let start = anchor, let total = mode.seconds else { return false }
        let end = start.addingTimeInterval(max(0, total - elapsed))
        guard now >= end else { return false }
        append(start, end)
        if mode == .focus { completed.append(end) }
        if mode != .rest { savePieces() }
        next = mode == .focus ? .rest : .focus
        anchor = nil; pieces = []
        return true
    }

    mutating func stop(_ now: Date) {
        guard !tick(now) else { return }
        if let start = anchor { append(start, now) }
        if mode != .rest { savePieces() }
        pieces = []; anchor = nil
        if mode == .rest { mode = .focus }
        next = nil
    }

    func work(in interval: DateInterval, at now: Date) -> Double {
        var seconds = history.reduce(0.0) { sum, block in
            let credit = (interval.start <= block.from && block.from < interval.end) ? (block.extraCreditedSeconds ?? 0) : 0
            return sum + block.duration(in: interval) + credit
        }
        guard mode != .rest else { return seconds }
        seconds += pieces.reduce(0) { $0 + $1.duration(in: interval) }
        if let start = anchor {
            let end = min(now, start.addingTimeInterval(max(0,(mode.seconds ?? .infinity) - elapsed)))
            seconds += Block(from: start, until: end).duration(in: interval)
        }
        return seconds
    }
}


// Today and the preceding six calendar days, including zeros.
func dailyAverage(_ lastDays: [Double]) -> Double { lastDays.suffix(7).reduce(0,+) / 7 }
