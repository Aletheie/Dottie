import AppKit
import Observation

@Observable
final class AppModel {
    static let shared: AppModel = {
        #if DEBUG
        // Launched with -demo, the app shows the preview data and never talks to GitHub.
        if ProcessInfo.processInfo.arguments.contains("-demo") { return PreviewData.model() }
        #endif
        return AppModel()
    }()

    // MARK: State the views read

    private(set) var board = Board.empty
    private var lastUpdated: Date?
    private(set) var isLoading = false
    private(set) var error: GitHubError?
    private(set) var warnings: [String] = []
    /// The clock the rows measure waiting times against. It moves once a minute, so they redraw.
    private(set) var now = Date()
    private(set) var owners: [RepositoryOwner] = []
    private(set) var hasLoadedOwners = false
    private(set) var ownersWarning: String?
    private(set) var launchesAtLogin = false
    private(set) var loginItemWarning: String?
    private(set) var notificationsDenied = false
    private(set) var notes: [Note] = []
    private(set) var pins: [Pin] = []

    var selectedSection = SectionKind.start {
        didSet {
            if selectedSection != oldValue { selectedItemID = nil }
        }
    }

    var selectedItemID: BoardItem.ID?
    var filter = ""
    /// The model can't reach into a window, so it counts its requests and the views watch the counters.
    private(set) var filterFocusRequests = 0
    private(set) var windowRequests = 0

    var hasData: Bool { boardData != nil }

    // MARK: Settings

    var refreshInterval: RefreshInterval {
        didSet {
            guard refreshInterval != oldValue else { return }
            preferences?.refreshInterval = refreshInterval
            scheduleAutoRefresh()
        }
    }

    var notificationsEnabled: Bool {
        didSet {
            guard notificationsEnabled != oldValue else { return }
            preferences?.notificationsEnabled = notificationsEnabled
            if notificationsEnabled {
                Task { await prepareNotifications() }
            }
        }
    }

    var scope: OwnerScope {
        didSet {
            guard scope != oldValue else { return }
            preferences?.scope = scope
            // Nothing from the previous scope may stay on screen under the new one's name,
            // be announced as new, or survive a failed request.
            knownAlertIDs = nil
            boardData = nil
            mentions = MentionsResult()
            followUps = nil
            releases = []
            board = .empty
            error = nil
            warnings = []
            lastUpdated = nil
            selectedItemID = nil
            updateDockBadge()
            Task { await refresh() }
        }
    }

    private(set) var priorityBranchPrefix: String {
        didSet {
            guard priorityBranchPrefix != oldValue else { return }
            preferences?.priorityBranchPrefix = priorityBranchPrefix
            // The open releases found for the old name say nothing about the new one.
            releases = []
            rebuild()
            Task { await refresh() }
        }
    }

    func setPriorityBranchPrefix(_ text: String) {
        priorityBranchPrefix = PriorityBranch.normalized(text)
    }

    var showsMaybe: Bool {
        didSet {
            guard showsMaybe != oldValue else { return }
            preferences?.showsMaybe = showsMaybe
            if !showsMaybe {
                if selectedSection == .maybe { selectedSection = .start }
                if let selectedItemID, board.item(withID: selectedItemID)?.isUncertain == true {
                    self.selectedItemID = nil
                }
            }
        }
    }

    var showsNotes: Bool {
        didSet {
            guard showsNotes != oldValue else { return }
            preferences?.showsNotes = showsNotes
        }
    }

    /// "owner/name" for a bare "#123" in a note. Empty leaves the choice to the board.
    private(set) var notesRepository: String {
        didSet {
            guard notesRepository != oldValue else { return }
            preferences?.notesRepository = notesRepository
        }
    }

