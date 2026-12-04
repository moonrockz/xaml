# Agent instructions

This is a MoonBit monorepo that brings XAML to MoonBit. The first capabilities are XAML readers
and writers over a XAML node stream, object construction from XAML, and dependency objects with
dependency properties. Read README.md for the actual implementation status. Do not claim that
scaffold packages implement their documented contracts.

## Toolchain and checks

- mise pins every tool in `.config/mise/config.toml`. Run `mise trust` and `mise install` once.
- Keep the MoonBit version and all platform URLs in sync, together with `tools/moonbit-core-pin.json`
  and the `hustcer/setup-moonbit` versions in `.github/workflows/`.
- `moon.work` lists all members. Libraries go under `pkgs/`.
- Write automation in cross-platform MoonBit `scripts/*.mbtx`, with mise tasks invoking `moonx`.
- Pin third-party imports. Use `moonbitlang/async` for processes, files and stdio,
  `moonbitlang/core/env` for arguments, environment and nonzero exits.
- `@env.args()[0]` is the script binary. Arguments begin at index 1.
- Prefer compiler, formatter, linter and focused tests for mechanical issues.
- Put runnable doc examples in `mbt check` fences in `README.mbt.md` files.
- Run `mise run format` before committing MoonBit code.
- `mise run lint`, `mise run validate` and `mise run test` must pass before pushing.
- `mise run check` adds all-target builds. Run `mise run test:scripts` after task changes.
- Install lefthook hooks with `mise run hooks:install`.
- Use Conventional Commits in plain English without AI attribution or Co-Authored-By lines.

## OpenSpec

- OpenSpec uses the default `spec-driven` schema and is pinned through mise. Project context and
  artifact rules are in `openspec/config.yaml`.
- Keep current specifications in `openspec/specs/`, active changes in `openspec/changes/`, and
  completed changes in `openspec/changes/archive/`.
- Workflow skills are generated in `.agents/skills/` for Codex, `.claude/skills/`, `.github/skills/`,
  `.cursor/skills/` and `.grok/skills/`. Do not edit them by hand.
- Plan with `openspec-propose`, implement with `openspec-apply-change`, and finish with
  `openspec-archive-change`. Invoke skills with `$` in Codex and `/` in Claude, Copilot, Cursor and Grok.
- After changing specs or proposals, run `mise run openspec:validate` (part of `mise run validate`).
- Regenerate skills with `mise run openspec:sync` after upgrading the pinned CLI. It fixes the
  workflow set to `core` and delivery to `skills` with an isolated config under `_build/`, so
  global OpenSpec preferences do not change.

## XAML library

`pkgs/xaml` is the `moonrockz/xaml` module. Its README defines the intended package boundaries.
`pkgs/dependency-object` is the `moonrockz/dependency-object` module. It imports nothing from `moonrockz/xaml`, whose package
`schema` is the only one there that imports it.
`pkgs/dependency-object-probes` has its tests that need code for one target, and is never published.
`pkgs/xaml-codegen` is the `moonrockz/xaml-codegen` module, a program that writes codecs from attributes. No module imports it.
`pkgs/xaml-codegen-probes` has types with its code and their tests, and is never published. After a change to the program, to these
types or to the examples in its README, run `mise run generate`. `mise run lint` fails when the code is not up to date.
Implement capabilities with acceptance examples. Never add a successful stub reader or a no-op writer.

- Follow [MS-XAML-2017] for language behavior. Compare with System.Xaml and WPF where they apply,
  and record each deliberate difference in the OpenSpec design.
- MoonBit has no runtime reflection. Types, members, factories, setters and value converters come
  from explicit schema registrations.
- Readers report diagnostics with source positions. They never panic on malformed input.
- Node stream values are immutable. A reader and a writer that round trip a document preserve the
  node stream, including namespace declarations.
- Readers, writers and traversals use explicit work stacks. Do not recurse through input-controlled nesting.
- Dependency property identity, metadata and default values are immutable after registration.
  Document value precedence and change notification order, and test them.
- Use property tests and deep-input stress cases on wasm, wasm-gc, js and native.

## Website

`mise run build:site` builds <https://moonrockz.github.io/xaml/> with Telescope from `docs/`, the READMEs of the packages, the
API documentation and `site/pages/index.html`. `.github/workflows/site.yml` deploys it from main.

- `site/site.json` lists the packages and their order. Add a new package with a README there.
- Link from one page to another with relative paths between the Markdown files. The build fails on a broken link or anchor.
- The logo and its sizes are described in `docs/assets/brand/README.md`.

## Working documents

`.dev/` is ignored local space for working specs, plans, scripts and output. Never stage it.
Do not put working plans under `docs/`. Commit reader-facing documentation intentionally.

## Releases

- Root `moon.mod` is the version source. `validate:versions` checks all members and version functions.
- `0.0.0` is an unpublished scaffold. Do not publish it.
- Read `.claude/skills/release-manager/SKILL.md` for release and troubleshooting instructions.
- `mise run release:prepare -- X.Y.Z` requires clean main and creates a local release branch.
  It runs the shared version setter and prepends a git-cliff changelog section.
- Replace the highlights placeholder, run all gates and commit `chore(release): vX.Y.Z`.
  Push and open a PR when authorized.
- After merging, manually dispatch `release.yml` with that version and `dry_run=true`.
  A separate dispatch with `dry_run=false` publishes immutable mooncakes.io versions.
- `scripts/publish.mbtx` publishes the public modules in dependency order with transient retries
  and duplicate handling. Keep its module list in sync with moon.work, `public_modules` in
  `scripts/release.mbtx` and the README.
- Rerun failed jobs on transient failures. Never replace tags or published versions.

## Tracking

Use Beads for all work. Database `xaml` syncs only with `git+https://github.com/moonrockz/xaml.git`.

- Fresh clone: `bd bootstrap`. With no remote data: `bd init -p xaml`.
- `bd prime` prints the workflow; `bd ready` lists unblocked work.
- Claim before starting with `bd update <id> --claim`; close when complete; sync at session end.
- Each OpenSpec change has an owning epic. Each numbered task group has a child task.
- Sync Beads data with `bd dolt pull` and `bd dolt push`; the data lives in this repository under `refs/dolt/data`.
