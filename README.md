<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark) and (prefers-reduced-motion: no-preference)" srcset="docs/dottie-dark.webp">
    <source media="(prefers-color-scheme: dark)" srcset="docs/dottie-dark-still.webp">
    <source media="(prefers-reduced-motion: reduce)" srcset="docs/dottie-light-still.webp">
    <img src="docs/dottie-light.webp" width="232" alt="Dottie">
  </picture>
  <br>
  What to jump on right now.
</p>

https://github.com/user-attachments/assets/da649a92-1f25-4b9f-aa10-93fb95412cb2

<p align="center"><sub>40 seconds, better with the sound on.</sub></p>

Dottie is a Mac app that shows what on GitHub is waiting for you: reviews people asked you for, mentions you haven't answered, and your own pull requests that can be merged or need a fix. It sorts them by whose move it is and puts the five to start with on one page.

It has one window and a place in the menu bar, where <picture><source media="(prefers-color-scheme: dark)" srcset="docs/menubar-dark.webp"><img src="docs/menubar-light.webp" height="18" align="absmiddle" alt="the mark with a 9 next to it"></picture> means that nine things are waiting for you. It reads GitHub through the [GitHub CLI](https://cli.github.com) you are already signed in to, and it never writes to it. You can [download Dottie](#install-it) or [build it yourself](#build-it).

## Start here

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/window-dark.webp">
    <img src="docs/window-light.webp" width="832" alt="The window of Dottie, filled with made-up work. The sidebar has the groups Your move, Their move and Issues. The page has four counts at the top and five numbered cards below them: two reviews for a release, a review that has waited three days, a merge, and a comment to answer.">
  </picture>
</p>

The first page has up to five cards, in the order to do them. Each one says what to do and why it's there. Double-click a card and it opens on GitHub.

Everything else is in the sidebar. *Your move* is what waits for you. *Their move* is what you can leave alone for now: your drafts, and pull requests that are with their reviewers. If one sits with its reviewers for three days and nothing happens, Dottie marks it "idle, worth a nudge". Issues you opened or are assigned to have a group of their own.

*Maybe* holds what it can't be sure about, such as a reply after your comment or new commits after your review. The number in the menu bar leaves those out, and also the reviews your whole team was asked for.

## How long it has been waiting

Every card has a die. The longer the card has been waiting, the more dots the die shows, up to six after a week. After two days, a review or a mention turns red. In the app the dice sit still.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark) and (prefers-reduced-motion: no-preference)" srcset="docs/dice-dark.webp">
    <source media="(prefers-color-scheme: dark)" srcset="docs/dice-dark-still.webp">
    <source media="(prefers-reduced-motion: reduce)" srcset="docs/dice-light-still.webp">
    <img src="docs/dice-light.webp" width="832" alt="Six dice with the time written under them. One dot is just now, two dots are 1 hour, three dots 4 hours, four dots 1 day, five dots 3 days, six dots 7 days. The last two are red. The longer a die has been waiting, the more it taps and jumps.">
  </picture>
</p>

## What goes first

1. Releases: anything that goes into a release branch or comes out of one
2. Merge what is approved and has no failing checks, conflicts or open comments
3. Answer comments, when that is all your pull request still needs
4. Review what you were asked to
5. Fix requested changes, then failing checks and conflicts
6. Reply to mentions
7. Take a look at what your whole team was asked to review

Waiting moves a card up. A review passes an answer after one day and a merge after two and a half:

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark) and (prefers-reduced-motion: no-preference)" srcset="docs/queue-dark.webp">
    <source media="(prefers-color-scheme: dark)" srcset="docs/queue-dark-still.webp">
    <source media="(prefers-reduced-motion: reduce)" srcset="docs/queue-light-still.webp">
    <img src="docs/queue-light.webp" width="832" alt="Three cards in a row: 1 Merge, 2 Answer, 3 Review. After a day the review jumps over the answer. After three days it turns red and jumps over the merge to the first place.">
  </picture>
</p>

A mention passes both after five days. A team review never passes any of them.

A release branch is one that starts with `release/`. You can change the prefix in Settings, or turn the rule off. On a day when nothing waits for you, Dottie suggests up to three issues you're assigned to.

## Working with the cards

The arrow keys move over the cards, <kbd>Return</kbd> opens one on GitHub, and <kbd>Delete</kbd> hides it until something on it changes. <kbd>⌘</kbd> <kbd>F</kbd> filters, <kbd>⌘</kbd> <kbd>R</kbd> refreshes.