    func setNotesRepository(_ text: String) {
        notesRepository = text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    // MARK: Internals

    @ObservationIgnored private let client: GitHubClient?
    @ObservationIgnored private let preferences: Preferences?
    private var boardData: BoardData?
    @ObservationIgnored private var mentions = MentionsResult()
    @ObservationIgnored private var followUps: FollowUpsData?
    @ObservationIgnored private var releases: [PullRequestNode] = []
    @ObservationIgnored private var hideStamps: [String: Date] = [:]
    @ObservationIgnored private var twoApprovalIDs: Set<String> = []
    @ObservationIgnored private var lastAttempt: Date?
    /// Direct reviews and mentions seen by the previous refresh. Nil until the first one,
    /// which only sets the baseline.
    @ObservationIgnored private var knownAlertIDs: Set<String>?
    @ObservationIgnored private var handledWindowRequests = 0
    @ObservationIgnored private let clock: () -> Date
    @ObservationIgnored private var refreshTimer: Task<Void, Never>?
    /// Coming back to the app refreshes it, unless it asked GitHub this recently.
    private static let activationRefreshGap: TimeInterval = 5 * 60

    private convenience init() {
        let inert = AppEnvironment.isInert
        self.init(client: inert ? nil : GitHubClient(), preferences: inert ? nil : Preferences())
        guard !inert else { return }
        launchesAtLogin = LoginItem.isEnabled
        notes = Notes.pruned(NotesFile.load(), now: clock())
        if let cache = BoardCache.load(), cache.scope == scope {
            boardData = cache.board
            mentions = cache.mentions
            followUps = cache.followUps
            releases = cache.priorityBranch == priorityBranchPrefix ? cache.releases : []
            lastUpdated = cache.savedAt
            rebuild()
        }
    }

    private init(client: GitHubClient?, preferences: Preferences?, clock: @escaping () -> Date = Date.init) {
        self.client = client
        self.preferences = preferences
        self.clock = clock
        refreshInterval = preferences?.refreshInterval ?? .standard
        notificationsEnabled = preferences?.notificationsEnabled ?? true
        scope = preferences?.scope ?? .all
        showsMaybe = preferences?.showsMaybe ?? true
        priorityBranchPrefix = PriorityBranch.normalized(
            preferences?.priorityBranchPrefix ?? PriorityBranch.defaultPrefix
        )
        hideStamps = preferences?.hideStamps ?? [:]
        twoApprovalIDs = preferences?.twoApprovalIDs ?? []
        pins = preferences?.pins ?? []
        showsNotes = preferences?.showsNotes ?? false
        notesRepository = preferences?.notesRepository ?? ""
    }

    // MARK: Lifecycle

    func start() {
        guard client != nil else { return }
        updateDockBadge()
        scheduleAutoRefresh()
        Task { [weak self] in
            while true {
                try? await Task.sleep(for: .seconds(60))
                self?.rebuild()
                self?.removeExpiredNotes()
            }
        }
        // The launch refresh below covers the activation that follows right after launch.
        lastAttempt = clock()
        Task {
            if notificationsEnabled { await prepareNotifications() }
            await refresh()
        }
    }

    func appDidBecomeActive() {
        guard client != nil else { return }
        launchesAtLogin = LoginItem.isEnabled
        if let lastAttempt, clock().timeIntervalSince(lastAttempt) < Self.activationRefreshGap { return }
        Task { await refresh() }
    }

    private func scheduleAutoRefresh() {
        refreshTimer?.cancel()
        refreshTimer = nil
        guard client != nil, let interval = refreshInterval.duration else { return }
        refreshTimer = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: interval)
                guard !Task.isCancelled else { return }
                await self?.refresh()
            }
        }
    }

    // MARK: Refresh

    func refresh() async {
        guard let client, !isLoading else { return }
        isLoading = true
        defer { isLoading = false }

        // Loads again when the organization filter or the high-priority branch changed
        // while the answer was on its way.
        var loadedScope: OwnerScope
        var loadedPrefix: String
        repeat {
            loadedScope = scope
            loadedPrefix = priorityBranchPrefix
            await load(loadedScope, with: client)
        } while loadedScope != scope || loadedPrefix != priorityBranchPrefix
    }

    private func load(_ requestedScope: OwnerScope, with client: GitHubClient) async {
        lastAttempt = clock()
        let requestedPrefix = priorityBranchPrefix
        let queries = SearchQueries(scope: requestedScope)
        async let boardAnswer = Self.attempt { () throws(GitHubError) in try await client.board(matching: queries) }
        async let mentionsAnswer = Self.attempt { () throws(GitHubError) in
            try await client.mentions(matching: queries)
        }
        async let followUpsAnswer = Self.followUpsAndReleases(
            from: client, matching: queries, priorityBranchPrefix: requestedPrefix
        )
        let (boardResult, mentionsResult, extras) = await (boardAnswer, mentionsAnswer, followUpsAnswer)
        let (followUpsResult, releasesResult) = extras

        // These answers belong to a scope that's no longer selected.
        guard requestedScope == scope else { return }

        let fetched: Fetched<BoardData>
        switch boardResult {
        case .success(let answer):
            fetched = answer
        case .failure(let failure):
            // Whatever was on screen stays there.
            error = failure
            return
        }
        error = nil
        boardData = fetched.data

        var newWarnings: [String] = []
        func warn(leftOut warning: String?) {
            guard let warning else { return }
            let text = "GitHub left some parts out: \(warning)"
            if !newWarnings.contains(text) { newWarnings.append(text) }
        }
        warn(leftOut: fetched.warning)

        var mentionsLoaded = false
        switch mentionsResult {
        case .success(let found):
            mentionsLoaded = true
            mentions = MentionFinder.result(in: found.data, me: fetched.data.viewer?.login ?? "")
            warn(leftOut: found.warning)
        case .failure(let failure):
            newWarnings.append("Couldn't load mentions (\(failure.shortReason)). Showing the last known state.")
        }

        var followUpsLoaded = false
        switch followUpsResult {
        case .success(let found):
            followUpsLoaded = true
            followUps = found.data
            warn(leftOut: found.warning)
        case .failure(let failure):
            newWarnings.append("Couldn't check for follow-ups (\(failure.shortReason)). Showing the last known state.")
        }

        // Releases found for a prefix that changed meanwhile are dropped; the next load asks again.
        if requestedPrefix == priorityBranchPrefix {
            switch releasesResult {
            case .success(let found)?:
                releases = found
            case .failure(let failure)?:
                newWarnings.append("Couldn't check for open releases (\(failure.shortReason)). Showing the last known state.")
            case nil:
                break
            }
        }

        warnings = newWarnings
        lastUpdated = clock()
        rebuild()

        let kept = HiddenItems.pruned(
            hideStamps,
            board: board,
            scopeIsAll: scope.isAll,
            mentionsLoaded: mentionsLoaded,
            followUpsLoaded: followUpsLoaded
        )
        if kept != hideStamps {
            hideStamps = kept
            preferences?.hideStamps = kept
        }
        let stillOpen = TwoApprovals.pruned(twoApprovalIDs, board: fetched.data, scopeIsAll: scope.isAll)
        if stillOpen != twoApprovalIDs {
            twoApprovalIDs = stillOpen
            preferences?.twoApprovalIDs = stillOpen
        }

        BoardCache.save(CachedBoard(
            savedAt: clock(),
            scope: scope,
            board: fetched.data,
            mentions: mentions,
            followUps: followUps,
            releases: releases,
            priorityBranch: priorityBranchPrefix
        ))
        await announceNewItems()
        if owners.isEmpty {
            owners = merged(ownersFromBoard())
        }
    }

    /// Callers spell out `throws(GitHubError)` on the closure: Swift doesn't infer a closure's thrown type.
    private nonisolated static func attempt<Value: Sendable>(
        _ request: @Sendable () async throws(GitHubError) -> Value
    ) async -> Result<Value, GitHubError> {
        do throws(GitHubError) {
            return .success(try await request())
        } catch {
            return .failure(error)
        }
    }

    /// The open releases are looked up in the repositories the follow-ups name, so the two travel
    /// together. The releases are nil when the follow-ups failed: the last known ones stay.
    private nonisolated static func followUpsAndReleases(
        from client: GitHubClient,
        matching queries: SearchQueries,
        priorityBranchPrefix: String
    ) async -> (
        followUps: Result<Fetched<FollowUpsData>, GitHubError>,
        releases: Result<[PullRequestNode], GitHubError>?
    ) {
        let followUps = await attempt { () throws(GitHubError) in try await client.followUps(matching: queries) }
        guard case .success(let found) = followUps else { return (followUps, nil) }

        let repositories = priorityBranchPrefix.isEmpty ? [] : ReleaseFinder.repositories(from: found.data)
        guard !repositories.isEmpty else { return (followUps, .success([])) }

        let releases = await attempt { () throws(GitHubError) in
            let answer = try await client.releases(in: repositories, prefix: priorityBranchPrefix)
            return ReleaseFinder.releases(in: answer.data, prefix: priorityBranchPrefix)
        }
        return (followUps, releases)
    }

    private func rebuild() {
        let time = clock()
        now = time
        guard let boardData else { return }
        let built = BoardBuilder.build(
            board: boardData,
            mentions: mentions,
            followUps: followUps,
            releases: releases,
            priorityBranchPrefix: priorityBranchPrefix,
            twoApprovalIDs: twoApprovalIDs,
            now: time,
            hideStamps: hideStamps,
            pins: pins.filter { pin in
                scope.isAll || scope.owners.contains { Login.isSame($0.login, as: pin.owner) }
            }
        )
        // Setting an equal board would still redraw every view that reads it.
        if built != board {
            board = built
        }
        if let selectedItemID, board.item(withID: selectedItemID) == nil {
            self.selectedItemID = nil
        }
        updateDockBadge()
    }

    private func updateDockBadge() {
        guard client != nil else { return }
        NSApp?.dockTile.badgeLabel = board.waitingCount > 0 ? String(board.waitingCount) : nil
    }

    // MARK: What the lists show

    var visibleItems: [BoardItem] {
        let items = selectedSection == .start
            ? board.picks.map(\.item) + maybePreview
            : board.items(in: selectedSection)
        return items.filter { $0.matches(filter: filter) }
    }

    var maybePreview: [BoardItem] {
        guard showsMaybe else { return [] }
        return board.maybePreview.filter { $0.matches(filter: filter) }
    }

    func sections(in group: SectionGroup) -> [SectionKind] {
        group.sections.filter { $0 != .maybe || showsMaybe }
    }

    /// Ranks are the places in the full ranking, so they don't change while filtering.
    var visiblePicks: [RankedPick] {
        board.picks.enumerated()
            .map { RankedPick(rank: $0.offset + 1, pick: $0.element) }
            .filter { $0.pick.item.matches(filter: filter) }
    }

    var isFiltering: Bool {
        !filter.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var selectedItem: BoardItem? {
        guard let selectedItemID else { return nil }
        return visibleItems.first { $0.id == selectedItemID }
    }

    // MARK: Hiding

    /// Hides an item until GitHub reports a change on it.
    func hide(_ item: BoardItem) {
        // Keep the keyboard on the list: the selection moves to the neighbouring row.
        if selectedItemID == item.id {
            let rows = visibleItems
            if let index = rows.firstIndex(where: { $0.id == item.id }) {
                let neighbor = index + 1 < rows.count ? index + 1 : index - 1
                selectedItemID = rows.indices.contains(neighbor) ? rows[neighbor].id : nil
            }
        }
        pins.removeAll { $0.isFor(item) }
        preferences?.pins = pins
        // Only the pin held a kept item on its list, so taking the pin away is all it needs.
        if !item.isKeptByPin {
            hideStamps[item.id] = item.hideStamp
            preferences?.hideStamps = hideStamps
        }
        rebuild()
    }

    func hideSelectedItem() {
        if let selectedItem { hide(selectedItem) }
    }

    func unhideAll() {
        hideStamps = [:]
        preferences?.hideStamps = hideStamps
        rebuild()
    }

    // MARK: Pins

    func isPinned(_ item: BoardItem) -> Bool {
        pins.contains { $0.isFor(item) }
    }

    /// A pinned item goes to the top of its list and stays on it until it is unpinned,
    /// whatever happens to it on GitHub.
    func setPinned(_ pinned: Bool, for item: BoardItem) {
        pins.removeAll { $0.isFor(item) }
        if pinned { pins.append(Pin(item)) }
        preferences?.pins = pins
        rebuild()
    }

    func togglePinOfSelectedItem() {
        if let selectedItem { setPinned(!isPinned(selectedItem), for: selectedItem) }
    }

    // MARK: Notes

    var openNotes: [Note] { notes.filter { !$0.isDone } }

    /// The most recently ticked first.
    var doneNotes: [Note] {
        notes.filter(\.isDone).sorted { ($0.doneAt ?? .distantPast) > ($1.doneAt ?? .distantPast) }
    }

    func addNotes(from text: String) {
        let time = clock()
        setNotes(notes + Notes.points(in: text).map { Note(text: $0, createdAt: time) })
    }

    func setDone(_ done: Bool, for note: Note) {
        change(note) { $0.doneAt = done ? clock() : nil }
    }

    /// An emptied note is deleted.
    func setText(_ text: String, for note: Note) {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.isEmpty {
            delete(note)
        } else {
            change(note) { $0.text = text }
        }
    }

    func delete(_ note: Note) {
        setNotes(notes.filter { $0.id != note.id })
    }

    private func change(_ note: Note, _ edit: (inout Note) -> Void) {
        var changed = notes
        guard let index = changed.firstIndex(where: { $0.id == note.id }) else { return }
        edit(&changed[index])
        setNotes(changed)
    }

    private func removeExpiredNotes() {
        setNotes(Notes.pruned(notes, now: clock()))
    }

    private func setNotes(_ changed: [Note]) {
        guard changed != notes else { return }
        notes = changed
        if preferences != nil { NotesFile.save(changed) }
    }

    /// Where a mention of an issue or pull request in a note leads. Nil for a bare number
    /// while no repository is set and the board is empty.
    func link(to number: Int, in repo: String?) -> URL? {
        guard let repo = repo ?? referenceRepository else { return nil }
        let known = board.allItems.first { $0.number == number && $0.repo.caseInsensitiveCompare(repo) == .orderedSame }
        return known?.url ?? NotePiece.link(to: number, in: repo)
    }

    var referenceRepository: String? {
        notesRepository.isEmpty ? board.mostCommonRepository : notesRepository
    }

    // MARK: Approvals

    /// Holds one of the user's pull requests back from "Ready to merge" until two people approved it.
    func setWaitsForTwoApprovals(_ waits: Bool, for item: BoardItem) {
        guard item.isOwnPullRequest else { return }
        if waits {
            twoApprovalIDs.insert(item.id)
        } else {
            twoApprovalIDs.remove(item.id)
        }
        preferences?.twoApprovalIDs = twoApprovalIDs
        rebuild()
    }

    // MARK: Actions

    func open(_ item: BoardItem) {
        LinkOpener.open(item.url)
    }

    func focusFilter() {
        showMainWindow()
        filterFocusRequests += 1
    }

    func showMainWindow(selecting section: SectionKind? = nil) {
        if let section { selectedSection = section }
        windowRequests += 1
    }

    /// True once per request, so the view that opens the window doesn't open it again when it reappears.
    func takeWindowRequest() -> Bool {
        guard handledWindowRequests < windowRequests else { return false }
        handledWindowRequests = windowRequests
        return true
    }

    // MARK: Notifications

    private func prepareNotifications() async {
        await Notifier.requestAuthorization()
        notificationsDenied = await Notifier.isDenied()
    }

    func checkNotificationPermission() async {
        guard client != nil else { return }
        notificationsDenied = await Notifier.isDenied()
    }

    private func announceNewItems() async {
        let candidates = board.items(in: .reviewDirect) + board.items(in: .mentions)
        // Hidden items count as known, so one that comes back isn't announced as new.
        let current = Set(candidates.map(\.id)).union(board.hiddenIDs)
        let known = knownAlertIDs
        knownAlertIDs = current

        guard let known, notificationsEnabled, NSApp?.isActive == false else { return }
        let fresh = candidates.filter { !known.contains($0.id) }
        guard !fresh.isEmpty else { return }
        await Notifier.post(for: fresh)
    }

    func openNotification(link: String?, section: String?) {
        if let link, let url = URL(string: link), LinkOpener.isAllowed(url) {
            LinkOpener.open(url)
        } else {
            showMainWindow(selecting: section.flatMap(SectionKind.init(rawValue:)))
        }
    }

    // MARK: Launch at login

    func setLaunchesAtLogin(_ enabled: Bool) {
        do {
            try LoginItem.setEnabled(enabled)
            loginItemWarning = nil
        } catch {
            loginItemWarning = "Couldn't change the login item. \(error.localizedDescription)"
        }
        launchesAtLogin = LoginItem.isEnabled
    }

    // MARK: Organizations

    func loadOwners() async {
        guard let client else { return }
        var fetched: [RepositoryOwner] = []
        do throws(GitHubError) {
            fetched = try await client.owners()
            ownersWarning = nil
        } catch {
            ownersWarning = "Couldn't load your organizations (\(error.shortReason)). The list may be incomplete."
        }
        // Without organizations in the answer, fall back on the owners seen on the board.
        let candidates = fetched.contains { !$0.isPersonal } ? fetched : ownersFromBoard() + fetched
        owners = merged(candidates)
        hasLoadedOwners = true
    }

    private func ownersFromBoard() -> [RepositoryOwner] {
        board.ownerLogins.map { login in
            RepositoryOwner(login: login, isPersonal: Login.isSame(login, as: board.login))
        }
    }

    /// Owners that are selected but no longer offered stay in the list, so they can be unselected.
    private func merged(_ candidates: [RepositoryOwner]) -> [RepositoryOwner] {
        var seen = Set<String>()
        let unique = (candidates + scope.owners).filter { seen.insert($0.id).inserted }
        return unique.filter { !$0.isPersonal }.sorted { $0.id < $1.id } + unique.filter(\.isPersonal)
    }

    func isSelected(_ owner: RepositoryOwner) -> Bool {
        scope.owners.contains { $0.id == owner.id }
    }

    func setSelected(_ selected: Bool, for owner: RepositoryOwner) {
        var chosen = scope.owners.filter { $0.id != owner.id }
        if selected { chosen.append(owner) }
        scope = OwnerScope(owners: chosen)
    }

    // MARK: Status text

    var statusLine: String {
        var parts: [String] = []
        if let lastUpdated {
            parts.append("Updated \(Self.clockText(lastUpdated, relativeTo: now))")
        } else if isLoading {
            parts.append("Loading from GitHub")
        }
        if !scope.isAll {
            parts.append(scope.summary)
        }
        return parts.joined(separator: " · ")
    }

    /// "09:41" for today, "3 Dec, 09:41" for another day.
    nonisolated static func clockText(_ date: Date, relativeTo now: Date, calendar: Calendar = .current) -> String {
        let time = date.formatted(Date.VerbatimFormatStyle(
            format: "\(hour: .twoDigits(clock: .twentyFourHour, hourCycle: .zeroBased)):\(minute: .twoDigits)",
            timeZone: calendar.timeZone,
            calendar: calendar
        ))
        if calendar.isDate(date, inSameDayAs: now) { return time }
        let day = date.formatted(Date.VerbatimFormatStyle(
            format: "\(day: .defaultDigits) \(month: .abbreviated)",
            locale: Locale(identifier: "en_US_POSIX"),
            timeZone: calendar.timeZone,
            calendar: calendar
        ))
        return "\(day), \(time)"
    }
}

