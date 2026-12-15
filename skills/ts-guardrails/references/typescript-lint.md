# TypeScript: suggested lint rules

Generated from `guide/code-style-guide.md` by `tools/split-guide.py`. Edit the guide, not this file.

## Suggested Lint Rules for TypeScript

Linting is more a matter of preference than compiler settings are. The compiler options and the rules in the rest of this part are requirements. The lint rules in this section are suggestions. Each one catches a violation of this guide automatically, and each team adopts the ones that fit its codebase. A team can reasonably leave some out, especially the custom rules at the end.

A few things to keep in mind:

- **This guide isn't the source of truth for a lint config.** It names rules and says what each one is for. The config lives in each project. The custom rules live in [eslint-guardrails](https://github.com/curiosity26/eslint-guardrails), where each rule is its own npm package with its own version, so projects can install and upgrade them one at a time.
- **Rule names and options change between versions.** The names below are for ESLint with `typescript-eslint` 8. ESLint 8 and earlier use `.eslintrc` files, ESLint 9 and later use flat config, and plugins rename and retire rules between major versions. Check each rule against the versions the project uses.
- **Other linters work too.** A project that uses Biome or Oxlint can apply whichever of its rules cover the same ground.
- **Changing a project's lint setup is its own change.** Don't add or tighten rules as part of an unrelated change. Agree on it with the team first.

A good starting point is the `typescript-eslint` `strict-type-checked` config. Its `no-unsafe-*` rules catch `any` leaking in from untyped sources like `response.json()`. On top of that, these rules cover parts of this guide:

Type safety:

