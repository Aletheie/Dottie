nonisolated enum Person {
    /// Bots talk a lot and rarely wait for an answer.
    static func isSomeoneElse(_ author: ActorRef?, than me: String) -> Bool {
        guard let author, let login = author.login else { return false }
        return !author.isBot && !Login.isSame(login, as: me)
    }

    /// "bob", "bob and carol", "bob, carol and others".
    static func list(of names: [String]) -> String {
        switch names.count {
        case 0: "someone"
        case 1: names[0]
        case 2: "\(names[0]) and \(names[1])"
        default: "\(names[0]), \(names[1]) and others"
        }
    }
}
