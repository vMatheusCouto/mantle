/// Rounds of work with a break after each, and a longer one at the end.
struct FocusSession: Sendable, Equatable {
    static let rounds = 4

    private(set) var round = 1
    private(set) var isBreak = false

    var isLongBreak: Bool { isBreak && round == Self.rounds }

    mutating func advance() {
        if isBreak { round = round % Self.rounds + 1 }
        isBreak.toggle()
    }

    func minutes(focus: Int, rest: Int) -> Int { isLongBreak ? rest * 3 : isBreak ? rest : focus }
}
