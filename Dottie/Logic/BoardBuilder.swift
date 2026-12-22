import Foundation

nonisolated enum BoardBuilder {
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
        let itemBuilder = ItemBuilder(me: me, now: now, priorityBranchPrefix: priorityBranchPrefix)

        let reviews = reviews(in: data, releases: releases, itemBuilder: itemBuilder)
        let ownPullRequests = ownPullRequests(
            in: data, followUps: followUps, twoApprovalIDs: twoApprovalIDs, itemBuilder: itemBuilder
        )
        let issues = issues(in: data, followUps: followUps, reviewIDs: reviews.ids, itemBuilder: itemBuilder)

        var sections: [SectionKind: BoardSection] = [
            .reviewDirect: reviews.direct,
            .reviewTeam: reviews.team,
            .ready: ownPullRequests.ready,
            .needsAuthor: ownPullRequests.needsAuthor,
            .withReviewers: ownPullRequests.withReviewers,
            .drafts: ownPullRequests.drafts,
            .assigned: issues.assigned,
            .created: issues.created,
            .mentions: BoardSection(
                items: oldestFirst(mentions.hits.map(itemBuilder.mentionItem)),
                truncation: mentions.truncation
            ),
        ]
        sections[.maybe] = guesses(
            in: followUps,
            settled: ownPullRequests.settled,
            openReleases: reviews.openReleases,
            excluding: reviews.ids.union(mentions.hits.map(\.nodeID)),
            itemBuilder: itemBuilder
        )

        let ownerLogins = ownerLogins(in: sections)
        // Hidden items leave every list, the ranking and the counts.
        let hiddenIDs = removeHiddenItems(from: &sections, hideStamps: hideStamps)
        movePinnedItemsFirst(pins, in: &sections)

        var board = Board(login: me, sections: sections, hiddenIDs: hiddenIDs, ownerLogins: ownerLogins)
        board.waitingCount = SectionKind.allCases
            .filter(\.countsAsWaiting)
            .reduce(0) { $0 + board.count(for: $1) }
        board.picks = Ranking.picks(for: board, now: now)
        // Added after the ranking: a pin that outlived its place on the list is nothing to act on.
        keep(pins, on: &board)
        return board
    }

    // MARK: - Sections

    private struct Reviews {
        var direct: BoardSection
        var team: BoardSection
        var ids: Set<String>
        var openReleases: [PullRequestNode]
    }

    private static func reviews(
        in data: BoardData,
        releases: [PullRequestNode],
        itemBuilder: ItemBuilder
    ) -> Reviews {
        let direct = (data.direct?.items ?? []).uniqued(by: \.id)
        let asked = Set(direct.compactMap(\.id))
        // A release with my commits in it is a review nobody asked for by name, and the most urgent one.
        let openReleases = releases.uniqued(by: \.id).filter { !asked.contains($0.shownID) }
        let myReleases = openReleases.filter { ReleaseFinder.standing(of: $0, me: itemBuilder.me) == .needsReview }
        let directIDs = asked.union(myReleases.compactMap(\.id))
        // A request addressed to me wins over the same pull request requested from my team.
        let team = (data.anyone?.items ?? []).uniqued(by: \.id).filter { !directIDs.contains($0.shownID) }

        let directItems = direct.map { itemBuilder.reviewItem($0, kind: .reviewDirect) }
            + myReleases.map { itemBuilder.reviewItem($0, kind: .reviewDirect, carriesMyChanges: true) }
        let teamItems = team.map { itemBuilder.reviewItem($0, kind: .reviewTeam) }
        return Reviews(
            direct: BoardSection(
                items: releaseFirst(oldestFirst(directItems)),
                truncation: truncation(of: data.direct)
            ),
            team: BoardSection(
                items: releaseFirst(oldestFirst(teamItems)),
                truncation: truncation(of: data.anyone)
            ),
            ids: directIDs.union(team.compactMap(\.id)),
            openReleases: openReleases
        )
    }

    private struct OwnPullRequests {
        var ready: BoardSection
        var needsAuthor: BoardSection
        var withReviewers: BoardSection
        var drafts: BoardSection
        var settled: [(pr: PullRequestNode, feedback: Feedback)]
    }

    private static func ownPullRequests(
        in data: BoardData,
        followUps: FollowUpsData?,
        twoApprovalIDs: Set<String>,
        itemBuilder: ItemBuilder
    ) -> OwnPullRequests {
        let me = itemBuilder.me
        // What reviewers said on my pull requests comes with the follow-ups.
        // Without a login there is no telling their words from mine.
        var activity: [String: PullRequestNode] = [:]
        for pr in followUps?.mine?.items ?? [] where !me.isEmpty {
            if let id = pr.id { activity[id] = pr }
        }

        var ready: [BoardItem] = []
        var needsAuthor: [BoardItem] = []
        var withReviewers: [BoardItem] = []
        var drafts: [BoardItem] = []
        var settled: [(pr: PullRequestNode, feedback: Feedback)] = []
        var parents: [String: Int] = [:]
        for pr in (data.mine?.items ?? []).uniqued(by: \.id) {
            let id = pr.shownID
            let feedback = activity[id].map { Feedback($0, me: me) }
            let state = PRState(pr, feedback: feedback, approvalsWanted: twoApprovalIDs.contains(id) ? 2 : 1)
            if case .stacked(let parent) = itemBuilder.target(of: pr) {
                parents[stackKey(repo: pr.repoName, number: pr.shownNumber)] = parent
            }
            if pr.isDraft == true {
                drafts.append(itemBuilder.draftItem(pr, state: state))
            } else if state.needsAuthor {
                needsAuthor.append(itemBuilder.needsAuthorItem(pr, state: state, feedback: feedback))
            } else {
                if state.isReadyToMerge {
                    ready.append(itemBuilder.readyItem(pr, state: state))
                } else {
                    withReviewers.append(itemBuilder.withReviewersItem(pr, state: state))
                }
                if let feedback { settled.append((pr, feedback)) }
            }
        }

        let truncation = truncation(of: data.mine)
        return OwnPullRequests(
            // What can merge now comes first; a stack follows from the bottom up, the order it can merge in.
            ready: BoardSection(
                items: releaseFirst(ready.filter { !$0.mergesAfterParent })
                    + bottomUp(ready.filter(\.mergesAfterParent), parents: parents),
                truncation: truncation
            ),
            needsAuthor: BoardSection(items: releaseFirst(needsAuthor), truncation: truncation),
            withReviewers: BoardSection(items: releaseFirst(oldestFirst(withReviewers)), truncation: truncation),
            drafts: BoardSection(items: drafts, truncation: truncation),
            settled: settled
        )
    }

    private static func issues(
        in data: BoardData,
        followUps: FollowUpsData?,
        reviewIDs: Set<String>,
        itemBuilder: ItemBuilder
    ) -> (assigned: BoardSection, created: BoardSection) {
        // An issue assigned to me and created by me shows only under assigned.
        let assigned = (data.assigned?.items ?? []).uniqued(by: \.id)
        let assignedIDs = Set(assigned.compactMap(\.id))
        let created = (data.created?.items ?? []).uniqued(by: \.id).filter { !assignedIDs.contains($0.shownID) }
        // Pull requests someone else opened and assigned to me sit with the assigned issues,
        // unless a review request already puts them on the board.
        let followed = ((followUps?.involved?.items ?? []) + (followUps?.reviewed?.items ?? [])).uniqued(by: \.id)
        let assignedPullRequests = followed.filter { pr in
            !reviewIDs.contains(pr.shownID)
                && (pr.assignees?.items ?? []).contains { Login.isSame($0.login, as: itemBuilder.me) }
        }
        return (
            assigned: BoardSection(
                items: assignedPullRequests.map(itemBuilder.assignedPullRequestItem)
                    + assigned.map(itemBuilder.assignedItem),
                truncation: truncation(of: data.assigned)
            ),
            created: BoardSection(
                items: created.map(itemBuilder.createdItem),
                truncation: truncation(of: data.created)
            )
        )
    }

    private static func guesses(
        in followUps: FollowUpsData?,
        settled: [(pr: PullRequestNode, feedback: Feedback)],
        openReleases: [PullRequestNode],
        excluding covered: Set<String>,
        itemBuilder: ItemBuilder
    ) -> BoardSection? {
        let me = itemBuilder.me
        var guesses = followUps.map {
            FollowUpFinder.followUps(in: $0, mine: settled, excluding: covered, me: me, now: itemBuilder.now)
        } ?? []
        // A release too long to read through: my commits may be further back than Dottie looked.
        guesses += openReleases
            .filter { !covered.contains($0.shownID) && ReleaseFinder.standing(of: $0, me: me) == .unsure }
            .map(itemBuilder.unsureReleaseItem)
        guard followUps != nil || !guesses.isEmpty else { return nil }
        return BoardSection(
            items: guesses.stablySorted { $0.since > $1.since },
            truncation: followUps.flatMap(truncation(of:))
        )
    }

    // MARK: - Hidden and pinned items

    private static func ownerLogins(in sections: [SectionKind: BoardSection]) -> [String] {
        // Guesses can come from anywhere the user once commented; they don't make an owner theirs.
        SectionKind.allCases
            .filter { $0 != .maybe }
            .flatMap { sections[$0]?.items ?? [] }
            .compactMap { $0.repo.split(separator: "/").first.map(String.init) }
            .uniqued { $0 }
    }

    private static func removeHiddenItems(
        from sections: inout [SectionKind: BoardSection],
        hideStamps: [String: Date]
    ) -> Set<String> {
        var hiddenIDs = Set<String>()
        for kind in SectionKind.allCases {
            sections[kind]?.items.removeAll { item in
                guard let stamp = hideStamps[item.id], stamp == item.hideStamp else { return false }
                hiddenIDs.insert(item.id)
                return true
            }
        }
        return hiddenIDs
    }

    private static func movePinnedItemsFirst(_ pins: [Pin], in sections: inout [SectionKind: BoardSection]) {
        for kind in Set(pins.map(\.kind)) {
            guard var items = sections[kind]?.items else { continue }
            for index in items.indices where pins.contains(where: { $0.isFor(items[index]) }) {
                items[index].isPinned = true
            }
            sections[kind]?.items = items.filter(\.isPinned) + items.filter { !$0.isPinned }
        }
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

    // MARK: - Helpers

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

    private static func oldestFirst(_ items: [BoardItem]) -> [BoardItem] {
        items.stablySorted { $0.since < $1.since }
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
        return items.stablySorted { depth($0) < depth($1) }
    }

    private static func releaseFirst(_ items: [BoardItem]) -> [BoardItem] {
        items.filter(\.isRelease) + items.filter { !$0.isRelease }
    }
}
