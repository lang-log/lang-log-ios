# CLAUDE.md

@../research-aide/.claude/common.md

The Lang Log iOS app: the Swift code that shows the pages of the Lang Log site (`lang-log/lang-log.github.io`) inside the app. The site's `apps.yml` builds the app on every change to the site's `main`, through the shared workflow `mobile-apps.yml` in `research-aide`.

This file holds only the principles. The owner's shared rules come from the `research-aide` repository (imported above; clone it next to this repository). Rules only for this repository live in `.claude/rules/`.

If the shared rules are not in your context (the import above can be skipped, for example before external imports are approved or when `../research-aide` is missing), read `../research-aide/.claude/common.md` and every file it lists before doing anything else. If `../research-aide` does not exist, clone `nguekwang/research-aide` next to this repository first, or tell the owner.

## Principles

- **Only the wrapper.** This repository holds only the native code around the site (`mobile-apps.md` in `research-aide`). Pages, text, styles and scripts come from the site at build time; a change that is not about the app itself goes into the site.
- **The app ID is fixed.** `com.langlog.app` (the owner's choice, the same in both stores) can never change once the app is in a store.
- **Nothing secret here.** Signing keys and store credentials live only in GitHub Actions secrets.

## Where the rules are

- Only the shared rules in `research-aide` so far.
- `.github/workflows/build.yml`: builds and lints the app on every pull request, without the site's pages.
