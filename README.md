# Dottie

A Mac app that shows what on GitHub is waiting on you: review requests, unanswered mentions, and your own pull requests that are ready to merge or need a fix. It lives in the menu bar and in one window.

## What it needs

- macOS 27.2 or later, and Xcode 27 to build it.
- The [GitHub CLI](https://cli.github.com), signed in: `gh auth login`.

Dottie has no login of its own. It shows the account `gh` is signed in to.

## How it talks to GitHub

- It only reads. Everything is a GraphQL query to `https://api.github.com/graphql`; there is no mutation in the code, and a test checks that.
- It gets the token by running `gh auth token` and keeps it in memory. The token is never written to disk or to a log.
- By default it refreshes every 15 minutes, and when you come back to it after five minutes or more. One refresh is four requests and costs about 70 of the 5,000 rate-limit points GitHub gives an account per hour.
- App Sandbox is off, because a sandboxed app can't run `gh`.

## What it keeps on this Mac

- `~/Library/Caches/com.annajungmannova.Dottie/board.json`: the last board, so there is something to show right after launch. It holds titles, authors and short excerpts: of each unanswered mention, and of what reviewers wrote on your own pull requests. Whole comments and the token are never in it. Only your user can read the file.
- `~/Library/Application Support/com.annajungmannova.Dottie/notes.json`: the notes you wrote in the Notes panel. A ticked note is deleted a day later. Only your user can read the file.
- Your settings, the list of items you hid, the items you pinned and the pull requests you hold back for a second approval, in the app's defaults.

## Build and test

Open `Dottie.xcodeproj` and run the `Dottie` scheme, or from a shell:

```sh
xcodebuild test -project Dottie.xcodeproj -scheme Dottie -destination 'platform=macOS'
```

There are no third-party dependencies.

## Where things are

- `Dottie/GitHub`: the queries, the client, and the call to `gh`.
- `Dottie/Model`: what GitHub returns, what the board shows, and what the app stores (notes, pins, the cached board).
- `Dottie/Logic`: functions that turn GitHub's answers into the board, work with the notes, and move through the card grid with the keyboard. No network and no UI.
- `Dottie/App`: the app's state, settings, cache, notes file and notifications.
- `Dottie/Views`: the window, the Notes panel, the menu bar, Settings and the About window.
- `DottieTests`: the tests, most of them for `Dottie/Logic`.
