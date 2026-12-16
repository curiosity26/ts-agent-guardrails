---
name: ts-guardrails
description: Rules, references, and a verification script for writing, fixing, reviewing, and testing code, with layers for any project (testing practices), TypeScript, and React. Covers responding to tsc and ESLint errors without casts, any, non-null assertions, or suppression comments; type guards and data boundaries; discriminated unions and exhaustive switches; TSDoc docblocks; module and import rules; behavior-driven tests driven by user interactions; and React components, state, hooks, and rendering. Use whenever you edit .ts, .tsx, .mts, or .cts files, when a type-check, lint, or test run fails, when writing or changing tests in any language, or when reviewing such changes.
compatibility: scripts/check.sh needs bash, git, and Node.js 18+. The type-check step needs TypeScript. The lint step is optional and runs whatever linter the project already has.
metadata:
  version: "0.9.0"
---

# TypeScript guardrails

TypeScript only helps when its errors are allowed to do their job. The quickest way to make a type error disappear (`any`, a cast, `!`, a suppression comment) removes the one signal that would have shown you the rest of the change. This skill gives you the rules, the background, and a check that tells you when you're done.

The skill has three layers. A project installs the ones that describe it, and `.agents/ts-guardrails.layers` lists them. The project is the folder this skill is installed in. A folder inside it can have a layers file of its own, which wins for the files in that folder:

| Layer | Applies to | Core rules |
|---|---|---|
| `testing` | Any project, in any language | [references/core-rules.md](references/core-rules.md) |
| `typescript` | Any TypeScript project | [references/core-rules-typescript.md](references/core-rules-typescript.md) |
| `react` | React and React Native apps | [references/core-rules-react.md](references/core-rules-react.md) |

## Setup

When the user invokes this skill with `setup`, as in `/ts-guardrails setup react`, they are asking you to wire the skill into the project. Run `scripts/setup.sh` with `bash` (the path is relative to this skill folder). It sets up the project this skill is installed in, wherever it is run from. That is the whole task. Don't go on to the workflow below.

The word after `setup` names the layers. Each choice includes the ones before it:

| The user says | Layers turned on | Option to pass |
|---|---|---|
| `setup testing` | `testing` | `--testing-only` |
| `setup typescript` | `testing` and `typescript` | `--typescript` |
| `setup react` | `testing`, `typescript` and `react` | `--react` |
| `setup` | The layers the project already has | none |
| `setup react packages/web` | The same choices, for one folder inside the project | the option, then the folder |

- If the user says `setup` alone and the project has no `.agents/ts-guardrails.layers` file yet, ask which of the three fits. Don't pick for them.
- If the user names several layers, pass the option for the last one in the table. If they ask for a layer without the ones before it, such as React without TypeScript, tell them what it includes before you run anything.
- A folder after the layer sets that folder up on its own: it gets a rules block that adds to the project's, and its own layers file. Use it when the user names a folder, or says one package needs different layers from the rest. Never choose a folder for them.
- Setting up the project also refreshes every folder inside it that already has its own block, keeping that folder's layers. After an update, one `setup` is enough.
- Pass on any options the user adds: `--claude-hook`, `--no-claude` or `--copy`.
- Afterwards, tell the user which layers the script reported, and repeat its "Next steps" as printed.

## Check

When the user invokes this skill with `check`, as in `/ts-guardrails check`, they are asking you to run the check and tell them the result. Run `scripts/check.sh` from the project root (the path is relative to this skill folder). That is the whole task. Don't go on to the workflow below, and don't change any code.

| The user says | What it checks | Option to pass |
|---|---|---|
| `check` | Changes since the last commit | none |
| `check --base origin/main` | Changes since that branch or commit | `--base` and the name they gave |
| `check --lint-all` | The same, with every lint finding in the project counted, not only those on changed lines | `--lint-all` |
| `check --workspace web` | One package of a workspace, named by its name or its folder | `--workspace` and the name they gave |

- The type-check and the tests cover the whole project every time. Only the lint and suppression steps look at what changed.
- In a workspace, the script checks every package and names the ones that failed. Use `--workspace` only when the user asks for one package.
- The script checks the project this skill is installed in, wherever it is run from. A `nested` step is a package that has its own install of the skill, checked by that copy.
- Report every step's status exactly as printed, including SKIP and WARN, then the errors the script shows. SKIP and WARN mean "not verified", so never sum the result up as passing when one is there.
- If the script says it could not run, say why, and don't call the project checked.
- If a step failed, say what failed and ask whether to fix it. Fixing follows the workflow below.

