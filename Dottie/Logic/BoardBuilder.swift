import Foundation

nonisolated enum BoardBuilder {
    static let lateAfter = 2 * Age.day
    private static let nudgeAfter = 3 * Age.day
    private static let pickLimit = 5
    private static let fallbackPickLimit = 3

    static func build(
        board data: BoardData,
        mentions: MentionsResult,
        followUps: FollowUpsData? = nil,
        releases: [PullRequestNode] = [],
        priorityBranchPrefix: String = PriorityBranch.defaultPrefix,
        twoApprovalIDs: Set<String> = [],
        now: Date,
        hideStamps: [String: Date] = [:],
        pins: [Pin] = []
    ) -> Board {
        let me = data.viewer?.login ?? ""
        let prefix = PriorityBranch.normalized(priorityBranchPrefix)
        var sections: [SectionKind: BoardSection] = [:]

        let direct = unique(data.direct?.items ?? [], id: \.id)
        let asked = Set(direct.compactMap(\.id))
        // A release with my commits in it is a review nobody asked for by name, and the most urgent one.
        let openReleases = unique(releases, id: \.id).filter { !asked.contains($0.id ?? "") }
        let myReleases = openReleases.filter { ReleaseFinder.standing(of: $0, me: me) == .needsReview }
        let directIDs = asked.union(myReleases.compactMap(\.id))
        // A request addressed to me wins over the same pull request requested from my team.
        let team = unique(data.anyone?.items ?? [], id: \.id).filter { !directIDs.contains($0.id ?? "") }

        let directItems = direct.map {
            reviewItem($0, kind: .reviewDirect, me: me, now: now, priorityBranchPrefix: prefix)
        } + myReleases.map {
            reviewItem($0, kind: .reviewDirect, me: me, now: now, priorityBranchPrefix: prefix, carriesMyChanges: true)
        }
        sections[.reviewDirect] = BoardSection(
            items: releaseFirst(oldestFirst(directItems)),
            truncation: truncation(of: data.direct)
        )
        sections[.reviewTeam] = BoardSection(
            items: releaseFirst(oldestFirst(team.map {
                reviewItem($0, kind: .reviewTeam, me: me, now: now, priorityBranchPrefix: prefix)
            })),
            truncation: truncation(of: data.anyone)
        )

        var ready: [BoardItem] = []
        var needsAuthorItems: [BoardItem] = []
        var withReviewersItems: [BoardItem] = []
        var drafts: [BoardItem] = []
        var settled: [(pr: PullRequestNode, feedback: Feedback)] = []
        var parents: [String: Int] = [:]
        // What reviewers said on my pull requests comes with the follow-ups.
        // Without a login there is no telling their words from mine.
        var activity: [String: PullRequestNode] = [:]
        for pr in followUps?.mine?.items ?? [] where !me.isEmpty {
            if let id = pr.id { activity[id] = pr }
        }
        for pr in unique(data.mine?.items ?? [], id: \.id) {
            let id = pr.id ?? ""
            let feedback = activity[id].map { Feedback($0, me: me) }
            let state = PRState(pr, feedback: feedback, approvalsWanted: twoApprovalIDs.contains(id) ? 2 : 1)
            let target = MergeTarget(pr, priorityBranchPrefix: prefix)
            if case .stacked(let parent) = target {
                parents[stackKey(repo: pr.repoName, number: pr.shownNumber)] = parent
            }
            if pr.isDraft == true {
                drafts.append(draftItem(pr, state: state, target: target))
            } else if state.needsAuthor {
                needsAuthorItems.append(needsAuthorItem(pr, state: state, target: target, feedback: feedback))
            } else {
                if state.isReadyToMerge {
                    ready.append(readyItem(pr, state: state, target: target))
                } else {
                    withReviewersItems.append(withReviewersItem(pr, state: state, target: target, now: now))
                }
                if let feedback { settled.append((pr, feedback)) }
            }
        }
        let mineTruncation = truncation(of: data.mine)
        // What can merge now comes first; a stack follows from the bottom up, the order it can merge in.
        sections[.ready] = BoardSection(
            items: releaseFirst(ready.filter { !$0.mergesAfterParent })
                + bottomUp(ready.filter(\.mergesAfterParent), parents: parents),
            truncation: mineTruncation
        )
        sections[.needsAuthor] = BoardSection(items: releaseFirst(needsAuthorItems), truncation: mineTruncation)
        sections[.withReviewers] = BoardSection(
            items: releaseFirst(oldestFirst(withReviewersItems)),
            truncation: mineTruncation
        )
        sections[.drafts] = BoardSection(items: drafts, truncation: mineTruncation)

        // An issue assigned to me and created by me shows only under assigned.
        let assigned = unique(data.assigned?.items ?? [], id: \.id)
        let assignedIDs = Set(assigned.compactMap(\.id))
        let created = unique(data.created?.items ?? [], id: \.id).filter { !assignedIDs.contains($0.id ?? "") }
        // Pull requests someone else opened and assigned to me sit with the assigned issues,
        // unless a review request already puts them on the board.
        let reviewIDs = directIDs.union(team.compactMap(\.id))
        let followed = unique((followUps?.involved?.items ?? []) + (followUps?.reviewed?.items ?? []), id: \.id)
        let assignedPullRequests = followed.filter { pr in
            !reviewIDs.contains(pr.id ?? "") && (pr.assignees?.items ?? []).contains { Login.isSame($0.login, as: me) }
        }
        sections[.assigned] = BoardSection(
            items: assignedPullRequests.map { assignedPullRequestItem($0, priorityBranchPrefix: prefix) }
                + assigned.map(assignedItem),
            truncation: truncation(of: data.assigned)
        )
        sections[.created] = BoardSection(
            items: created.map(createdItem),
            truncation: truncation(of: data.created)
        )

        sections[.mentions] = BoardSection(
            items: oldestFirst(mentions.hits.map { mentionItem($0, now: now) }),
            truncation: mentions.truncation
        )

        let covered = reviewIDs.union(mentions.hits.map(\.nodeID))
        var guesses = followUps.map {
            FollowUpFinder.followUps(in: $0, mine: settled, excluding: covered, me: me, now: now)
        } ?? []
        // A release too long to read through: my commits may be further back than Dottie looked.
        guesses += openReleases
            .filter { !covered.contains($0.id ?? "") && ReleaseFinder.standing(of: $0, me: me) == .unsure }
            .map(unsureRelease)
        if followUps != nil || !guesses.isEmpty {
            sections[.maybe] = BoardSection(
                items: stablySorted(guesses.map(maybeItem)) { $0.since > $1.since },
                truncation: followUps.flatMap(truncation(of:))
            )
        }

        // Hidden items leave every list, the ranking and the counts.
        var hiddenIDs = Set<String>()
        var ownerLogins: [String] = []
        for kind in SectionKind.allCases {
            guard var section = sections[kind] else { continue }
            // Guesses can come from anywhere the user once commented; they don't make an owner theirs.
            for item in section.items where kind != .maybe {
                if let owner = item.repo.split(separator: "/").first.map(String.init), !ownerLogins.contains(owner) {
                    ownerLogins.append(owner)
                }
            }
            section.items.removeAll { item in
                guard let stamp = hideStamps[item.id], stamp == item.hideStamp else { return false }
                hiddenIDs.insert(item.id)
                return true
            }
            sections[kind] = section
        }

        for kind in Set(pins.map(\.kind)) {
            guard var items = sections[kind]?.items else { continue }
            for index in items.indices where pins.contains(where: { $0.isFor(items[index]) }) {
                items[index].isPinned = true
            }
            sections[kind]?.items = items.filter(\.isPinned) + items.filter { !$0.isPinned }
        }

        var board = Board(login: me, sections: sections, hiddenIDs: hiddenIDs, ownerLogins: ownerLogins)
        board.waitingCount = SectionKind.allCases
            .filter(\.countsAsWaiting)
            .reduce(0) { $0 + board.count(for: $1) }
        board.picks = picks(for: board, now: now)
        // Added after the ranking: a pin that outlived its place on the list is nothing to act on.
        keep(pins, on: &board)
        return board
    }

    private static func keep(_ pins: [Pin], on board: inout Board) {
        for kind in SectionKind.allCases {
            let present = board.items(in: kind)
            let kept = pins.filter { pin in
                pin.kind == kind && !board.hiddenIDs.contains(pin.id) && !present.contains(where: pin.isFor)
            }
            guard !kept.isEmpty else { continue }
            let leftovers = kept.map { pin in
                pin.keptItem(nowIn: SectionKind.allCases.first { other in
                    other != kind && board.items(in: other).contains { $0.id == pin.id }
                })
            }
            let pinned = present.filter(\.isPinned)
            board.sections[kind, default: BoardSection()].items =
                pinned + leftovers + present.filter { !$0.isPinned }
        }
    }

    // MARK: - Ranking

    /// A higher score comes first. Waiting adds to it day by day, up to a cap: a review request
    /// passes a reviewer's open comments after a day, a pull request that's ready to merge after
    /// two and a half days, a mention after five, and a team request never passes any of them.
    private enum Score {
        static let merge: Double = 95
        /// Reviewers are in the middle of it and often an answer is all that's left before the merge.
        static let answer: Double = 85
        static let review: Double = 80
        static let changesRequested: Double = 80
        static let broken: Double = 72
        static let mention: Double = 65
        static let teamReview: Double = 35
        /// Enough to put anything on a release branch above everything else.
        static let releaseBoost: Double = 100

        static func aged(
            _ base: Double,
            for item: BoardItem,
            now: Date,
            perDay: Double = 6,
            cap: Double = 40
        ) -> Double {
            base + min(Age.days(from: item.since, to: now) * perDay, cap)
        }
    }

    private static func picks(for board: Board, now: Date) -> [Pick] {
        func wait(_ item: BoardItem) -> String {
            Age.text(from: item.since, to: now)
        }

        var scored = board.countedItems(in: .ready).map {
            pick($0, score: Score.merge, verb: "Merge", reason: mergeReason($0))
        }
        scored += board.items(in: .reviewDirect).filter { !$0.isDraft }.map { item in
            pick(
                item,
                score: Score.aged(Score.review, for: item, now: now),
                verb: "Review",
                reason: item.carriesMyChanges
                    ? "Your changes are in it, open for \(wait(item))."
                    : "\(item.author) has been waiting \(wait(item))."
            )
        }
        scored += board.items(in: .needsAuthor).map { item in
            if let state = item.state, state.needsOnlyAnswers {
                return pick(item, score: Score.answer, verb: "Answer", reason: answerReason(state))
            }
            return pick(
                item,
                score: item.state?.hasChangesRequested == true ? Score.changesRequested : Score.broken,
                verb: "Fix",
                reason: sentence((item.state?.reasons ?? []).joined(separator: ", "))
            )
        }
        scored += board.items(in: .mentions).map { item in
            pick(
                item,
                score: Score.aged(Score.mention, for: item, now: now),
                verb: "Reply",
                reason: "\(item.author) mentioned you, \(wait(item)) without a reply."
            )
        }
        scored += board.items(in: .reviewTeam).filter { !$0.isDraft }.map { item in
            pick(
                item,
                score: Score.aged(Score.teamReview, for: item, now: now, perDay: 3, cap: 20),
                verb: "Take a look",
                reason: "Requested from your team, waiting \(wait(item))."
            )
        }

        if scored.isEmpty {
            // An issue with a pull request already open for it has been picked up.
            return board.items(in: .assigned).filter { !$0.isInProgress }.prefix(fallbackPickLimit).map { item in
                Pick(item: item, score: 0, verb: "Pick up", reason: "Assigned to you, last activity \(wait(item)) ago.")
            }
        }

        let ranked = stablySorted(scored) { left, right in
            left.score != right.score ? left.score > right.score : left.item.since < right.item.since
        }
        return Array(ranked.prefix(pickLimit))
    }

    private static func pick(_ item: BoardItem, score: Double, verb: String, reason: String) -> Pick {
        switch item.target {
        case .intoRelease(let branch):
            Pick(item: item, score: score + Score.releaseBoost, verb: verb, reason: "Goes into \(branch). \(reason)")
        case .fromRelease:
            Pick(item: item, score: score + Score.releaseBoost, verb: verb, reason: "A release. \(reason)")
        default:
            Pick(item: item, score: score, verb: verb, reason: reason)
        }
    }

    private static func answerReason(_ state: PRState) -> String {
        let one = state.openCommentCount == 1
        let comments = "\(state.openCommentCount) \(one ? "comment" : "comments") "
            + "from \(Person.list(of: state.commenters))"
        if state.isApproved {
            return "Approved, with \(comments) to answer first."
        }
        return "\(comments) \(one ? "is" : "are") waiting for your answer."
    }

    private static func mergeReason(_ item: BoardItem) -> String {
        let approval = (item.state?.approvals ?? 0) > 1 ? "\(item.state?.approvals ?? 0) approvals" : "Approved"
        let start = item.state?.hasPassingChecks == true ? "\(approval) and checks passed." : "\(approval)."
        if let who = item.state?.approvalNoteAuthor {
            return "\(start) \(who) left a note with the approval."
        }
        if case .branch(let name) = item.target {
            return "\(start) Merges into \(name)."
        }
        if item.state?.isBehind == true {
            return "\(start) Update the branch, then merge."
        }
        switch item.state?.unresolvedThreadCount ?? 0 {
        case 0: return "\(start) Just hit merge."
        case 1: return "\(start) 1 thread is still open."
        case let open: return "\(start) \(open) threads are still open."
        }
    }

    // MARK: - Items

    private static func reviewItem(
        _ pr: PullRequestNode,
        kind: SectionKind,
        me: String,
        now: Date,
        priorityBranchPrefix: String,
        carriesMyChanges: Bool = false
    ) -> BoardItem {
        let state = PRState(pr)
        let since = requestDate(of: pr, me: me)
        let isDraft = pr.isDraft == true

        var labels: [ItemLabel] = []
        if carriesMyChanges { labels.append(ItemLabel(text: "your changes are in it")) }
        if isDraft { labels.append(ItemLabel(text: "draft")) }
        labels += state.faults.map { ItemLabel(text: $0, isAlert: true) }

        var item = item(
            for: pr, kind: kind, since: since, labels: labels, state: state,
            target: MergeTarget(pr, priorityBranchPrefix: priorityBranchPrefix)
        )
        item.carriesMyChanges = carriesMyChanges
        item.isLate = kind.marksLate && !isDraft && now.timeIntervalSince(since) >= lateAfter
        return item
    }

    static func requestDate(of pr: PullRequestNode, me: String) -> Date {
        let events = (pr.timelineItems?.items ?? []).filter { $0.createdAt != nil }
        let mine = events.filter { Login.isSame($0.requestedReviewer?.login, as: me) }
        return mine.compactMap(\.createdAt).max()
            ?? events.compactMap(\.createdAt).max()
            ?? pr.createdAt
            ?? .distantPast
    }

    private static func readyItem(_ pr: PullRequestNode, state: PRState, target: MergeTarget) -> BoardItem {
        var labels = [ItemLabel(text: state.approvalLabel)]
        if state.hasPassingChecks { labels.append(ItemLabel(text: "checks passed")) }
        if state.isBehind { labels.append(ItemLabel(text: "branch out of date")) }
        if let who = state.approvalNoteAuthor { labels.append(ItemLabel(text: "note from \(who)")) }
        appendUnresolved(state, to: &labels)
        return item(for: pr, kind: .ready, since: lastActivity(pr), labels: labels, state: state, target: target)
    }

    private static func needsAuthorItem(
        _ pr: PullRequestNode,
        state: PRState,
        target: MergeTarget,
        feedback: Feedback?
    ) -> BoardItem {
        var labels = state.reasons.map { ItemLabel(text: $0, isAlert: true) }
        if state.isApproved { labels.append(ItemLabel(text: state.approvalLabel)) }
        appendUnresolved(state, to: &labels)
        // With nothing else wrong, the wait is the reviewer's, counted from the oldest open comment.
        let since = state.needsOnlyAnswers ? feedback?.commentsSince ?? lastActivity(pr) : lastActivity(pr)
        var item = item(for: pr, kind: .needsAuthor, since: since, labels: labels, state: state, target: target)
        if let said = feedback?.remarks.last(where: { $0.text != nil }), let text = said.text {
            item.quote = "\(said.author): \(text)"
        }
        return item
    }

    private static func withReviewersItem(
        _ pr: PullRequestNode,
        state: PRState,
        target: MergeTarget,
        now: Date
    ) -> BoardItem {
        var labels: [ItemLabel] = []
        if state.isInMergeQueue {
            labels.append(ItemLabel(text: "in the merge queue"))
        } else if !state.hasEnoughApprovals {
            labels.append(ItemLabel(text: "\(state.approvals) of \(state.approvalsWanted) approvals"))
            if state.hasPendingChecks { labels.append(ItemLabel(text: "checks running")) }
        } else if state.isApproved && state.hasPendingChecks {
            labels.append(ItemLabel(text: "approved, checks running"))
        } else if state.isApproved {
            labels.append(ItemLabel(text: "approved, blocked by a branch rule"))
        } else if state.hasPendingChecks {
            labels.append(ItemLabel(text: "checks running"))
        }
        if !state.reviewers.isEmpty {
            let names = state.reviewers.prefix(3).joined(separator: ", ")
            let more = state.reviewers.count > 3 ? " and others" : ""
            labels.append(ItemLabel(text: "waiting on \(names)\(more)"))
        } else if !state.isApproved && !state.isReviewed {
            labels.append(ItemLabel(text: "no reviewer"))
        } else if !state.hasEnoughApprovals {
            labels.append(ItemLabel(text: "nobody else is asked"))
        }
        let since = lastActivity(pr)
        if now.timeIntervalSince(since) >= nudgeAfter {
            labels.append(ItemLabel(text: "idle, worth a nudge"))
        }
        appendUnresolved(state, to: &labels)
        return item(for: pr, kind: .withReviewers, since: since, labels: labels, state: state, target: target)
    }

    private static func draftItem(_ pr: PullRequestNode, state: PRState, target: MergeTarget) -> BoardItem {
        let labels = state.faults.map { ItemLabel(text: $0, isAlert: true) }
        return item(for: pr, kind: .drafts, since: lastActivity(pr), labels: labels, state: state, target: target)
    }

    private static func assignedItem(_ issue: IssueNode) -> BoardItem {
        let names = (issue.labels?.items ?? []).compactMap(\.name).prefix(2)
        return item(for: issue, kind: .assigned, labels: names.map { ItemLabel(text: $0) })
    }

    /// The pull request that will close an issue: an open one if there is any, else a merged one
    /// whose issue stays open until the change reaches the default branch.
    private static func closingPullRequestLabel(_ issue: IssueNode) -> (label: ItemLabel, isOpen: Bool)? {
        let pulls = (issue.pulls?.items ?? []).filter { $0.number != nil }
        if let open = pulls.first(where: { $0.state == "OPEN" }), let number = open.number {
            return (ItemLabel(text: open.isDraft == true ? "draft PR #\(number)" : "in PR #\(number)"), true)
        }
        if let merged = pulls.last(where: { $0.state == "MERGED" }), let number = merged.number {
            return (ItemLabel(text: "PR #\(number) merged"), false)
        }
        return nil
    }

    private static func assignedPullRequestItem(_ pr: PullRequestNode, priorityBranchPrefix: String) -> BoardItem {
        var labels = [ItemLabel(text: "pull request")]
        if pr.isDraft == true { labels.append(ItemLabel(text: "draft")) }
        if PRState(pr).isApproved { labels.append(ItemLabel(text: "approved")) }
        return item(
            for: pr, kind: .assigned, since: lastActivity(pr), labels: labels, state: nil,
            target: MergeTarget(pr, priorityBranchPrefix: priorityBranchPrefix)
        )
    }

    private static func unsureRelease(_ pr: PullRequestNode) -> FollowUp {
        FollowUpFinder.followUp(
            for: pr,
            id: pr.id ?? "",
            since: pr.createdAt ?? pr.updatedAt ?? .distantPast,
            reason: "An open release, too long to tell whether your changes are in it."
        )
    }

    private static func maybeItem(_ followUp: FollowUp) -> BoardItem {
        BoardItem(
            id: followUp.nodeID + HiddenItems.maybeSuffix,
            kind: .maybe,
            title: followUp.title,
            url: followUp.url,
            repo: followUp.repo,
            number: followUp.number,
            author: followUp.author,
            since: followUp.since,
            updatedAt: followUp.updatedAt,
            quote: followUp.quote,
            reason: followUp.reason
        )
    }

    private static func createdItem(_ issue: IssueNode) -> BoardItem {
        let assignees = (issue.assignees?.items ?? []).compactMap(\.login)
        let text = assignees.isEmpty ? "unassigned" : "assigned to " + assignees.joined(separator: ", ")
        return item(for: issue, kind: .created, labels: [ItemLabel(text: text)])
    }

    private static func mentionItem(_ hit: MentionHit, now: Date) -> BoardItem {
        BoardItem(
            id: hit.nodeID + HiddenItems.mentionSuffix,
            kind: .mentions,
            title: hit.title,
            url: hit.url.flatMap(URL.init(string:)),
            repo: hit.repo,
            number: hit.number,
            author: hit.who,
            since: hit.since,
            updatedAt: hit.updatedAt,
            labels: hit.count > 1 ? [ItemLabel(text: "\(hit.count) mentions")] : [],
            isLate: now.timeIntervalSince(hit.since) >= lateAfter,
            quote: hit.quote
        )
    }

    private static func item(
        for pr: PullRequestNode,
        kind: SectionKind,
        since: Date,
        labels: [ItemLabel],
        state: PRState?,
        target: MergeTarget
    ) -> BoardItem {
        // Where it merges comes first: it changes how to read everything after it.
        var labels = labels
        if let targetLabel = target.label(readyToMerge: kind == .ready) {
            labels.insert(ItemLabel(text: targetLabel), at: 0)
        }
        return BoardItem(
            id: pr.id ?? "",
            kind: kind,
            title: pr.shownTitle,
            url: pr.link,
            repo: pr.repoName,
            number: pr.shownNumber,
            author: pr.authorLogin,
            since: since,
            updatedAt: pr.updatedAt,
            labels: labels,
            isDraft: pr.isDraft == true,
            target: target,
            state: state
        )
    }

    private static func item(for issue: IssueNode, kind: SectionKind, labels: [ItemLabel]) -> BoardItem {
        let pr = closingPullRequestLabel(issue)
        return BoardItem(
            id: issue.id ?? "",
            kind: kind,
            title: issue.shownTitle,
            url: issue.link,
            repo: issue.repoName,
            number: issue.shownNumber,
            author: issue.authorLogin,
            since: issue.updatedAt ?? issue.createdAt ?? .distantPast,
            updatedAt: issue.updatedAt,
            labels: (pr.map { [$0.label] } ?? []) + labels,
            isInProgress: pr?.isOpen == true
        )
    }

    // MARK: - Helpers

    private static func lastActivity(_ pr: PullRequestNode) -> Date {
        pr.updatedAt ?? pr.createdAt ?? .distantPast
    }

    private static func appendUnresolved(_ state: PRState, to labels: inout [ItemLabel]) {
        if let text = state.unresolvedLabel {
            labels.append(ItemLabel(text: text))
        }
    }

    private static func truncation<Node>(of search: SearchResult<Node>?) -> Truncation? {
        guard let search else { return nil }
        return Truncation(shown: search.items.count, total: search.issueCount)
    }

    private static func truncation(of followUps: FollowUpsData) -> Truncation? {
        let reviewed = followUps.reviewed, involved = followUps.involved, talked = followUps.talked
        return Truncation(
            shown: (reviewed?.items.count ?? 0) + (involved?.items.count ?? 0) + (talked?.items.count ?? 0),
            total: (reviewed?.total ?? 0) + (involved?.total ?? 0) + (talked?.total ?? 0)
        )
    }

    private static func stackKey(repo: String, number: Int) -> String {
        "\(repo)#\(number)"
    }

    /// Keeps the first of each. A node without an id is the empty object GitHub returns
    /// for an item the token cannot see.
    private static func unique<Node>(_ nodes: [Node], id: KeyPath<Node, String?>) -> [Node] {
        var seen = Set<String>()
        return nodes.filter { node in
            guard let value = node[keyPath: id], !value.isEmpty else { return false }
            return seen.insert(value).inserted
        }
    }

    /// `sorted` doesn't promise to keep equal elements in their order, so the position breaks ties.
    private static func stablySorted<Element>(
        _ items: [Element],
        by comesFirst: (Element, Element) -> Bool
    ) -> [Element] {
        items.enumerated()
            .sorted { left, right in
                if comesFirst(left.element, right.element) { return true }
                if comesFirst(right.element, left.element) { return false }
                return left.offset < right.offset
            }
            .map(\.element)
    }

    private static func oldestFirst(_ items: [BoardItem]) -> [BoardItem] {
        stablySorted(items) { $0.since < $1.since }
    }

    /// Orders stacked pull requests by how many of my own pull requests sit under each.
    private static func bottomUp(_ items: [BoardItem], parents: [String: Int]) -> [BoardItem] {
        func depth(_ item: BoardItem) -> Int {
            var depth = 0
            var number = item.number
            // The cap only guards against a loop in bad data.
            while let parent = parents[stackKey(repo: item.repo, number: number)], depth < 50 {
                depth += 1
                number = parent
            }
            return depth
        }
        return stablySorted(items) { depth($0) < depth($1) }
    }

    private static func releaseFirst(_ items: [BoardItem]) -> [BoardItem] {
        items.filter(\.isRelease) + items.filter { !$0.isRelease }
    }

    private static func sentence(_ text: String) -> String {
        guard let first = text.first else { return text }
        return first.uppercased() + text.dropFirst() + "."
    }
}
