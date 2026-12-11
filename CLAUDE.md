---
type: architecture
links:
  - rel: see-also
    to: README.md
    note: human-facing counterpart
  - rel: see-also
    to: docs/FOLLOWUPS.md
    note: deferred work — what is next
---
# Manicule

A native macOS (14+) menu-bar app that is the system default browser: every http, https and
file (HTML document) link goes through it and it alone decides where the link opens; a `file`
URL has no host, so it reaches the picker unless a non-host rule matches it. Other schemes are
logged and dropped. Targets are browser **profiles**
(Chrome and Chromium from `Local State`, Firefox from `profiles.ini`, Safari as one target),
not just browsers; flotilla (a document workspace) is found only when installed, with its windows
as profiles and its groups as unstored targets under ⋯, read from its manifest on every link
(`Flotilla`; flotilla's README documents the manifest file and the `flotilla://open` URL); cooee
(Google Meet calls in per-account profiles) is found the same way, its profiles stored targets
read from its `profiles.json` and opened with `cooee://join` (`Cooee`). The `Browser` enum names every target kind. One Swift package, no Xcode project; Sparkle (the executable's in-app updates) is the app's one third-party dependency; Exhaust (property tests) is the tests'.

**What's next:** `docs/FOLLOWUPS.md` — deliberately deferred work.

## Layout

```
Package.swift
VERSION                  # the one version source
justfile                 # recipes: `just` lists them
Sources/ManiculeCore/    # all logic — unit-tested
Sources/manicule/        # the AppKit shell (executable): menu bar, picker panel, Settings
Resources/Info.plist     # bundle template; `just bundle` fills its version (from VERSION)
install.sh               # curl-pipeable installer: latest release, team ID + notarization checked
Resources/AppIcon.svg    # app icon source; `just icon` regenerates the tracked AppIcon.icns
Tests/ManiculeCoreTests/ # unit tests for ManiculeCore
Tests/maniculeTests/     # the shell
```

Logic lives in `ManiculeCore` and is unit-tested (routing is pure); `Sources/manicule` is the
thin AppKit shell. Anything testable without a window belongs in `ManiculeCore`.

## Routing order

Evaluated in order; the first that resolves wins.

1. **Account in the URL** — a Google URL carrying an email (`authuser=<email>`, `/u/<email>/`)
   routes to the target whose email matches: a Chrome or Chromium profile signed into it (from
   `Local State` `profile.info_cache.<dir>.user_name`, read at runtime). A numeric `/u/1/` index
   is not an account and gets no built-in meaning.
2. **Rules** — URL matchers (host, path, query, contains, regex; all must hold) plus an optional
   source app → target. Ordered, first match wins, opens immediately. `⌥⏎` in the picker creates
   a host-suffix rule.
3. **Picker** — icon strip under the cursor: the **pinned** targets grouped by browser, then a
   ⋯ tile whose menu holds the other available targets. Pre-selected on the last target chosen
   for the Google file ID, else for the host (⋯ when that target is unpinned), else the first
   tile; a last choice the link's picker doesn't show is ignored (`Router.pickerLayout`).

A **Meet link** (`meet.google.com`) while cooee is available: step 1 matches cooee profiles only,
so a Chrome profile in the same account is passed over; rules apply as usual; the strip is every
cooee profile (plain cooee when it has none) and ⋯ holds everything else. Any other link never
opens in cooee: cooee targets are skipped in step 1, in rules and in the picker. Without cooee,
Meet links route like any other.

Only **available** targets count: found by this run's discovery, or in a browser whose profile
file can't be read yet. Any other target is dangling in every step and left out of the picker;
Settings still lists it, marked "Not found on this Mac".

Order: `Config.browserOrder` orders the browsers, `targets` orders profiles within a browser
(`Config.orderedTargets`); the picker and Settings' sections both follow it. `visible` is the
stored list of pinned targets.

## Profiles

macOS withholds Chrome's `Local State` and Firefox's `profiles.ini` until the user picks that
exact folder in an open panel (Settings → General → Grant Access…); Chromium's is readable.
Discovery runs at launch, when Settings opens and after a grant. Profiles found later merge into
the config **unpinned**; discovery refreshes emails but never renames, reorders, pins or removes a
target.

A Google file opens in the profile's web app when installed there:
Chrome's binary with `--profile-directory=<dir> --app-id=<id> --app-launch-url-for-shortcuts-menu-item=<url>`.

## Conventions

- The app opens without the picker only on an email in the URL or a user-made rule. A last
  choice (per document or per host) pre-selects; it never auto-opens.
- Pinning doesn't apply to cooee: its profiles are always the Meet strip, so Settings disables
  their Pinned toggle, and a rule's **Opens in** offers cooee only when the rule can match Meet
  (`Rule.canMatchMeet`).
- Opening a link leaves the URL untouched; only Copy strips tracking parameters.
- No personal data in tracked code: targets, names, rules, last choices and history live
  in runtime config under Application Support, discovered from the browsers' own profile files.
- Chrome's shared web-app shims are never touched; generated per-profile launchers live in
  `~/Applications/Manicule Launchers/`.
- The config decodes across versions: every non-identity key of `Config`, `Rule`, `Target` and
  `HistoryEntry` has a default, so an added or missing key never makes a config "corrupt".
- Bundle id `com.lockyc.manicule` is fixed: default-browser registration is keyed to it.

## Branches and releases

Every release reads `docs/release-queue.md` first and runs each entry it makes due.

`main` + `dev`. All work commits to `dev` and is pushed immediately; `main` advances only by a
fast-forward to `dev` at release. `VERSION` is the single version source; tags are
`v<VERSION>`, each with a GitHub release carrying notes, `Manicule.zip` and the Sparkle
`appcast.xml` that `SUFeedURL` reads. Cutting a release: bump `VERSION` and curate `README.md` on
`dev`; the signed build, tag and publish are the fleet's `lockstep.sh release manicule`. The
release interface: `just gate`, `VERSION`, `just bundle` (signs `.build/Manicule.app` with
`APPLE_SIGNING_IDENTITY`, hardened runtime, nested Sparkle helpers first; else the keychain's Developer ID, else ad-hoc), the
`app` and `info_plist` variables, `just sparkle-bin`. `install.sh` installs the latest release.

## Build & test

`just test` (unit tests), `just gate` (pre-merge gate), `just bundle`, `just install`, `just run`.