nonisolated struct RankedPick: Identifiable, Hashable, Sendable {
    var rank: Int
    var pick: Pick

    var id: String { pick.id }
}

// MARK: - Previews and tests

#if DEBUG
extension AppModel {
    /// Fixed content, a clock that stands still and no connection to GitHub.
    static func sample(
        board data: BoardData?,
        mentions: MentionsData? = nil,
        followUps: FollowUpsData? = nil,
        releases: [PullRequestNode] = [],
        twoApprovalIDs: Set<String> = [],
        pins: [Pin] = [],
        notes: [Note] = [],
        now: Date = .now,
        error: GitHubError? = nil,
        warnings: [String] = [],
        selectedSection: SectionKind = .start
    ) -> AppModel {
        let model = AppModel(client: nil, preferences: nil, clock: { now })
        model.boardData = data
        if let data, let mentions {
            model.mentions = MentionFinder.result(in: mentions, me: data.viewer?.login ?? "")
        }
        model.followUps = followUps
        model.releases = releases
        model.twoApprovalIDs = twoApprovalIDs
        model.pins = pins
        model.notes = notes
        model.lastUpdated = data == nil ? nil : now
        model.error = error
        model.warnings = warnings
        model.selectedSection = selectedSection
        model.rebuild()
        return model
    }
}
#endif