## Workflow

1. **Before editing**, find the project's TypeScript version, `tsconfig.json`, package manager, test runner, and lint config. In a workspace, find the package the files belong to and use that package's own. Read the docblocks of the functions and types you're about to use or change.
2. **While editing**, follow the core rules for the project's layers. If the project's `AGENTS.md` already contains the `ts-guardrails` block, you have already read them. If it has no such block, the skill was installed without being set up: read the core rules for the layers that fit the project, and suggest setting it up (see [Setup](#setup)).
3. **When a type-check, lint, or test run fails**, read [diagnostics](references/diagnostics.md) before you change code to make the error go away.
4. **Before saying you're done**, run `scripts/check.sh` from the project root (the path is relative to this skill folder). Report every step's status exactly as printed, including SKIP and WARN.

## References

Load these when the situation calls for them:

| File | Read when |
|---|---|
| [references/practices.md](references/practices.md) | Writing or changing tests in any language, deciding where code goes, or adding a rule to a project |
| [references/diagnostics.md](references/diagnostics.md) | A `tsc` or ESLint error, or any urge to cast, add `any` or `!`, or suppress |
| [references/type-safety.md](references/type-safety.md) | Compiler settings, narrowing, type guards, unions, `switch`, enums, immutability, giver, receiver and concept types, function style |
| [references/data-boundaries.md](references/data-boundaries.md) | Code that reads data from an API, storage, a native bridge, or any other system |
| [references/documentation.md](references/documentation.md) | Adding or changing an exported function or type |
| [references/modules.md](references/modules.md) | Creating, moving, or renaming files; imports and exports; import cycles; project layout |
| [references/typescript-testing.md](references/typescript-testing.md) | Writing tests in TypeScript, faking the network |
| [references/typescript-lint.md](references/typescript-lint.md) | The user asks about lint rules, or asks you to set up or change the lint config |
| [references/react-components.md](references/react-components.md) | Writing or splitting React components; adding a prop to a shared component, or designing one |
| [references/react-state-and-hooks.md](references/react-state-and-hooks.md) | Hooks, providers, data fetching, Suspense, error boundaries |
| [references/react-rendering.md](references/react-rendering.md) | Adding a context, a subscription, a timer, a list, or state that more than one component reads; anything that changes often; a component that re-renders more than it should |
| [references/react-testing.md](references/react-testing.md) | Testing React components |
| [references/react-lint.md](references/react-lint.md) | The user asks about lint rules for React |
| [references/react-native.md](references/react-native.md) | React Native projects |

In the references, a code block that starts with `// ❌ Don't` shows a mistake, and its `❌` comments mark the lines that cause it. Never copy from one. The `// ✅ Do` block after it is the one to follow.

## Tooling

- `scripts/check.sh` is the definition of done. It type-checks the whole project, runs the project's linter on your changes if it has one, looks for new suppression comments, and runs the tests. Run it with `--help` to see its options. Project settings live in `.agents/ts-guardrails.env`. The user can ask for it with `check` (see [Check](#check)).
- `scripts/changed-lines.mjs` is the helper `check.sh` uses to keep only the findings on changed lines. You don't run it yourself.
- `scripts/workspaces.mjs` is the helper that lists a workspace's packages for the other scripts. You don't run it yourself.
- `scripts/stop-hook.sh` is a Claude Code `Stop` hook that runs the check before the agent finishes.
- `scripts/setup.sh` wires the skill into the project it is installed in: the core rules block in `AGENTS.md`, the layers and settings files, and the Claude Code adapter. The package's installer runs it. After a skills CLI installs or updates the skill, it has to be run again, which the user asks for with `setup` (see [Setup](#setup)). Run it with `--help` to see its options.
- `assets/tsconfig.guardrails.json` holds the required compiler options, for a project's `tsconfig.json` to extend.
- `assets/ts-guardrails.env.example` is the settings template.

If a project doesn't use these yet, suggest adding them. Don't add them without asking.

Lint rules are suggestions, not requirements. This skill ships no lint config. Follow the lint config the project already has, and never add, remove, or change lint rules unless the user asks. When the user does ask, the lint references name the off-the-shelf rules and the `@curiosity26/eslint-plugin-*` packages that cover the guide's custom rules.
