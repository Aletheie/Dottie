import AppKit
import Foundation
import Observation

@Observable
final class AppModel {
    static let shared: AppModel = {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-demo") { return PreviewData.makeModel() }
        #endif
        return AppModel()
    }()

    // MARK: State the views read

    private(set) var board = Board.empty
    private(set) var isLoading = false
    private(set) var error: GitHubError?
    private(set) var warnings: [String] = []
    /// Moves once a minute, so that the waiting times on screen are drawn again.
    private(set) var now = Date()
    private(set) var owners: [RepositoryOwner] = []
    private(set) var hasLoadedOwners = false
    private(set) var ownersWarning: String?
    private(set) var launchesAtLogin = false
    private(set) var loginItemWarning: String?
    private(set) var notificationsDenied = false
    private(set) var notes: [Note] = []
    private(set) var pins: [Pin] {
        didSet { preferences?.pins = pins }
    }

    var selectedSection = SectionKind.start {
        didSet {
            if selectedSection != oldValue { selectedItemID = nil }
        }
    }

    var selectedItemID: BoardItem.ID?
    var filter = ""
    /// The model can't reach into a window, so it counts its requests and the views watch the counts.
    private(set) var filterFocusRequests = 0
    private(set) var windowRequests = 0

    var hasData: Bool { loaded != nil }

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
            clearBoard()
            Task { await refresh() }
        }
    }

    /// Nothing from the previous scope may stay on screen under the new one's name,
    /// be announced as new, or survive a failed request.
    private func clearBoard() {
        knownAlertIDs = nil
        loaded = nil
        board = .empty
        error = nil
        warnings = []
        selectedItemID = nil
        updateDockBadge()
    }

    private(set) var priorityBranchPrefix: String {
        didSet {
            guard priorityBranchPrefix != oldValue else { return }
            preferences?.priorityBranchPrefix = priorityBranchPrefix
            loaded?.setPriorityBranch(priorityBranchPrefix)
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
            if !showsMaybe { deselectMaybe() }
        }
    }

    private func deselectMaybe() {
        if selectedSection == .maybe { selectedSection = .start }
        if let selectedItemID, board.item(withID: selectedItemID)?.isUncertain == true {
            self.selectedItemID = nil
        }
    }

    var showsNotes: Bool {
        didSet {
            guard showsNotes != oldValue else { return }
            preferences?.showsNotes = showsNotes
        }
    }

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

    private let client: GitHubClient?
    private let preferences: Preferences?
    private let savesFiles: Bool
    private var loaded: CachedBoard?
    @ObservationIgnored private var hideStamps: [String: Date] {
        didSet { preferences?.hideStamps = hideStamps }
    }
    @ObservationIgnored private var twoApprovalIDs: Set<String> {
        didSet { preferences?.twoApprovalIDs = twoApprovalIDs }
    }
    @ObservationIgnored private var lastAttempt: Date?
    /// Nil until the first refresh, so that what was already waiting isn't announced as new.
    @ObservationIgnored private var knownAlertIDs: Set<String>?
    @ObservationIgnored private var handledWindowRequests = 0
    private let clock: () -> Date
    @ObservationIgnored private var refreshTimer: Task<Void, Never>?
    private static let activationRefreshGap: TimeInterval = 5 * 60

    private convenience init() {
        let inert = AppEnvironment.isInert
        self.init(client: inert ? nil : GitHubClient(), preferences: inert ? nil : Preferences(), savesFiles: !inert)
        guard !inert else { return }
        launchesAtLogin = LoginItem.isEnabled
        notes = Notes.pruned(NotesFile.load(), now: clock())
        if var cache = BoardCache.load(), cache.scope == scope {
            cache.setPriorityBranch(priorityBranchPrefix)
            loaded = cache
            rebuild()
        }
    }

    private init(
        client: GitHubClient?,
        preferences: Preferences?,
        savesFiles: Bool = false,
        clock: @escaping () -> Date = Date.init
    ) {
        self.client = client
        self.preferences = preferences
        self.savesFiles = savesFiles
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

        // The guard turns away a refresh asked for while this one runs, so a filter or branch
        // that changed meanwhile is picked up here.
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
        let answers = await BoardAnswers.fetch(
            from: client,
            matching: SearchQueries(scope: requestedScope),
            priorityBranchPrefix: priorityBranchPrefix
        )

        guard requestedScope == scope else { return }

        apply(answers)
        guard error == nil else { return }
        await announceNewItems()
        if owners.isEmpty {
            owners = scope.choices(from: ownersFromBoard())
        }
    }

    func apply(_ answers: BoardAnswers) {
        let data: BoardData
        switch answers.board {
        case .success(let fetched):
            data = fetched.data
        case .failure(let failure):
            error = failure
            return
        }
        error = nil

        var answers = answers
        // The prefix may have changed since the request; refresh() then loads again.
        if answers.priorityBranchPrefix != priorityBranchPrefix { answers.releases = nil }

        let me = data.viewer?.login ?? ""
        let mentions = (try? answers.mentions.get()).map { MentionFinder.result(in: $0.data, me: me) }
        let followUps = try? answers.followUps.get().data
        let releases = try? answers.releases?.get()
        let next = CachedBoard(
            savedAt: clock(),
            scope: scope,
            board: data,
            mentions: mentions ?? loaded?.mentions ?? MentionsResult(),
            followUps: followUps ?? loaded?.followUps,
            releases: releases ?? loaded?.releases ?? [],
            priorityBranch: priorityBranchPrefix
        )

        warnings = answers.warnings
        loaded = next
        rebuild()
        pruneRememberedItems(against: data, mentionsLoaded: mentions != nil, followUpsLoaded: followUps != nil)
        if savesFiles { BoardCache.save(next) }
    }

    private func pruneRememberedItems(against data: BoardData, mentionsLoaded: Bool, followUpsLoaded: Bool) {
        let kept = HiddenItems.pruned(
            hideStamps,
            board: board,
            scopeIsAll: scope.isAll,
            mentionsLoaded: mentionsLoaded,
            followUpsLoaded: followUpsLoaded
        )
        if kept != hideStamps { hideStamps = kept }
        let stillOpen = TwoApprovals.pruned(twoApprovalIDs, board: data, scopeIsAll: scope.isAll)
        if stillOpen != twoApprovalIDs { twoApprovalIDs = stillOpen }
    }

    private func rebuild() {
        now = clock()
        guard let loaded else { return }
        board = BoardBuilder.build(
            board: loaded.board,
            mentions: loaded.mentions,
            followUps: loaded.followUps,
            releases: loaded.releases,
            priorityBranchPrefix: priorityBranchPrefix,
            twoApprovalIDs: twoApprovalIDs,
            now: now,
            hideStamps: hideStamps,
            pins: pins.filter { scope.covers(ownerLogin: $0.owner) }
        )
        if let selectedItemID, board.item(withID: selectedItemID) == nil {
            self.selectedItemID = nil
        }
        updateDockBadge()
    }

    private func updateDockBadge() {
        guard client != nil else { return }
        NSApp?.dockTile.badgeLabel = board.waitingCount > 0 ? String(board.waitingCount) : nil
    }

    // MARK: What the window shows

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

    var statusLine: String {
        var parts: [String] = []
        if let loaded {
            parts.append("Updated \(ClockTime.text(for: loaded.savedAt, relativeTo: now))")
        } else if isLoading {
            parts.append("Loading from GitHub")
        }
        if !scope.isAll {
            parts.append(scope.summary)
        }
        return parts.joined(separator: " · ")
    }

    // MARK: Hiding, pins and approvals

    func hide(_ item: BoardItem) {
        if selectedItemID == item.id { selectNeighbor(of: item) }
        pins.removeAll { $0.isFor(item) }
        // Only the pin held a kept item on its list, so taking the pin away is all it needs.
        if !item.isKeptByPin {
            hideStamps[item.id] = item.hideStamp
        }
        rebuild()
    }

    private func selectNeighbor(of item: BoardItem) {
        let rows = visibleItems
        guard let index = rows.firstIndex(where: { $0.id == item.id }) else { return }
        let neighbor = rows[(index + 1)...].first ?? rows[..<index].last
        selectedItemID = neighbor?.id
    }

    func hideSelectedItem() {
        if let selectedItem { hide(selectedItem) }
    }

    func unhideAll() {
        hideStamps = [:]
        rebuild()
    }

    func isPinned(_ item: BoardItem) -> Bool {
        pins.contains { $0.isFor(item) }
    }

    func setPinned(_ pinned: Bool, for item: BoardItem) {
        pins.removeAll { $0.isFor(item) }
        if pinned { pins.append(Pin(item)) }
        rebuild()
    }

    func togglePinOfSelectedItem() {
        if let selectedItem { setPinned(!isPinned(selectedItem), for: selectedItem) }
    }

    func setWaitsForTwoApprovals(_ waits: Bool, for item: BoardItem) {
        guard item.isOwnPullRequest else { return }
        if waits {
            twoApprovalIDs.insert(item.id)
        } else {
            twoApprovalIDs.remove(item.id)
        }
        rebuild()
    }

    // MARK: Notes

    var openNotes: [Note] { notes.filter { !$0.isDone } }

    var doneNotes: [Note] {
        notes.filter(\.isDone).sorted(using: KeyPathComparator(\.doneAt, order: .reverse))
    }

    func addNotes(from text: String) {
        setNotes(Notes.adding(text, to: notes, now: clock()))
    }

    func setDone(_ done: Bool, for note: Note) {
        setNotes(Notes.settingDone(done, for: note, in: notes, now: clock()))
    }

    func setText(_ text: String, for note: Note) {
        setNotes(Notes.settingText(text, for: note, in: notes))
    }

    func delete(_ note: Note) {
        setNotes(Notes.removing(note, from: notes))
    }

    private func removeExpiredNotes() {
        setNotes(Notes.pruned(notes, now: clock()))
    }

    private func setNotes(_ changed: [Note]) {
        guard changed != notes else { return }
        notes = changed
        if savesFiles { NotesFile.save(changed) }
    }

    func link(to number: Int, in repo: String?) -> URL? {
        guard let repo = repo ?? referenceRepository else { return nil }
        let known = board.allItems.first { $0.number == number && $0.repo.caseInsensitiveCompare(repo) == .orderedSame }
        return known?.url ?? NotePiece.link(to: number, in: repo)
    }

    var referenceRepository: String? {
        notesRepository.isEmpty ? board.mostCommonRepository : notesRepository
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

    // MARK: Notifications and login item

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
        let hasOrganizations = fetched.contains { !$0.isPersonal }
        owners = scope.choices(from: hasOrganizations ? fetched : ownersFromBoard() + fetched)
        hasLoadedOwners = true
    }

    private func ownersFromBoard() -> [RepositoryOwner] {
        board.ownerLogins.map { login in
            RepositoryOwner(login: login, isPersonal: Login.isSame(login, as: board.login))
        }
    }

    func isSelected(_ owner: RepositoryOwner) -> Bool {
        scope.contains(owner)
    }

    func setSelected(_ selected: Bool, for owner: RepositoryOwner) {
        scope = scope.settingSelected(selected, for: owner)
    }
}

// MARK: - Previews and tests

#if DEBUG
extension AppModel {
    convenience init(preferences: Preferences) {
        self.init(client: nil, preferences: preferences)
    }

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
        if let data {
            let me = data.viewer?.login ?? ""
            model.loaded = CachedBoard(
                savedAt: now,
                scope: model.scope,
                board: data,
                mentions: mentions.map { MentionFinder.result(in: $0, me: me) } ?? MentionsResult(),
                followUps: followUps,
                releases: releases,
                priorityBranch: model.priorityBranchPrefix
            )
        }
        model.twoApprovalIDs = twoApprovalIDs
        model.pins = pins
        model.notes = notes
        model.error = error
        model.warnings = warnings
        model.selectedSection = selectedSection
        model.rebuild()
        return model
    }
}
#endif