Right-click a card to pin it, and it stays on its list until you unpin it. The same menu can hold back a pull request of yours until it has two approvals.

<kbd>⌥</kbd> <kbd>⌘</kbd> <kbd>I</kbd> opens your notes. Paste a list there and every point becomes a line to tick off, with `#123` turned into a link.

Notifications tell you about new review requests, mentions, and releases that have your changes in them.

## What it reads and what it keeps

One refresh is four GraphQL queries to `api.github.com`. None of them changes anything on GitHub:

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark) and (prefers-reduced-motion: no-preference)" srcset="docs/reads-dark.webp">
    <source media="(prefers-color-scheme: dark)" srcset="docs/reads-dark-still.webp">
    <source media="(prefers-reduced-motion: reduce)" srcset="docs/reads-light-still.webp">
    <img src="docs/reads-light.webp" width="480" alt="Two cards: 4 reads each refresh, 0 writes ever. The 4 counts up again from 0. A 1 tries to push the other 0 away, and the card shakes its head.">
  </picture>
</p>

The code has no mutation in it, and [a test](DottieTests/GraphQLDocumentsTests.swift) fails if one gets in. A refresh costs about 70 of the 5,000 points GitHub gives you per hour, and by default there is one every 15 minutes.

Dottie has no login of its own. It gets the token by running `gh auth token`, keeps it in memory, and never writes it to disk or to a log. App Sandbox is off, because a sandboxed app can't run `gh`.

On your Mac it keeps:

- the last board, so there is something to show right after launch. It holds titles, authors, and short excerpts of mentions and of what reviewers wrote on your pull requests. The file is `~/Library/Caches/com.annajungmannova.Dottie/board.json`.
- your notes, in `~/Library/Application Support/com.annajungmannova.Dottie/notes.json`. A ticked one is deleted a day later.
- your settings, and what you hid, pinned or hold back for a second approval, in the app's defaults.

Only your user can read the two files.

## Install it

You need a Mac with Apple silicon, macOS 27.2 or later, and the GitHub CLI signed in with `gh auth login`.

1. Download the `.dmg` from the [latest release](https://github.com/Aletheie/Dottie/releases/latest), open it and drag Dottie into Applications.
2. Open Dottie. macOS stops it the first time, because Apple hasn't checked the app.
3. Go to System Settings > Privacy & Security, scroll down to Security and click *Open Anyway*. The button is there for about an hour after the first try.

To have Dottie launch at login, turn that on in its Settings.

## Build it

You need all of the above, and Xcode 27.

```sh
git clone https://github.com/Aletheie/Dottie.git
cd Dottie
xcodebuild -scheme Dottie -configuration Release -derivedDataPath dist/build build
cp -R dist/build/Build/Products/Release/Dottie.app /Applications/
```

If `xcodebuild` says that it requires Xcode, run `sudo xcode-select -s /Applications/Xcode.app` first.

To look around before you let it near your GitHub, start a debug build with `-demo`. It shows the board from the picture above and makes no requests.

```sh
xcodebuild -scheme Dottie -derivedDataPath dist/build build
open dist/build/Build/Products/Debug/Dottie.app --args -demo
```

## Where things are

| Folder | What is in it |
| :-- | :-- |
| [`Dottie/GitHub`](Dottie/GitHub) | The queries, the client, and the call to `gh` |
| [`Dottie/Model`](Dottie/Model) | What GitHub returns, what the board shows, what the app stores |
| [`Dottie/Logic`](Dottie/Logic) | Turns GitHub's answers into the board, without network or UI |
| [`Dottie/App`](Dottie/App) | State, settings, the cache, the notes file, notifications |
| [`Dottie/Views`](Dottie/Views) | The window, Notes, the menu bar, Settings, the About window |
| [`DottieTests`](DottieTests) | The tests, most of them for `Dottie/Logic` |

There are no third-party dependencies. Run the tests with:

```sh
xcodebuild test -scheme Dottie -destination 'platform=macOS'
```

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark) and (prefers-reduced-motion: no-preference)" srcset="docs/asleep-dark.webp">
    <source media="(prefers-color-scheme: dark)" srcset="docs/asleep-dark-still.webp">
    <source media="(prefers-reduced-motion: reduce)" srcset="docs/asleep-light-still.webp">
    <img src="docs/asleep-light.webp" width="240" alt="A die with one dot, asleep.">
  </picture>
  <br>
  <sub>Nothing is waiting for you. All clear.</sub>
</p>
