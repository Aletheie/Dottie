# Dottie

A Mac app that shows what on GitHub is waiting on you: review requests, unanswered mentions, and your own pull requests that are ready to merge or need a fix. It lives in the menu bar and in one window.
<img width="1013" height="672" alt="Snímek obrazovky 2026-12-04 v 20 31 58" src="https://github.com/user-attachments/assets/1a56734c-b477-4af3-8b38-be3dbbb8c007" />

## What it needs

- macOS 27.2 or later, and Xcode 27 to build it.
- The [GitHub CLI](https://cli.github.com), signed in: `gh auth login`.

Dottie has no login of its own. It shows the account `gh` is signed in to.

## How it talks to GitHub

- It only reads. Everything is a GraphQL query to `https://api.github.com/graphql`; there is no mutation in the code, and a test checks that.
- It gets the token by running `gh auth token` and keeps it in memory. The token is never written to disk or to a log.
- By default it refreshes every 15 minutes, and when you come back to it after five minutes or more. One refresh is four requests and costs about 68 of the 5,000 rate-limit points GitHub gives an account per hour.
- App Sandbox is off, because a sandboxed app can't run `gh`.

## What it keeps on this Mac

- `~/Library/Caches/com.annajungmannova.Dottie/board.json`: the last board, so there is something to show right after launch. It holds titles, authors and a short excerpt of each unanswered mention. Whole comments and the token are never in it. Only your user can read the file.
- Your settings and the list of items you hid, in the app's defaults.

## Build and test

Open `Dottie.xcodeproj` and run the `Dottie` scheme, or from a shell:

```sh
xcodebuild test -project Dottie.xcodeproj -scheme Dottie -destination 'platform=macOS'
```

There are no third-party dependencies.

## Where things are

- `Dottie/GitHub`: the queries, the client, and the call to `gh`.
- `Dottie/Model`: what GitHub returns and what the board shows.
- `Dottie/Logic`: functions that turn GitHub's answers into the board. No network, no UI, and most of the tests.
- `Dottie/App`: the app's state, settings, cache and notifications.
- `Dottie/Views`: the window, the menu bar and Settings.
