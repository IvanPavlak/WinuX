# Project Guidelines

## Repository Overview

This is a centralized dotfiles repository that automates all system configurations across multiple machines and operating systems. It uses a PowerShell module architecture with a single `Configuration.psd1` as the central hub for Windows. Linux integrations is yet to be made.

**Before working on any task**, read the relevant context document:

- General repository work → `AI/Context/REPOSITORY_CONTEXT.md`
- Windows/PowerShell work → `AI/Context/WINDOWS_CONTEXT.md`

## Code Style

- **PowerShell conventions**: Read `AI/Instructions/PowerShellConventions.md` before writing or modifying PowerShell code
- **Output formatting**: Read `AI/Instructions/OutputFormatting.md` for function signatures, config entries, and documentation format
- **Configuration changes**: Read `AI/Instructions/ConfigurationPatterns.md` before modifying `Configuration.psd1`
- **Documentation updates**: Read `AI/Instructions/DocumentationStyle.md` before updating user-facing docs
- **Never use em-dashes**: always use a plain hyphen `-` instead of the em-dash character (U+2014), in all prose, comments, documentation, log messages, string literals, and commit messages. The em-dash must not appear in any managed file. See `AI/Instructions/OutputFormatting.md`. (The sole exception is the browser-title regex classes in `Configuration.psd1` `BrowserGroups` and `Window/Layouts/*`.)

## Documentation Updates (Required)

**Docs are always kept up to date.** ANY change - not only to functions - that adds, removes, or alters observable behavior, structure, configuration, data, workflow, or usage MUST update the corresponding documentation in the SAME change. Docs are never a follow-up task: a change that touches a documented surface without updating its page is incomplete. When in doubt about whether a change is user-facing, assume it is and update the docs. The exported-function case below is the most common instance of this rule, not the whole of it - see the trigger lists for the non-function surfaces (configuration, data files, bootstrap flow, AI system, pages) that are equally covered.

Since the 2026-06 documentation refactor, the docsify docs under `docs/` are the **SINGLE SOURCE OF TRUTH**. `README.md` at the repo root is now a **minimal pointer** (logo + intro + demo-video placeholder + link to the docs) and carries NO function reference. NEVER add `#### [Name]` function entries, a function Table of Contents, or per-function content to README, and do NOT update README when a function changes.

Every change that adds, renames, removes, or modifies the **behavior, parameters, or signature** of an exported PowerShell function MUST be reflected in the docs in the same change:

- `docs/winux/modules/<Module>.md` - the function reference. ONE man-style entry per function = a `## [FunctionName](<github-source-url>)` heading followed IMMEDIATELY by a contiguous `- **Key:** value` bullet block (Description first, then Parameters / Usage / Alias as applicable; omit a bullet when not applicable). Optional human-only prose, parameter tables, examples, and a `**See also:**` line may follow after a blank line. Entries are alphabetical within the page.
- The module `.psd1` `FunctionsToExport` - keep it in sync when adding/renaming/removing a function.
- `docs/winux/configuration/guides/<module>/<Function-Name>.md` - the function's configuration guide. EVERY exported function has exactly one, named after it. Use the FULL template when the function reads configuration and the STUB template when it does not (see `AI/Instructions/DocumentationStyle.md` for both templates and the mandatory sentinel sentence). Add the function to the module's `docs/winux/configuration/guides/<module>/README.md` index in the same change.
- `docs/winux/docs_overview.md` - internal maintenance reference (process + per-module index); update it when adding/renaming/removing a function.
- `docs/winux/_sidebar.md` - only when adding/removing a page (not for per-function changes). Per-function guides are NOT sidebar entries - the 11 module index pages are.

`List-Functions` (Helper module) PARSES the module pages. After adding/renaming/removing a function, update its entry alphabetically in `modules/<Module>.md`, update the module `.psd1` `FunctionsToExport`, and run `List-Functions -ListDiscrepancies` (must report none).

