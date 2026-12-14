# ts-agent-guardrails

Guidelines and guardrails that help AI coding agents write correct, well-tested TypeScript and React. They work with any agent that reads `AGENTS.md` or [Agent Skills](https://agentskills.io/specification): Claude Code, Codex, Copilot, Cursor, Gemini CLI, and others.

The core problem: TypeScript only helps when its errors are allowed to do their job, and agents treat every error as an obstacle to remove. The quickest way to make a type error go away (`any`, a cast, `!`, `@ts-ignore`) removes the one signal that would have shown the agent the rest of the change. This package tells agents how to respond to the compiler, asks them to write the types and docblocks that make its errors useful, and gives them a check that can catch it when they don't.

## Layers

The rules come in three layers, from the most general to the most specific. A project installs the ones that describe it.

| Layer | Applies to | Covers |
|---|---|---|
| `testing` | Any project, in any language | Behavior-driven tests driven by user interactions, testing at the edges of a domain, test doubles, never weakening a check |
| `typescript` | Any TypeScript project | Type safety without casts or suppressions, data boundaries, docblocks, modules, testing tools, suggested lint rules |
| `react` | React and React Native apps | Components, state, hooks, rendering, component tests, React Native notes |

## How it reaches the agent

| Part | What | Why |
|---|---|---|
| **Always-on rules** | A short block in the project's `AGENTS.md` | The rules that must never be missed. Kept short because agents load it on every task. |
| **On-demand reference** | The `ts-guardrails` Agent Skill: `SKILL.md` and `references/` | The full guide with examples, loaded only when relevant so it doesn't use up context. Agents without skill support can still read the files by path. |
| **Enforcement** | `scripts/check.sh`, a tsconfig base, and an optional Claude Code Stop hook | Agents learn from feedback. A failing check works where a rule the agent forgot doesn't. |

## Layout

```
install.sh                    copies the skill into a project, then runs its setup.sh
VERSION
guide/code-style-guide.md     the full guide, in one file: the source for most references
docs/                         research behind the guide: what was measured and why the rules say what they do
tools/split-guide.py          splits the guide into the skill's reference files
skills/ts-guardrails/         the Agent Skill, vendored into each project as-is
  SKILL.md
  references/                 core rules for each layer, diagnostics, and the guide's sections
  scripts/check.sh            the definition of done
  scripts/changed-lines.mjs   keeps only the findings on changed lines
  scripts/workspaces.mjs      lists a workspace's packages for the other scripts
  scripts/stop-hook.sh        Claude Code Stop hook
  scripts/setup.sh            wires the skill into the project it is installed in
  assets/tsconfig.guardrails.json
  assets/ts-guardrails.env.example
tests/run.sh                  end-to-end tests against a fixture project
tests/validate-skill.py       checks the skill against the Agent Skills spec
.github/workflows/ci.yml      runs both on every pull request
```

`guide/code-style-guide.md` is the single source for the guide. Edit it, then run `tools/split-guide.py` to regenerate the reference files. The validator fails when they're out of date. It also checks the guide's examples: in each section the `Don't` example comes before the `Do`, a `Don't` block starts with `// ❌ Don't` and tags its file path `(anti-pattern)`, and a `Do` block starts with `// ✅ Do`. Agents tend to copy the last example they read, and often read a code block without the label above it. Three kinds of reference are written by hand: the `core-rules*.md` files, which the skill's `setup.sh` copies into `AGENTS.md`, and `diagnostics.md`.

## Install into a project

There are two ways to install. Both leave the project the same, and both end with files to commit.

| Way | Steps |
|---|---|
| [With a clone](#with-a-clone) | Clone this repo, then run `install.sh` on the project |
| [With a skills CLI](#with-a-skills-cli) | `npx skills add`, then `/ts-guardrails setup` in the agent |

### With a clone

```bash
git clone https://github.com/curiosity26/ts-agent-guardrails.git ~/src/ts-agent-guardrails
```

```bash
~/src/ts-agent-guardrails/install.sh path/to/project
```

| Option | Effect |
|---|---|
| `--testing-only` | Install one layer: `testing`. For projects that don't use TypeScript |
| `--typescript` | Install two layers: `testing` and `typescript` (the default for a new install) |
| `--react` | Install all three layers: `testing`, `typescript` and `react` |
| `--claude-hook` | Also registers a Claude Code Stop hook that runs the check before Claude finishes (needs `jq`, otherwise it prints the snippet) |
| `--no-claude` | Skip the Claude Code adapter |
| `--copy` | Copy the skill into `.claude/skills` instead of symlinking it (for Windows) |
| `--force` | Replace the vendored skill even if it has local edits |

With no layer option, an update keeps the layers the project already has.

### With a skills CLI

A skills CLI such as Vercel's [`skills`](https://github.com/vercel-labs/skills) can put the skill in a project without a clone. It installs the skill folder and nothing else, so the skill has to be set up afterwards. Setup does everything `install.sh` does after copying the folder.

```bash
npx skills add curiosity26/ts-agent-guardrails
```

Then ask the agent to set it up, in an agent that can invoke a skill by name, such as Claude Code:

```
/ts-guardrails setup react
```

| What you type | Layers turned on |
|---|---|
| `/ts-guardrails setup testing` | `testing` |
| `/ts-guardrails setup typescript` | `testing` and `typescript` |
| `/ts-guardrails setup react` | `testing`, `typescript` and `react` |
| `/ts-guardrails setup` | The layers the project already has |

Or run the skill's `setup.sh` yourself. It takes the same options as `install.sh`, except `--force`:

```bash
bash .agents/skills/ts-guardrails/scripts/setup.sh --react
```

The CLI decides where the folder goes. For Claude Code alone it copies it to `.claude/skills/ts-guardrails/`, so use that path when you run the script yourself. For several agents it puts it in `.agents/skills/ts-guardrails/` and links the others to it. `setup.sh` works from either place, and the paths it writes into `AGENTS.md` and the Stop hook follow the skill.

The `skills` CLI needs Node.js 22.20 or later, and sends usage data unless `DISABLE_TELEMETRY=1` or `DO_NOT_TRACK=1` is set.

### Where it applies

The skill applies to the folder it is installed in, and to everything below it. Nothing is detected or decided for you: where you install it is the scope.

| Installed in | Applies to |
|---|---|
| The root of a repository | The whole repository. In a workspace, every package inherits it |
| One package of a workspace | That package. Setup writes its files there, and its check looks at nothing outside it |
| A subfolder of a larger repository | That subfolder, in the same way |
| Your home folder, for your whole account | Nothing. `setup.sh` stops and says to install it into a project |

A skills CLI installs into the folder you run it from, so running it inside `packages/web` gives that package its own install.

With the skill at the root, one folder can still be different. Name the folder when setting up:

```
/ts-guardrails setup react packages/web
```

```bash
bash .agents/skills/ts-guardrails/scripts/setup.sh --react packages/web
```

That folder gets its own `AGENTS.md` block and its own `.agents/ts-guardrails.layers`. The block holds only what the root doesn't already give, and points back at the root's copy of the skill. The nearest files win:

| In the folder | Effect |
|---|---|
| `.agents/ts-guardrails.layers` | Its layers. Without `typescript`, the check's TypeScript steps leave the package out |
| `.agents/ts-guardrails.env` | Its own `GUARDRAILS_TYPECHECK_CMD` and `GUARDRAILS_TEST_CMD`, run in that folder |
| Its own install of the skill | That copy checks the package, and the root's check reports it as the `nested` step |

Two limits come from how agents read rules files:

- **A folder can add rules, not remove them.** With React at the root, a plain Node package still loads the React rules. Its block says they don't apply there, but can't unload them.
- **Agents started at the root vary.** Claude Code reads a folder's own rules when it touches a file there. An agent that builds its list of rules once at start, as Codex does, won't see them unless it is started in that folder.

### What gets written

Either way, the project ends up with these:

| Path | Behavior on re-run |
|---|---|
| `.agents/skills/ts-guardrails/` | Replaced by `install.sh`, which refuses if you have uncommitted edits there. A skills CLI manages its own copy. |
| `AGENTS.md` | Only the block between `BEGIN`/`END ts-guardrails` markers is replaced. Your other content stays. |
| `.agents/ts-guardrails.layers` | Replaced with the chosen layers |
| `.agents/ts-guardrails.env` | Created once, never overwritten. Project settings live here. |
| `CLAUDE.md` | Adds `@AGENTS.md` if it isn't already there |
| `.claude/skills/ts-guardrails` | Symlink to the vendored skill, unless the skill itself is there |
| `.claude/settings.json` | Stop hook, with `--claude-hook` only. Existing settings are merged, not replaced. |

Neither way edits `package.json`, `tsconfig.json`, or your lint config. For TypeScript projects, setup prints one step for you to do: make `tsconfig.json` extend the required compiler options.

```json
{ "extends": "./.agents/skills/ts-guardrails/assets/tsconfig.guardrails.json" }
```

Use the path that setup prints. It starts with `./.claude/skills/` when a skills CLI put the skill there.

Then commit everything. The package is **vendored** on purpose: every agent, teammate, and CI run sees the same version, with no network access and no per-machine setup. The version is recorded in the `AGENTS.md` marker.

## Updating

Pull this repo and run `install.sh` on the project again. With a skills CLI, update the skill with the CLI (`npx skills update`), then set it up again with `/ts-guardrails setup` or `setup.sh`. Either way the skill folder, the layers file, and the `AGENTS.md` block are replaced. Folders inside the project that have their own block are refreshed in the same run, each keeping its layers. A package with its own install of the skill is a project of its own: update it there. Your settings file, `CLAUDE.md`, and the rest of `AGENTS.md` are left alone. Project-specific rules belong in `AGENTS.md` outside the managed block. Org-wide changes belong in your fork of this repo: edit the guide, run `tools/split-guide.py`, and bump `VERSION` and `metadata.version` in `SKILL.md`.

## Linting is advisory

The compiler settings and the test practices are requirements. Lint rules are not. Linting is more a matter of team preference, projects are on different ESLint versions and config formats, and some of the rules the guide describes are custom ones that a team may not want.

So this package takes an advisory position:

- `references/typescript-lint.md` and `references/react-lint.md` list **suggested** rules and say what each one is for. Teams adopt the ones that fit.
- This repo ships **no lint config and no lint rules**, and it is not the source of truth for either. The custom rules the guide describes are published from [eslint-guardrails](https://github.com/curiosity26/eslint-guardrails), one npm package for each rule (`@curiosity26/eslint-plugin-*`), versioned on their own.
- The always-on rules tell agents to follow the project's existing lint config and never to add, remove, or change lint rules unless asked.
- The check's lint step is optional. It runs whatever linter the project already has, and a project with no linter still passes, even under `GUARDRAILS_STRICT=1`.

## How each agent picks it up

| Agent | Always-on rules | Skill |
|---|---|---|
| Claude Code | `CLAUDE.md` imports `AGENTS.md` (added by the installer). Recent versions also read `AGENTS.md` when there is no `CLAUDE.md`. | `.claude/skills/` symlink (added by the installer) |
| OpenAI Codex | `AGENTS.md` | `.agents/skills/` |
| GitHub Copilot | `AGENTS.md` | `.agents/skills/` (also `.github/skills/` and `.claude/skills/`) |
| Cursor | `AGENTS.md` | Check your version's docs (`.agents/skills/` or `.cursor/skills/`) |
| Gemini CLI | Add `AGENTS.md` to `context.fileName` in `.gemini/settings.json` | `.agents/skills/` |
| Anything else | Point it at `AGENTS.md` | The rules name the reference files by path, so any agent can read them |

Skill discovery paths still differ between agents and versions. Check each vendor's documentation if a skill isn't picked up.

## The check

Ask the agent to run it and report the result, in an agent that can invoke a skill by name, such as Claude Code:

```
/ts-guardrails check
```

`/ts-guardrails check --base origin/main`, `/ts-guardrails check --lint-all` and `/ts-guardrails check --workspace web` pass those options on. The agent reports each step as printed and changes no code. If a step fails, it asks before fixing anything.

Or run the script yourself:

```bash
.agents/skills/ts-guardrails/scripts/check.sh                     # changes since HEAD
.agents/skills/ts-guardrails/scripts/check.sh --base origin/main  # in CI: "changed" means vs main
.agents/skills/ts-guardrails/scripts/check.sh --lint-all          # lint the whole project
.agents/skills/ts-guardrails/scripts/check.sh --workspace web     # one package of a workspace
```

If a skills CLI put the skill under `.claude/skills/`, the script is at `.claude/skills/ts-guardrails/scripts/check.sh`.

The steps:

1. **guards** reports whether the project is set up so the other steps mean something: `strict` and `noUncheckedIndexedAccess` in the resolved tsconfig.
2. **typecheck** runs `tsc --noEmit` on the **whole project**, every time. A change in one file that breaks another shows up here, with the first errors printed in the summary.
3. **lint** is optional and runs the project's own linter:
   - With an ESLint config of any kind (`eslint.config.*`, `.eslintrc*`, or `eslintConfig` in `package.json`), it runs the project's ESLint on the changed TypeScript files. Only errors **on changed lines** count. Pre-existing ones are counted but don't fail, so agents aren't pushed into rewriting unrelated code.
   - With no ESLint config but a `lint` script in `package.json` (Biome, Oxlint, or anything else), it runs that script.
   - With neither, the step reports NONE and doesn't affect the result.
4. **suppress** scans the changed lines for new suppression comments. A new `@ts-ignore` or `@ts-nocheck` fails. A new `eslint-disable` comment is a WARN that the agent must report.
5. **test** runs the project's tests.

The summary prints PASS, FAIL, SKIP, or WARN for each step, and the exit status is 0, 1, or 2. SKIP and WARN mean "not verified". The rules tell agents to report them to the user verbatim. In CI, set `GUARDRAILS_STRICT=1` so they fail the run.

Projects with only the `testing` layer run the test step alone.

The defaults are the `typecheck` script in `package.json` if there is one (otherwise `tsc --noEmit`), the project's linter as described above, and the `test` script run with the project's package manager. Override any of them in `.agents/ts-guardrails.env` with `GUARDRAILS_TYPECHECK_CMD`, `GUARDRAILS_LINT_CMD`, and `GUARDRAILS_TEST_CMD`. A custom lint command runs as given, without the changed-lines filter.

### Package manager

The package manager is the one named in `packageManager` in `package.json`. Without that field, it is the one whose lockfile is in the project: pnpm, yarn, bun, then npm. The summary's first line says which was chosen. Lockfiles for two package managers, or a lockfile that doesn't match `packageManager`, add a `pm` step with WARN.

### Workspaces

The check understands npm, yarn, pnpm and bun workspaces. It reads the packages from `workspaces` in the root `package.json`, or from `pnpm-workspace.yaml`. Run it from anywhere in the repository; it always checks from the root.

| Step | In a workspace |
|---|---|
| guards | Every package with a `tsconfig.json` has to have `strict` and `noUncheckedIndexedAccess` |
| typecheck | Each package's `typecheck` script, or `tsc --noEmit` on its `tsconfig.json`. Error paths start at the root |
| lint | The root's ESLint config if there is one. Otherwise each package's own config, or its `lint` script |
| test | Each package's `test` script |

- **The root's scripts win.** A `typecheck`, `lint` or `test` script in the root `package.json` runs instead of the packages' own, and so does a command in the settings file.
- **A root `tsconfig.json` is not type-checked by itself in a workspace.** It is usually a list of references or a base for the packages, and checks nothing. TypeScript files at the root that belong to no package are only covered by a root `typecheck` script.
- **`--workspace NAME` checks one package**, named by its name or its folder, and counts only that package's changes for lint and suppressions. It runs the package's own scripts even when the root has scripts.
- **A package's own files win.** Its own layers file, settings file or install of the skill overrides the root's for that package (see [Where it applies](#where-it-applies)).

Requirements: bash, git, and Node.js 18+. The type-check step needs TypeScript. The ESLint path only uses `--format json`, which every ESLint version accepts, and it uses the copy of ESLint in the project's `node_modules`.

## Claude Code Stop hook

With `--claude-hook`, Claude runs `check.sh --if-changed` before it finishes a turn. If no source, config, or settings files changed, or nothing changed since the last passing run, it exits immediately. On failure it blocks once and sends Claude the summary. If the check still fails after that, Claude has to report it rather than loop. The timeout is 900 seconds. Other agents with stop hooks can call `scripts/stop-hook.sh` or `check.sh` the same way.

## Status

`tests/run.sh` installs the package into fixture projects in a path containing spaces, then checks that:

- correct code passes every step;
- a type error fails, and the summary shows the first error;
- adding a member to a union in one file fails in the file whose `switch` doesn't handle it;
- a lint error on a changed line fails, a pre-existing one doesn't, and it fails again with `--base` or `--lint-all`;
- a new `@ts-ignore` fails even though the code compiles, and a new `eslint-disable` warns;
- a project with no linter passes, an ESLint 8 style `.eslintrc` is picked up like a flat config, and a `lint` script is used when there is no ESLint config;
- the `guards` step warns about a loose tsconfig, missing tests give WARN, and both fail under `GUARDRAILS_STRICT=1`;
- `--if-changed` and the Stop hook skip, block, and pass as described;
- a project with only the `testing` layer runs the test step alone;
- custom commands work;
- `install.sh` keeps existing `AGENTS.md`, `CLAUDE.md`, and `settings.json` content, re-running it changes nothing, an update keeps the project's layers, and replacing a locally edited skill needs `--force`;
- in a workspace, every package is checked with no scripts at the root, a type error names its package with a path from the root, a root `tsconfig.json` that only lists references doesn't turn an error into a pass, `--workspace` checks one package, and the root's scripts win when it has them;
- with the ESLint configs in the packages, findings on changed lines count across packages, and a config with no ESLint installed is a SKIP;
- the package manager comes from `packageManager`, then the lockfile, with a warning when they disagree or there are two lockfiles;
- the skill installed in one package is set up and checked for that package alone, with nothing written at the root, and a project in a subfolder of a larger repository ignores changes beside it;
- with the skill at the root, one folder can be given its own layers, its block adds only what the root lacks, and its own layers and settings change how the check treats it;
- updating the project refreshes each such folder's block and keeps its layers, and leaves a package with its own install alone;
- a package with its own install is checked by that copy, as the `nested` step;
- `setup.sh`, run on a skill folder that something else put in the project, leaves the project exactly as `install.sh` does, works when the skill is in `.claude/skills/` instead, restores the scripts' executable bits, and refuses a skill that is outside the project.

Those tests use a stand-in for ESLint (`tests/stub-eslint.mjs`) that prints ESLint's JSON format, so they need no packages. The real ESLint 10 was checked by hand to accept the options the check passes. The `skills` CLI, version 1.10.1, was checked by hand too: installed for Claude Code alone and for Claude Code with Codex, followed by `setup.sh`. The `/ts-guardrails setup` and `/ts-guardrails check` arguments were tried by hand in Claude Code. Workspaces were checked by hand with yarn 1.22 and pnpm 7.5, set up by those tools.

**Not tested**: real ESLint 8 and 9 runs, Windows, bun, yarn 2 and later, installing from GitHub by name with a skills CLI, and the `setup` and `check` arguments in agents other than Claude Code.

## Development

Before opening a pull request, run:

```bash
tests/run.sh
```

```bash
python3 tests/validate-skill.py
```

```bash
shellcheck --severity=warning install.sh skills/ts-guardrails/scripts/*.sh tests/*.sh
```

`tests/run.sh -l` lists the tests, and `tests/run.sh NAME...` runs only those. The tests need git, Node.js 18+, jq, and `tsc` on your PATH. When a change affects behavior, bump `VERSION` and `metadata.version` in `SKILL.md` together; the validator checks that they match. After editing the guide, run `tools/split-guide.py`.

## License

MIT. See [LICENSE](LICENSE).
