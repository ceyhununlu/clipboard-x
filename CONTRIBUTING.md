# Contributing to ClipboardX

Thanks for helping. This project uses **trunk-based development**: short-lived
feature branches, pull requests into `main`, and releases driven by
[Conventional Commits](https://www.conventionalcommits.org/) via
[Release Please](https://github.com/googleapis/release-please).

## Workflow

1. Branch from the latest `main`:

   ```bash
   git checkout main && git pull
   git checkout -b feat/my-change
   ```

2. Make a focused change. **One concern per PR.**

3. Commit with [Conventional Commits](https://www.conventionalcommits.org/):

   | Prefix | When |
   | --- | --- |
   | `feat:` | New user-facing behaviour |
   | `fix:` | Bug fix |
   | `docs:` | Documentation only |
   | `test:` | Tests only |
   | `ci:` | CI / release automation |
   | `chore:` | Tooling, deps, non-user-facing maintenance |

   Examples:

   ```text
   feat: add plain-text export from the menu bar
   fix: keep search query when filtering images
   ci: bump macos-15 runner image
   ```

4. Run checks locally:

   ```bash
   make check     # build + every test; one line when it passes
   make verify    # the same tests, verbosely, then assemble the release bundle
   ```

   `make check FILTER=HistoryStore` runs a single suite. After changing how the
   app launches or shows its windows, `make smoke` starts a development copy
   and checks that the popup and Settings really appear.

5. Push your branch and open a **pull request against `main`**. GitHub Actions
   must pass before merge. **`main` is protected** — no direct pushes.

6. After merge, **Release Please** opens or updates a **Release PR** on `main`
   (for example `chore(main): release 1.1.0`). **Merge that Release PR** to
   cut a `v*` tag. The Release Please workflow then starts the CI workflow for
   that tag, which builds the universal DMG + zip, signs and notarizes them,
   and attaches them and the update feed to the GitHub Release.

You do **not** tag releases manually. If a release ends up with no files (its
build failed), the next push to `main` retries it; you can also run the **CI**
workflow by hand from the Actions tab and give it the tag.

## Running a development copy

```bash
make dev        # build and launch "ClipboardX Dev" (opens with ⌃⇧⌘V)
make dev-logs   # stream its log
make dev-stop
make dev-reset  # forget its history and preferences
```

**ClipboardX Dev** has its own bundle id, preferences, history folder and
shortcuts, and no auto-updater, so it runs next to an installed ClipboardX
without sharing or disturbing anything. `make run` and `make install`, by
contrast, launch the release build, which quits and replaces the copy you use
every day.

## Local builds

```bash
# Default: ad-hoc signed (same as CI / GitHub Releases)
make app
make dmg          # drag-to-Applications disk image only
make dist         # zip + DMG

# Optional: use your local Apple Development identity so Accessibility
# grants survive rebuilds. Requires Xcode signing set up on your Mac.
IDENTITY=auto make app
IDENTITY=auto make install
```

Never commit certificates, private keys, provisioning profiles, `.env` files,
or anything under `docs/superpowers/` (local planning notes).

## Code layout

| Target | Responsibility |
| --- | --- |
| `ClipboardCore` | Model, storage, settings — no AppKit |
| `ClipboardPlatform` | Pasteboard, hotkeys, Accessibility, paste, login item |
| `ClipboardUI` | Panel, menu bar, settings, composition root |
| `ClipboardX` | Executable entry point |

Prefer putting testable logic in `ClipboardCore` / `ClipboardPlatform` with
protocol boundaries. UI changes should stay thin.

[AGENTS.md](AGENTS.md) has a task-to-file map and the project's working rules;
it is written for coding agents but is the quickest orientation for anyone.

## First-time repository setup (maintainers)

After `gh auth login`:

```bash
chmod +x Scripts/setup-github-repo.sh
Scripts/setup-github-repo.sh
```

This creates the public repo (if needed), enables Dependabot security updates,
and protects `main`. Run it **after** the first CI workflow has completed at
least once so required status check names exist.

## Release signing secrets (maintainers)

Public Releases are **Developer ID signed + notarized** and publish a Sparkle
`appcast.xml`. Certificates never enter git — only GitHub Actions secrets.

1. Create a **Developer ID Application** certificate at
   [developer.apple.com](https://developer.apple.com/account/resources/certificates/list)
   (Apple Development alone is not enough).
2. Upload secrets (interactive):

   ```bash
   Scripts/configure-signing-secrets.sh
   ```

3. Ensure `SPARKLE_PRIVATE_KEY` is set (already configured for this repo). The
   matching public key is embedded in `Info.plist` as `SUPublicEDKey`.

Required secrets: `MACOS_CERTIFICATE`, `MACOS_CERTIFICATE_PASSWORD`, plus either
App Store Connect API (`APPLE_API_KEY_ID`, `APPLE_API_ISSUER`, `APPLE_API_KEY`)
or Apple ID notarization (`APPLE_ID`, `APPLE_APP_SPECIFIC_PASSWORD`, `APPLE_TEAM_ID`).

### When the release build fails at "Notarize DMG"

The reason is shown as an error on the run's summary page. The common one is
not a problem with the certificate or the secrets:

> HTTP status code: 403. A required agreement is missing or has expired.

Apple has published a new agreement that the account holder has to accept at
[developer.apple.com/account](https://developer.apple.com/account) (and, for
paid apps, in App Store Connect › Business). Accept it, wait a few minutes,
then retry the release as described under
[Workflow](#workflow): the next push to `main` does it, or run the **CI**
workflow by hand with the tag.