**Fork-only functions (the Custom area):** functions not (yet) shipped by WinuX live under `Windows/PowerShell/Modules/Custom/<Module>/Functions/` and are documented with the SAME man-style entry format in `docs/custom/<module>.md` (the heading link points at the fork's source URL). Their name goes in `Custom.psd1`'s `FunctionsToExport` (the fork-owned manifest, not an engine module's) - which is what makes them autoload - and `List-Functions -ListDiscrepancies` checks them against their `docs/custom/` pages. Graduation into WinuX follows `Windows/PowerShell/Modules/Custom/README.md`.

Use **genericized example values** in docs (placeholders like MyProject, MyRepo, GroupName, Work-PC) - no real personal/work identifiers.

Triggers that require a docs update:

Functions (module reference):

- New exported function (add a `## [Name](url)` man-style entry alphabetically in the matching `docs/winux/modules/<Module>.md`, add it to `FunctionsToExport`, update `docs_overview.md`, AND create its configuration guide `docs/winux/configuration/guides/<module>/<Function-Name>.md` - full template if it reads configuration, stub template otherwise - plus its row or link in that module's `guides/<module>/README.md` index)
- Renamed function (rename the entry and its `FunctionsToExport` line; update `docs_overview.md`; rename the guide file to match the new name and update the module index and every inbound link to it)
- Removed function (remove the entry and its `FunctionsToExport` line; update `docs_overview.md`; delete its guide file and its module-index entry)
- New/changed fork-only function (same entry format, but in `docs/custom/<module>.md`; its name goes in `Custom.psd1` `FunctionsToExport`, not an engine module's)
- Parameter added/removed/renamed (update the `**Parameters:**` bullet in the module page entry)
- Behavioral change visible to a caller (update the `**Description:**` bullet in the module page entry)
- New cross-function interaction (e.g. function A now invokes function B for recovery) - note it in the relevant module page entry

Everything else (equally required):

- Configuration schema change - new/renamed/removed `Configuration.psd1` key, changed placeholder, or new machine type - update `docs/winux/configuration/configuration-reference.md` (and `docs/winux/configuration/placeholder-system.md` / `docs/winux/configuration/machine-types.md` as applicable), AND update the configuration guide of EVERY function that reads the key (its `## Configuration Keys` table, its `## Decisions`, and its `## Complete Example`). A function that starts reading configuration is upgraded from the stub template to the full template in the same change; a function that stops reading configuration is downgraded to the stub template in the same change
- Package or data-file change - `WinGetApps.csv`, Scoop, or Chocolatey app lists, or any `Data/` CSV - update `docs/winux/reference/software-list.md`
- Bootstrap / install / provisioning-flow change - new step, reordering, new package manager, or changed first-run behavior - update the relevant `docs/winux/getting-started/*.md` page (and `docs/winux/modules/bootstrap.md`)
- AI system change - new/renamed/removed prompt, agent, instruction, provider, or template under `AI/` or `.github/` - update `docs/winux/ai/agent-system.md` / `docs/winux/ai/overview.md`
- New user-facing gotcha, failure mode, or workaround - add it to `docs/winux/reference/troubleshooting.md`
- New or removed doc page or module - update `docs/winux/_sidebar.md` and `docs/winux/docs_overview.md`
- Governance/convention change - if you change a rule in `Windows/AGENTS.md` or an `AI/Instructions/*` file, mirror it in the other governance surfaces that state the same rule (`AGENTS.md`, `AI/Instructions/`, `.github/instructions/`) so they never disagree

Triggers that do NOT require a docs update:

- Internal refactors with no behavior, signature, config, or data change
- Comment-only / formatting-only changes
- New tests
- Memory file updates

Skipping required documentation updates is treated the same as leaving the change incomplete.

## Architecture

- **Entry point**: `Microsoft.PowerShell_profile.ps1` → Bootstrap module → loads all other modules
- **Config hub**: `Windows/PowerShell/Configuration.psd1` - single source of truth for all settings
- **Modules**: located in `Windows/PowerShell/Modules/` - AI, Application, Bootstrap, Configuration, Git, Helper, Logging, System, Window, Workflow, Tests
- **Placeholder system**: `{Dev}`, `{User}`, `{MachineType}`, `{RepoRoot}`, `{AppData}` - expanded at runtime via `Expand-ConfigPaths`
- **Machine types**: PC, Laptop, Work, Test - detected from hostname

## Conventions

- Functions follow `Verb-Noun` naming with comment-based help (`.SYNOPSIS`, `.DESCRIPTION`, `.PARAMETER`, `.EXAMPLE`)
- Never write nested functions. Extract helpers into top-level functions in their own `.ps1` file, or into a separate helper script when working in script-only code.
- Each module uses `.psd1` manifest + `.psm1` loader + `Functions/` directory pattern
- Configuration entries use placeholder paths for machine independence
- Browser groups, workspaces, projects, and symbolic links all follow hierarchical hashtable patterns in `Configuration.psd1`
- Never remove or rename a `Configuration.psd1` key or an exported function, or change a signature incompatibly, in one step. Deprecate it first: keep the old shape working (the key still read, or an alias or wrapper that warns), and record it under `### Deprecated` in `CHANGELOG.md` with the migration and in the `Deprecated` map of `Modules/Tests/ContractBaseline.json` with the version it ships in. Removal waits for the next MAJOR release (see `VERSIONING.md`). The `Infrastructure-Contract` test enforces this in CI: it fails any removed function, parameter or key, any newly mandatory parameter, and any release whose version bump disagrees with its changelog sections. The cost is deliberate - old shapes keep working until a MAJOR
- Tests use Pester framework in `Modules/Tests/`
- Every new exported function should include corresponding tests in `Windows/PowerShell/Modules/Tests/Modules/<Module>/`
- Tests should validate behavior, side effects, branching, and edge cases; do not add tests that only assert output message text
- A test file whose value is real I/O (real git, real processes, real waits, real network) carries `-Tag 'Integration'` on its top-level `Describe`, so `Run-Tests -Quick` can skip it; a file that is slow only because it is large stays untagged

## Running Tests (Delegate to the Developer)

Do NOT run the test suite yourself - no `Import-Module` + `Invoke-Pester`, and no ad-hoc bootstrap/harness scripts. `Modules/Tests/Invoke-TestSuite.ps1` already is the harness: it bootstraps its own hermetic worker sessions, so a hand-rolled one only reproduces it worse. Instead, after you add or change functions or tests, give the developer the exact `Run-Tests` command in a single line and ask them to run it and report any failures back to you.

- **Scoped to what you changed (preferred):** `Run-Tests -TestName "<ChangedFunctionOrPattern>"` - matches `*<pattern>*.Tests.ps1`. Run it once per changed area, e.g. `Run-Tests -TestName "Resize-Windows"`. List every command when several areas changed.
- **Repository coherence (docs, manifests, guides, contract):** `Run-Tests -TestName "Infrastructure"` - runs the `Infrastructure-*` gate: documentation links, manifest completeness in both directions, the docs/winux/modules function reference (both directions plus alphabetical order), the per-function configuration guides, and the contract gate (no removed function, parameter or configuration key without a shipped deprecation, and version bumps that match their changelog sections). Hand the developer this command after any change to exported functions, manifests, or documentation pages.
- **Whole suite (only for broad/cross-cutting changes):** `Run-Tests`.
- **Faster modes the developer may use:** `Run-Tests -Changed` runs only the test files the branch's changes can affect (conservatively; it prints why each file was picked, and runs everything for a change whose consumers it cannot see; `-Changed -ListOnly` only prints the selection), and `-Quick` skips the `Integration` tier. Neither replaces the full `Run-Tests` before merging. Keep handing over `-TestName` commands until the selector audit shows `-Changed` rarely misses.
- **Diagnosing a failure:** the developer can paste the run log the verdict points at (`Modules/Tests/Results/TestRun_<timestamp>.log`) - it already holds the full per-test output. `-Detailed` echoes the same thing to the console.

State which tests each command covers, then wait for the developer's pass/fail report before treating the change as verified. Only run tests yourself if the developer explicitly asks you to.

## Releases

A pull request the maintainer has you open ships as its own release; a contributor's leaves its entries under `## [Unreleased]` (`Windows/CONTRIBUTING.md`).

- Move the `## [Unreleased]` entries of `Windows/CHANGELOG.md` under a new `## [x.y.z] - YYYY-MM-DD` heading, and keep an empty `## [Unreleased]` above it. The bump follows `VERSIONING.md`: PATCH for `### Fixed` only, MINOR when there is an `### Added`, `### Changed` or `### Deprecated`, MAJOR for `### Removed` or `### Breaking`.
- Edit the link footer at the bottom of `Windows/CHANGELOG.md`: point `[Unreleased]` at `compare/winux/vx.y.z...HEAD` and add `[x.y.z]: .../compare/winux/v<previous>...winux/vx.y.z` above the previous release's line.
- Stamp the contract baseline yourself with `Run-Tests -UpdateContractBaseline` (it runs no tests, so it is not one of the runs you leave to the developer), so `ContractBaseline.json` names the new version.
- Say so in the pull request: "Released as **x.y.z** (MINOR), with the contract baseline stamped."
- In a fork that mirrors WinuX, the same changelog heading and baseline go into the fork's copies.

## AI System

- Centralized AI configuration lives in `AI/` - provider-agnostic, human-readable
- Machine-global agent guardrails are a rules item of the AI artifacts layout: the base ships the skeleton `AI/Rules/example/CoreAiRules/RULES.md`, a fork writes its own in `AI/Rules/own/<Name>/` (deployed as an opt-in Bootstrap step with Claude Code managed-settings enforcement - see `docs/winux/ai/coreairules.md`); they restate the CRITICAL SAFETY policy below and never replace it
- AI artifacts (skills, mods, rules, prompts, agents) live under `AI/<Kind>/<source>/<item>`: `own` for the user's own, `winux` for WinuX's product skills (`winux-configurator`, `document`), `example` for the example rules, and vendored sources; `Deploy-AiArtifacts` links them into the apps `AiArtifacts.Deploy` names (see `docs/winux/ai/artifacts.md`). WinuX ships the mechanism, not the user's prompts or agents
- Besides those folders, `AiArtifacts.Checkouts` links a local repository's items straight from its working tree and `AiArtifacts.Manifests` names a tab-separated manifest of pinned third-party items, cloned into `%LOCALAPPDATA%\WinuX\ai-manifests` (never into a repository); precedence is `own`, checkouts, `winux`, `example`, vendored, manifests
- AI profiles (`AiProfiles`, off in the base; `docs/winux/ai/profiles.md`): one per machine, resolved by `Resolve-AiProfile` (`WINUX_AI_PROFILE`, then the profile `Switch-AiProfile` set, then the hostname map, then the default) and honoured by every AI deploy function. The Claude Code managed settings are an administrator-owned rendered copy (`Deploy-AiManagedSettings`), never a link: the profile's Plan is pinned with `forceLoginOrgUUID`, and the ownership guard `AI/Hooks/ai-ownership-guard.sh` and the repository policy hook `AI/Hooks/ai-repository-policy.sh` (each one file for WinuX and Foundation, a `mirror` line in both manifests) are wired in with `ai-profile.conf`; the profile's `Policies` give each repository a trust level (`autonomous`, `branch`, `draft`, `edit`, `readonly`, `blocked`). `Test-AiProfile` checks a machine, `Initialize-AiProfile` walks its sign-ins, `Switch-AiProfile` moves it to another profile
- Use the `document` skill to generate documentation from code comments
- Configuration functions in `Modules/Configuration/` for reliable configuration modifications

## ⚠️ CRITICAL SAFETY - Never Act Destructively On Your Own

You are NEVER allowed to commit, push, or perform ANY destructive or irreversible operation on your own initiative - EVER. Each such action requires an explicit, in-the-moment instruction from the user for that specific action. General prior approval, "continue", "do everything", or your own judgment do NOT count as permission.

Never do these without the user explicitly asking for that exact action in the current turn:

- `git commit`, `git push`, `git reset`, `git rebase`, `git branch -D`, `git checkout -- <file>`, tag or force operations, or anything that writes to git history or a remote
- Deleting or overwriting files/directories the user did not ask you to change (`Remove-Item`, `rm`, mass overwrites)
- Creating a branch that tracks a remote branch under a different name (`git switch -c <branch> origin/master` does; use `--no-track`), or changing upstream tracking, remotes, or git configuration - a branch tracking the default branch sends the next plain `git push` straight onto it, skipping the PR
- Restructuring or moving core folders, or any other hard-to-reverse change

If such an action seems warranted, STOP and ask first, stating exactly what you intend to do, and wait for explicit confirmation. Default to the least destructive path. Creating/editing files for the task at hand and running read-only/verification commands are fine.
