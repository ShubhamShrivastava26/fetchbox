# Fetchbox

**Build, read and watch API requests on your phone. Light, offline, no account.**

[![CI](https://github.com/ShubhamShrivastava26/fetchbox/actions/workflows/ci.yml/badge.svg)](https://github.com/ShubhamShrivastava26/fetchbox/actions/workflows/ci.yml)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)
![Platforms](https://img.shields.io/badge/platforms-iOS%20%7C%20Android-lightgrey)

Fetchbox is a small API client for iOS and Android. Build a request, send it,
and read the response in a JSON tree that stays smooth on multi-megabyte
payloads. It has no account and no analytics, and it only makes the network
calls you send.

<table>
  <tr>
    <td><img src="docs/screenshots/home-light.png" width="200" alt="Home with collections and pinned requests"></td>
    <td><img src="docs/screenshots/response-light.png" width="200" alt="A 1 MB response in the JSON tree with search"></td>
    <td><img src="docs/screenshots/environments-light.png" width="200" alt="Environments and variables"></td>
    <td><img src="docs/screenshots/import-light.png" width="200" alt="Importing a cURL command"></td>
  </tr>
  <tr>
    <td><img src="docs/screenshots/home-dark.png" width="200" alt="Home in dark mode"></td>
    <td><img src="docs/screenshots/response-dark.png" width="200" alt="Response tree in dark mode"></td>
    <td><img src="docs/screenshots/environments-dark.png" width="200" alt="Environments in dark mode"></td>
    <td><img src="docs/screenshots/import-dark.png" width="200" alt="cURL import in dark mode"></td>
  </tr>
</table>

## Contents

- [Features](#features)
- [Getting started](#getting-started)
- [Using Fetchbox](#using-fetchbox)
- [Engineering highlights](#engineering-highlights)
- [Architecture](#architecture)
- [Testing and CI](#testing-and-ci)
- [Privacy](#privacy)
- [Roadmap](#roadmap)
- [License](#license)

## Features

- **Request builder.** Method, URL, query params that stay in sync with the
  URL, headers, a JSON / form-data / URL-encoded / raw body, and Bearer, Basic
  or API-key auth. A keyboard row adds `{{ }}`, `/`, `?`, `&`, `=`, `:` and `"`
  in one tap.
- **Environments.** `{{variables}}` show as chips in every field, and undefined
  ones turn red before you send. Secret values live in the iOS Keychain or the
  Android Keystore, never in the database.
- **Response sheet.** A spring sheet over the builder with status, timing, size,
  a JSON tree, a raw view and headers. Tap a value to see it in full, or
  long-press it to copy the value or its path (`data.items[3].id`).
- **A fast JSON tree.** One byte-level pass builds a flat index in a background
  isolate. Rows are fixed height, so only what is on screen is built. Search
  runs over the raw bytes and jumps to each match.
- **cURL in and out.** Paste a command from browser DevTools. On Android you
  can also share one to the app or accept the clipboard prompt. Check what was parsed, then
  save it. Any request can be copied back out as cURL, with secrets left as
  `{{variables}}`.
- **Collections and history.** Folders, pinned requests, swipe to pin or delete
  with undo, and a history of every response, grouped by day.
- **Polish.** Light and dark themes, haptics, shared-element transitions,
  screen reader labels and actions, and instant transitions when Reduce Motion
  is on.

## Getting started

### Requirements

| Tool    | Version                                                      |
| ------- | ------------------------------------------------------------ |
| Flutter | 3.29 or later (Dart 3.7)                                     |
| iOS     | Xcode 16 or later; the app runs on iOS 12 and up             |
| Android | JDK 17 and Android SDK 36; the app runs on Android 7.0 (API 24) and up |

### Run it

```sh
git clone https://github.com/ShubhamShrivastava26/fetchbox.git
cd fetchbox
flutter pub get
flutter run
```

`flutter pub get` resolves the whole workspace: the app and the four packages
under `packages/`. On iOS, `flutter run` installs the CocoaPods dependencies
the first time.

If an Android build fails with a Gradle or Java version error, point Flutter at
JDK 17:

```sh
flutter config --jdk-dir /path/to/jdk-17
```

### Build a release

```sh
flutter build apk --release --split-per-abi   # APKs in build/app/outputs/flutter-apk/
flutter build ios --release                   # then archive in Xcode
```

### Regenerate database code

The drift database code (`packages/data/lib/src/database.g.dart`) is checked
in. After changing the schema, regenerate it:

```sh
cd packages/data
dart run build_runner build --delete-conflicting-outputs
```

## Using Fetchbox

On first launch the app seeds two environments (JSONPlaceholder and httpbin) and
a "Getting started" collection, so there is something to send right away.

**Send a request.** Tap **New request**, type a URL, and tap **Send**. Tap the
method badge to change the method, and the title to rename the request. While a
request is in flight, the Send button becomes **Cancel**.

**Use variables.** Tap the environment chip (on Home or at the bottom of the
builder) to open Environments. Add a variable such as `baseUrl`, then write
`{{baseUrl}}/users` in any field. Values come from the active environment
first, then from Globals. Tap the lock icon on a variable to make it a secret:
its value moves to secure storage and is masked on screen.

**Import from cURL.** Tap the clipboard icon on Home and paste a command. In
Chrome DevTools, right-click a request and choose *Copy → Copy as cURL (bash)*.
On Android you can also share cURL text to Fetchbox from any app, and opening
the app with a cURL command on the clipboard offers to import it.

**Read the response.** Drag the sheet up for full height. In the tree, tap a
value to see it in full, long-press it to copy the value or its path, and use
the search bar at the bottom to jump between matches. **Raw** shows the body as
text and **Headers** lists the response headers.

**Organise.** Swipe a request right to pin it, or left to delete it (with
undo). Long-press it for Send now, Duplicate and Copy as cURL. In the builder,
**⋯ → Save to collection…** files a request into a collection or folder.
Every response is kept in **History**, newest first.

**Request settings.** **⋯ → Request settings** sets the timeout, whether to
follow redirects, and *Trust self-signed certificates* for local servers.

**Local servers.** Plain `http://` is allowed so you can reach a dev server on
your network, such as `http://192.168.1.20:8080`. From the Android emulator, use
`http://10.0.2.2:<port>` to reach your computer.

## Engineering highlights

**Large JSON without lag.** Decoding a big response with `jsonDecode` builds
millions of Dart objects, and copying that tree out of an isolate is slow.
Fetchbox makes one pass over the raw bytes in `Isolate.run` instead, and fills
flat `Int32List` arrays: depth, type, key and value offsets, parent and subtree
end. Collapsing a node skips straight to its subtree end, so the work depends
only on how many rows are visible. `ListView.builder` with a fixed `itemExtent`
keeps layout trivial and makes jumping to a search match instant. Each row
decodes only its own text. On a laptop the indexer handles a 5.3 MB document
with 540,000 nodes in about 170 ms (see `packages/core_json/test`).

**Bloc states drive the UI.** Sealed states (`RunIdle`, `RunSending`,
`RunSuccess`, `RunFailure`) drive the Send button, the progress ring and the
response sheet's spring. Send uses a `droppable` transformer, so a double tap
sends once. Search and import use `restartable`, so each keystroke cancels the
previous run.

**A cURL parser that survives real copy-paste.** The parser is tested against
real copied commands, including Chrome's *Copy as cURL*. It handles ANSI-C
`$'…'` quoting, Windows `^` escapes, bundled short flags, `--json`, `-G`,
multipart and Basic auth. Options it doesn't know become warnings, not failures.

**Motion with meaning.** Every animation shows a state change, lasts 150–250 ms
and eases out. Sheets use a spring. With Reduce Motion on, transitions are
instant, and a widget test checks it.

## Architecture

```
lib/
  app/            app shell and theme wiring
  design/         tokens (colour, type, spacing, motion) and shared components
  features/
    home/         saved requests and history
    builder/      request editor and send flow
    response/     response sheet and JSON tree
    environments/ variables and secrets
    import/       cURL import, Android share intent, clipboard prompt
    settings/     appearance and data
packages/
  core_model/     immutable request, auth, body and environment types
  core_engine/    variable resolution, query sync, cURL parser and writer
  core_json/      JSON indexer, tree model and search
  data/           drift database, secure storage, dio executor, body files
```

The `core_*` packages are pure Dart with no Flutter imports, so they test fast
and can run in isolates. Only `data` touches the platform.

**Data flow.** The editor holds a `RequestDraft`. On Send, `VariableResolver`
fills in `{{variables}}` (request, then environment, then Globals) and flags
any that are missing. The dio executor streams the body to a file, named by its
content hash, while it counts bytes. A history entry stores the metadata and
the file path. History keeps the newest 500 entries and removes body files no
longer in use.

| Bloc / cubit         | Job                                                     |
| -------------------- | ------------------------------------------------------- |
| `RequestRunBloc`     | Send and cancel. Send is `droppable`, so a double tap sends once. |
| `RequestEditorCubit` | Edits, URL–param sync, JSON validation, debounced autosave |
| `JsonTreeCubit`      | Expand and collapse over the flat index                 |
| `JsonSearchBloc`     | `restartable` search in a background isolate            |
| `ImportBloc`         | Parses pasted cURL as you type                          |
| `CollectionsBloc`, `HistoryBloc` | Streams from the database                   |
| `EnvironmentCubit`   | Active environment and the variable resolver            |

## Testing and CI

| Area | What is covered |
| ---- | --------------- |
| `core_engine` | cURL parsing with real copied commands, writer round trips, variable resolution, URL–param sync |
| `core_json` | Indexer checked against `jsonDecode` on random documents, invalid input, paths, expand and collapse, one-line previews, a 5 MB timing run |
| `data` | Seeding, secrets kept out of database rows, saved requests round-tripping through drift |
| App | `RequestRunBloc` (success, double tap, cancel, undefined variable, failure), `RequestEditorCubit`, Android back closing the response sheet, Reduce Motion |

Run everything:

```sh
flutter test
(cd packages/core_engine && dart test)
(cd packages/core_json && dart test)
(cd packages/data && flutter test)
```

GitHub Actions runs `dart format`, `flutter analyze` and all of the tests on
every push to `main` and on every pull request.

## Privacy

- No account, no analytics, no crash reporting.
- The only network calls are the requests you send.
- Requests, environments and history stay on the device. Secret values are kept
  in the iOS Keychain or the Android Keystore.
- Copy as cURL leaves secrets as `{{variables}}`.

## Roadmap

- Re-run a request and diff two responses
- Watch a JSON value on a home screen widget
- Timing waterfall (DNS, connect, TLS, first byte)
- Postman v2.1 collection import
- iOS share extension
- Share a request as a QR code
- Frame-timing numbers for a 10 MB response on a mid-range phone

## License

[MIT](LICENSE)