- `@typescript-eslint/no-explicit-any`: no `any` (see [No `any`](type-safety.md#no-any)).
- `@typescript-eslint/no-non-null-assertion` and `@typescript-eslint/consistent-type-assertions` with `assertionStyle: 'never'`: no `!` and no `as` or `<T>` casts, while still allowing `as const` (see [Type Guards and Narrowing](type-safety.md#type-guards-and-narrowing)).
- `@typescript-eslint/ban-ts-comment` with `ts-ignore` and `ts-nocheck` set to `true`, and `ts-expect-error` set to `'allow-with-description'`: no `@ts-ignore` or `@ts-nocheck`, and every `@ts-expect-error` gives a reason. Set `minimumDescriptionLength` to about 10, so a reason like "fix" doesn't pass.
- `no-restricted-syntax` with the selectors `VariableDeclarator[definite=true]` and `PropertyDefinition[definite=true]`: no definite assignment assertions (`let value!: T`).
- `@typescript-eslint/prefer-nullish-coalescing` with `ignorePrimitives: { string: true }`: `??` instead of `||` for defaults, except for strings, where `||` is allowed (see [Type Guards and Narrowing](type-safety.md#type-guards-and-narrowing)).
- `@typescript-eslint/explicit-module-boundary-types`: explicit parameter and return types on exported functions (see [Let the Compiler Guide the Work](type-safety.md#let-the-compiler-guide-the-work)).
- `prefer-const`: no `let` unless the variable is reassigned (see [Immutability](type-safety.md#immutability)).
- `no-restricted-syntax` with the `TSEnumDeclaration` selector: no enums (see [Enums](type-safety.md#enums)).
- `no-restricted-syntax` with selectors that match `TSIndexedAccessType` and `Pick`, `Omit`, `Partial`, `Required` or `Readonly` on a type named `Use<Domain>Result`, `<Thing>ContextValue` or `<Component>Props`: no borrowed giver or props types (see [Giver, Receiver and Concept Types](type-safety.md#giver-receiver-and-concept-types)). Skip the props of a library's components, and the concept types that have `Props` in their name. The `ReturnType`, `Parameters` and `ComponentProps` forms can't be told apart from a library's by syntax, so a project script that follows the imports checks them, and checks that no shared type is imported from a hook's file.
- `@typescript-eslint/switch-exhaustiveness-check`: every case of a union is handled (see [Exhaustive Switch Statements](type-safety.md#exhaustive-switch-statements)).
- `@typescript-eslint/consistent-type-definitions` set to `type`: no interfaces (see [Types over Interfaces](type-safety.md#types-over-interfaces)).

Documentation (see [Documentation](documentation.md#documentation)):

- `jsdoc/require-jsdoc` from `eslint-plugin-jsdoc`, with `publicOnly: true` and `contexts` that include `TSTypeAliasDeclaration` and exported arrow functions: every exported function and type has a docblock.
- `jsdoc/require-description`: a docblock has a description, not only tags.
- `jsdoc/require-throws`: a function with a `throw` statement has a `@throws` tag. It only sees `throw` statements in the function's own body, so errors thrown by the functions it calls still need documenting by hand.
- `jsdoc/no-types`: no types repeated in `@param` and `@returns`.
- `jsdoc/informative-docs`: a description can't just restate the name.
- `jsdoc/require-jsdoc` with a `contexts` selector for the properties of `Use<Domain>Result`, `<Thing>ContextValue` and `<Component>Props` types whose type is an object literal, or a function that isn't a handler or a setter (a key that doesn't start with `on` or `set`): a property that holds an object or does work has a docblock. Handlers and setters, and plain strings, numbers and booleans, can stay undocumented when the name says it all. Requiring a docblock on every property would only get restated names.
- `tsdoc/syntax` from `eslint-plugin-tsdoc`: docblocks are valid TSDoc.
- `@typescript-eslint/no-deprecated`: no use of anything marked `@deprecated`.

Modules:

- `import/no-default-export`: named exports only (see [Exports](modules.md#exports)).
- `import/order` with groups for packages, `@/` imports and relative imports: import grouping (see [Imports](modules.md#imports)).
- `no-restricted-imports` with the pattern `../*`: no imports that reach out of a folder (see [Imports](modules.md#imports)).
- `import/no-restricted-paths` zones, or `eslint-plugin-boundaries`: imports only point one way between the areas of the project's layout (see [Suggested Layout](modules.md#suggested-layout)).
- `@typescript-eslint/consistent-type-imports`: `import type` for type-only imports (see [Imports](modules.md#imports)).

Generated files and files whose format a tool dictates are excluded from these rules in the lint config (see [Exports](modules.md#exports)).

Some rules in this guide have no off-the-shelf lint rule. [eslint-guardrails](https://github.com/curiosity26/eslint-guardrails) publishes a small plugin for each one, so a team installs only the ones it wants. Each plugin holds a single rule, supports ESLint 8, 9 and 10, and comes with a recommended config that turns the rule on as a warning:

| Rule in this guide | Package |
| --- | --- |
| `unknown` only as a guard's parameter or a caught error (see [Data Boundaries](data-boundaries.md#data-boundaries)) | [`@curiosity26/eslint-plugin-unknown-only-in-guards`](https://www.npmjs.com/package/@curiosity26/eslint-plugin-unknown-only-in-guards) |
| A `switch` on a union ends with `default: return assertNever(...)` (see [Exhaustive Switch Statements](type-safety.md#exhaustive-switch-statements)) | [`@curiosity26/eslint-plugin-require-assert-never`](https://www.npmjs.com/package/@curiosity26/eslint-plugin-require-assert-never). Uses type information by default |
| One export per file, in a file named after it (see [Exports](modules.md#exports) and [File Names](modules.md#file-names)) | [`@curiosity26/eslint-plugin-filename-matches-export`](https://www.npmjs.com/package/@curiosity26/eslint-plugin-filename-matches-export) |
| Tests don't mock modules the project owns (see [Testing in TypeScript](typescript-testing.md#testing-in-typescript)) | [`@curiosity26/eslint-plugin-no-mock-own-modules`](https://www.npmjs.com/package/@curiosity26/eslint-plugin-no-mock-own-modules) |

Two rules need the whole project at once, which a linter can't see, so they're CI checks instead:

| Rule in this guide | How to check it |
| --- | --- |
| Generated boundary types are current (see [Data Boundaries](data-boundaries.md#data-boundaries)) | CI job that regenerates them and fails on a diff |
| No exports used only by tests (see [Don't Expose Code Just for Tests](practices.md#dont-expose-code-just-for-tests)) | `knip --production`, which ignores test files and so reports exports that only tests use |
