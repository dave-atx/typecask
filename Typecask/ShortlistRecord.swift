import Foundation

/// The shortlist as iCloud carries it between someone's devices: when each font was last put on it or taken off, so
/// that two devices changed apart combine, the later change to each font winning, where one list would replace the
/// other. Merging gives both devices the same record, whichever does it first.
nonisolated struct ShortlistRecord: Codable, Equatable, Sendable {
    struct Change: Codable, Equatable, Sendable {
        var isOn: Bool
        /// In seconds since 1970.
        var time: TimeInterval
    }

    /// How long a font taken off is remembered, for a device that hasn't been on since to hear of it.
    static let memory: TimeInterval = 365 * 24 * 60 * 60

    private(set) var changes: [String: Change] = [:]
    /// The list's order at `orderedAt`, the last change to it.
    private(set) var order: [String] = []
    private(set) var orderedAt: TimeInterval = 0

    /// A list with no record of when its fonts were added gives way to any change that has one.
    init(tokens: [String] = []) {
        order = tokens
        changes = Dictionary(tokens.map { ($0, Change(isOn: true, time: 0)) }) { first, _ in first }
    }

    /// The fonts on the list: in the order last given, then any another device added apart from it, oldest first.
    var tokens: [String] {
        let listed = order.filter { changes[$0]?.isOn == true }
        let known = Set(listed)
        let rest = changes.filter { $0.value.isOn && !known.contains($0.key) }
        return listed + rest.sorted { ($0.value.time, $0.key) < ($1.value.time, $1.key) }.map(\.key)
    }

    /// The list as someone just left it. A change comes after the one it follows, even if that came from a device
    /// whose clock is ahead.
    mutating func update(to tokens: [String], at now: TimeInterval = Date.now.timeIntervalSince1970) {
        guard tokens != self.tokens else { return }
        let wanted = Set(tokens)
        for token in wanted.union(changes.keys) {
            let last = changes[token]
            let isOn = wanted.contains(token)
            if last?.isOn ?? false != isOn {
                changes[token] = Change(isOn: isOn, time: max(now, (last?.time ?? 0) + 0.001))
            }
        }
        changes = changes.filter { $0.value.isOn || now - $0.value.time < Self.memory }
        order = tokens
        orderedAt = max(now, orderedAt + 0.001)
    }

    func merged(with other: ShortlistRecord) -> ShortlistRecord {
        var merged = self
        merged.changes.merge(other.changes) { mine, theirs in
            if mine.time != theirs.time { return mine.time > theirs.time ? mine : theirs }
            return mine.isOn ? mine : theirs
        }
        // On a tie either would do, so long as both devices pick the same one.
        let isLater = orderedAt != other.orderedAt
            ? other.orderedAt > orderedAt : order.lexicographicallyPrecedes(other.order)
        if isLater {
            merged.order = other.order
            merged.orderedAt = other.orderedAt
        }
        return merged
    }
}
