# Contributing to Glossfield

## An icon for a missing app

Read [the art brief](docs/ICON-STUDIO.md). Work locally in `.local/`. A primary design is one original square, transparent, **128–512 px RGBA8 PNG** under 600 KB (`icons add` emits 256 px). Slugs are lowercase ASCII with single hyphen separators. Bundle IDs are the real identifiers, not paths. Use the display name for humans; a few legacy records use name fallback only.

```sh
./glossfield icons add my-app 'My App' org.example.MyApp .local/my-app.png
./glossfield icons sheet my-app
open .local/review.png
./glossfield icons apply && ./glossfield restart
```

### From local drafts to one pull request

1. `./tools/contribute my-app another-app` lists just those names and IDs and makes `.local/review.png`. No upload. Review the sheet and the metadata. New-app PRs use one primary design per app.
2. **The owner of the Mac must opt in to sharing these specific apps.** No private apps, employer identifiers, machine paths or raw inventories. Make sure the artwork is original and you have the right to contribute it under the project terms. Don't redistribute an icon extracted from someone else's app. Don't include real desktop captures.
3. With the GitHub CLI authenticated (`gh auth status`), run `./tools/contribute --publish my-app another-app`. The helper clones current upstream `main` into a temporary directory, copies only the selected app records and artwork, renders a dedicated contact-sheet screenshot, validates the PR diff, creates or reuses a personal fork, pushes a new `icons/…` branch and opens a PR with the image inline. It does **not** commit your working tree. Review the returned link. Mention how you made the images and any generation tools used.
4. **1–25 apps per PR**, counting the whole diff, not commits. Use a separate call and a separate approval for every batch. Keep code, documentation and icon submissions separate. If the branch pushed but opening failed, use the printed branch to finish the PR rather than sending duplicates.

Without `gh`, use a clean branch on a fork. `./glossfield icons export my-app` copies the selected drafts and a `previews/<digest>.png` sheet to this checkout. Inspect and commit only `icons/my-app/app.json`, `icons/my-app/icon.png` and that screenshot. Push the branch and include the screenshot in the PR body. For a revision, edit existing records, use `./glossfield icons sheet --pr my-app` and remove obsolete, **uncommitted** previews from your proposed changes. Don't remove previews from prior merged PRs.

A manual record looks like this:

```json
{"name":"My App","bundleIDs":["org.example.MyApp"]}
```

The folder `icons/my-app/` contains `app.json`, `icon.png`, and optionally `variants/<slug>.png` for curated alternatives. Run `./glossfield icons check` and, after committing, `./glossfield icons check --base origin/main`. The PR check enforces batch size, path isolation, fresh sheet name and dimensions, metadata, uniqueness and PNG checks. Humans still judge the image. Public screenshots are generated from the submitted artwork, not the contents of your screen.

## Code

- `Sources/` — Swift/AppKit shell, AppKit popups, Core Audio helper and usage sampler. The app deliberately leaves Apple's Dock installed.
- `Resources/` — fallback shell artwork and project logo. `icons/` is separate data to avoid changing code identity for icon updates.
- `tools/` — standard-library Python installer and catalog, Swift icon workshop. No package resolution at setup.
- `./glossfield build` — local, host-architecture bundle. `./glossfield install --dry-run` — read-only plan. Never install on a contributor's desktop for a build-only request.
- `tools/test` — portable workflow tests, mocked installation/rollback, native icon validation and CPU/memory checks. `tools/test --gui` additionally opens a short-lived test fan with a synthetic file and simulates pressure. `tools/render` downloads the separately licensed theme on first run (only if you are authorized to use it), then draws fixture desktops at 1440 and 840 pt under `.build/preview/`; inspect both for visual changes.
- Format Swift with `xcrun swift-format format --in-place --recursive Sources tests` and Python with Ruff (`--target-version py39 --line-length 100`). Keep installation compatible with Apple's `/usr/bin/python3`.

Don't commit build output, signing credentials, user defaults, icon service tokens, real app scans, downloaded themes, development logs or desktop screenshots. Keep tests offline, and report which OS, hardware and permissions you actually tested.
