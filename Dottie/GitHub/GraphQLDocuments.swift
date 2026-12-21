import Foundation

nonisolated enum GraphQLDocuments {
    static let board = """
    fragment Core on PullRequest {
      id number title url isDraft createdAt updatedAt
      repository { nameWithOwner defaultBranchRef { name } }
      author { login }
      reviewDecision
      mergeable
      mergeStateStatus
      isInMergeQueue
      headRefName
      baseRefName
      baseRef { associatedPullRequests(states: [OPEN], first: 1) { nodes { number } } }
      commits(last: 1) { nodes { commit { statusCheckRollup { state } } } }
      reviewRequests(first: 10) { nodes { requestedReviewer { ... on User { login } ... on Team { name } } } }
      latestOpinionatedReviews(first: 10) { nodes { state } }
      reviewThreads(last: 30) { nodes { isResolved } }
    }
    fragment Asked on PullRequest {
      timelineItems(last: 20, itemTypes: [REVIEW_REQUESTED_EVENT]) {
        nodes { ... on ReviewRequestedEvent { createdAt requestedReviewer { ... on User { login } } } }
      }
    }
    fragment Iss on Issue {
      id number title url createdAt updatedAt
      repository { nameWithOwner }
      author { login }
      assignees(first: 5) { nodes { login } }
      labels(first: 4) { nodes { name } }
      pulls: closedByPullRequestsReferences(first: 3, includeClosedPrs: false) { nodes { number state isDraft } }
    }
    query Board($direct: String!, $anyone: String!, $mine: String!, $assigned: String!, $created: String!) {
      viewer { login }
      direct: search(query: $direct, type: ISSUE, first: 25) { issueCount nodes { ...Core ...Asked } }
      anyone: search(query: $anyone, type: ISSUE, first: 30) { issueCount nodes { ...Core ...Asked } }
      mine: search(query: $mine, type: ISSUE, first: 40) { issueCount nodes { ...Core } }
      assigned: search(query: $assigned, type: ISSUE, first: 40) { issueCount nodes { ...Iss } }
      created: search(query: $created, type: ISSUE, first: 40) { issueCount nodes { ...Iss } }
    }
    """

    static let mentions = """
    fragment Note on Comment {
      author { login }
      body
      createdAt
    }
    query Mentions($prs: String!, $issues: String!, $n: Int!) {
      viewer { login }
      prs: search(query: $prs, type: ISSUE, first: $n) {
        issueCount
        nodes {
          __typename
          ... on PullRequest {
            id number title url createdAt updatedAt body
            repository { nameWithOwner }
            author { login }
            reactionGroups { viewerHasReacted }
            comments(last: 25) { nodes { ...Note url reactionGroups { viewerHasReacted } } }
            reviews(last: 15) { nodes { ...Note url submittedAt } }
            reviewThreads(last: 30) { nodes { isResolved comments(last: 8) { nodes { ...Note url reactionGroups { viewerHasReacted } } } } }
          }
        }
      }
      issues: search(query: $issues, type: ISSUE, first: $n) {
        issueCount
        nodes {
          __typename
          ... on Issue {
            id number title url createdAt updatedAt body
            repository { nameWithOwner }
            author { login }
            reactionGroups { viewerHasReacted }
            comments(last: 25) { nodes { ...Note url reactionGroups { viewerHasReacted } } }
          }
        }
      }
    }
    """

    static let followUps = """
    fragment Followed on PullRequest {
      id number title url isDraft createdAt updatedAt
      repository { nameWithOwner }
      author { login }
      reviewDecision
      assignees(first: 10) { nodes { login } }
      viewerLatestReview { state submittedAt }
      commits(last: 10) { nodes { commit { committedDate parents { totalCount } } } }
      comments(last: 10) { nodes { createdAt author { __typename login } } }
      recentThreads: reviewThreads(last: 30) {
        nodes {
          isResolved
          opener: comments(first: 1) { nodes { author { __typename login } } }
          latest: comments(last: 1) { nodes { createdAt author { __typename login } } }
        }
      }
    }
    fragment Mine on PullRequest {
      id
      repository { nameWithOwner }
      viewerLatestReview { submittedAt }
      commits(last: 10) { nodes { commit { committedDate parents { totalCount } } } }
      verdicts: latestOpinionatedReviews(first: 10) { nodes { state submittedAt author { __typename login } body } }
      latestReviews(first: 10) { nodes { state submittedAt author { __typename login } body } }
      comments(last: 10) { nodes { createdAt author { __typename login } body } }
      recentThreads: reviewThreads(last: 30) {
        nodes { isResolved latest: comments(last: 1) { nodes { createdAt author { __typename login } } } }
      }
    }
    fragment Talked on Issue {
      id number title url createdAt updatedAt
      repository { nameWithOwner }
      author { login }
      comments(last: 10) { nodes { createdAt author { __typename login } } }
    }
    query FollowUps($reviewed: String!, $involved: String!, $talked: String!, $mine: String!, $merged: String!) {
      reviewed: search(query: $reviewed, type: ISSUE, first: 30) { issueCount nodes { ...Followed } }
      involved: search(query: $involved, type: ISSUE, first: 30) { issueCount nodes { ...Followed } }
      talked: search(query: $talked, type: ISSUE, first: 30) { issueCount nodes { ...Talked } }
      mine: search(query: $mine, type: ISSUE, first: 40) { nodes { ...Mine } }
      merged: search(query: $merged, type: ISSUE, first: 20) { nodes { ... on PullRequest { id repository { nameWithOwner } } } }
    }
    """

    static let owners = """
    query Owners { viewer { login organizations(first: 100) { nodes { login name } } } }
    """

    /// Each repository is a field of its own in the releases query and brings up to twenty
    /// pull requests with a hundred commits each, so the number stays small. A commit's
    /// `author` is read, not `authors(first:)`: GitHub counts that connection once per commit
    /// against the rate limit, 122 points a refresh where this costs 2.
    static let releaseRepositoryLimit = 6

    /// Repository names travel as variables, never as part of the query text.
    static func releases(repositories count: Int) -> String {
        let indexes = 0..<max(1, min(count, releaseRepositoryLimit))
        let variables = indexes.map { "$o\($0): String!, $n\($0): String!" }.joined(separator: ", ")
        let fields = indexes.map { "  r\($0): repository(owner: $o\($0), name: $n\($0)) { ...Branches }" }.joined(separator: "\n")
        return """
        fragment Release on PullRequest {
          id number title url isDraft createdAt updatedAt
          repository { nameWithOwner defaultBranchRef { name } }
          author { login }
          reviewDecision
          headRefName
          baseRefName
          viewerLatestReview { state submittedAt }
          commits(last: 100) { totalCount nodes { commit { author { user { login } } } } }
        }
        fragment Branches on Repository {
          refs(refPrefix: "refs/heads/", query: $prefix, first: 10, orderBy: {field: TAG_COMMIT_DATE, direction: DESC}) {
            nodes { name associatedPullRequests(states: [OPEN], first: 2) { nodes { ...Release } } }
          }
        }
        query Releases($prefix: String!, \(variables)) {
        \(fields)
        }
        """
    }

    static let all = [board, mentions, followUps, owners, releases(repositories: releaseRepositoryLimit)]
}
