# Code Style Guidelines

Rules and guidelines for writing software that people and AI coding agents can change safely. Some of them can be enforced with compilers, linters and CI, and those should be. The rest are best kept in mind.

## How This Guide Is Organized

The guide is in three parts, from the most general to the most specific. Each part builds on the ones before it, so a project uses every part up to the one that describes it.

| Part | Applies to | Covers |
| --- | --- | --- |
| [Part 1: Practices for Any Project](#part-1-practices-for-any-project) | Any software project, in any language | Automating rules, project layout, testing |
| [Part 2: TypeScript](#part-2-typescript) | Any TypeScript project: servers, CLIs, libraries, web and native apps | Compiler settings, type safety, data boundaries, documentation, modules, testing tools, suggested lint rules |
| [Part 3: React](#part-3-react) | React and React Native apps written in TypeScript | Components, composition, state, hooks, rendering, component tests, suggested lint rules, React Native notes |

Most rules come with a `Don't` example, the problems with it, and then a `Do` example. The `Do` always comes last, so the last example in a section is the one to follow. Each example is also marked inside its code, so the mark stays with the code when it's read on its own:

- A `Don't` example starts with `// ❌ Don't`, its file path ends with `(anti-pattern)`, and each line that breaks a rule has a `❌` comment that says why.
- A `Do` example starts with `// ✅ Do`.

Never copy code from a `Don't` example.

## Part 1: Practices for Any Project

Nothing in this part depends on a language or framework. The examples in later parts show these practices in TypeScript and React.

### Automate Every Rule You Can

Every rule that can be a check should be one. People and coding agents both follow a failing check far more reliably than a paragraph of prose.

- Prefer the strictest tool that can express the rule: the compiler first, then a linter, then a CI script. Use prose only for what none of them can check.
- Share the configuration between projects, for example as a shared lint config package, so new projects get all of it from day one.
- Treat a failing check as information about the code. Fix the cause. Don't silence the check, loosen it, or skip it to get a change through.
- When a rule has exceptions, put them in the tool's configuration, where they're visible in one place. Don't scatter disable comments through the code.
- Requirements and suggestions are different things. In this guide, compiler settings and tests are requirements. Lint rules are suggestions, because linting is more a matter of team preference and tooling. Automate what the team has agreed to, and don't tighten a project's checks as a side effect of another change.

### Project Layout

The right folder structure depends on the project. Frameworks often decide part of it for you: Expo Router and the Next.js App Router, for example, turn the `app/` folder into routes. So this guide doesn't require one layout. It does require that every project **has** a layout, written down where contributors will find it, such as the README or a `docs/` page. The layout should say where each kind of code goes, so new code has an obvious home.

Whatever the layout, these principles apply:

- **Follow your framework's conventions first.** Where a framework dictates structure, use it, and organize the rest of the code around it.
- **Pick one organizing principle at each level and stick to it.** Mixing technical layers (`hooks/`, `utils/`) with domain areas (`recorder/`) in the same folder makes it unclear where new code belongs.
- **Keep code that talks to another system in one place.** API clients, native bridges and database access belong together with the types and checks for the data they exchange.
- **Make dependencies point one way.** Decide which areas may depend on which, and enforce it with a check. Code that's shared shouldn't depend on code that's specific.
- **Don't let catch-all folders grow.** A folder like `utils/` or `helpers/` that accepts anything soon holds unrelated code. Give shared code a home named after what it does.
- **Don't name a folder after a platform** (`windows`, `native`, `web`, `ios`) unless it holds that platform's code.

Part 2 has a [suggested layout](#suggested-layout) for TypeScript projects.

### Testing

Tests exist so we can change code with confidence. A good test fails when behavior breaks and keeps passing when only the implementation changes. A test that breaks during a refactor that changed no behavior is a cost, not a safety net: it slows the change down and teaches people to update tests without reading them.

For the tools that apply these practices, see [Testing in TypeScript](#testing-in-typescript) and [Testing React Components](#testing-react-components).

#### Describe Behavior

Write tests in a behavior-driven (BDD) style, especially for user interfaces. Each test describes one behavior in the terms a user or caller would use, structured as [Given–When–Then](https://martinfowler.com/bliki/GivenWhenThen.html):

- **Given** the starting state: what data exists, what's been set up.
- **When** the action happens: what the user or caller does.
- **Then** the outcome: what they can now see or get back.

Group tests by the given and when parts, for example with nested `describe` blocks, so the test names read as sentences: "DataList, given a list with items, when the user searches, shows only matching items". Name tests after behavior, never after functions, classes or variables. Each test checks one behavior.

#### Drive Tests Through User Interactions

Users drive the software, so user interactions drive the tests. Act the way a user would, and assert on what the user would see.

- **For a user interface**, render it, interact with it the way a user does, and assert on what's on the screen. Find elements the way users and assistive technology do, by their role and visible name, not by internal IDs or class names.
- **For a backend**, name tests after the user action they serve ("when a user saves a playlist, it appears in their library") and exercise the endpoint that action calls, not the internals behind it.
- **For a library or command-line tool**, the user is the caller. Call the public API or run the command, and assert on what comes back.
- **In a full-stack application**, the same rule holds on every layer. A few end-to-end tests cover the critical journeys through the real user interface and backend together.
- Assert on outcomes the user or caller can observe. Don't assert on internal state, private fields, or which internal functions were called.
- Wait for asynchronous results by waiting for the outcome, never with a fixed delay.

#### Test at the Edges of a Domain

Test each piece of code through its edge: the public surface that the rest of the project, or the user, actually uses. Typical edges are:

- a feature's entry point, such as a screen or a command, tested through user interactions,
- a shared module that other areas of the project use, tested through its public API,
- a client or validator at a data boundary, tested with good and bad input,
- an API endpoint.

Everything behind an edge, such as helpers, internal classes and child components, is covered through that edge. Fowler calls these [sociable tests](https://martinfowler.com/bliki/UnitTest.html): the unit under test uses its real collaborators, and only the outside world is replaced.

Tests can miss the edge in two directions:

- **Too low.** Testing a private helper, an internal class or a state transition directly ties the test to how the code is built today. Refactor it and the test breaks even though nothing the user sees has changed.
- **Too high.** Testing every case end to end is slow and flaky, and a failure doesn't say where the problem is. Follow [The Practical Test Pyramid](https://martinfowler.com/articles/practical-test-pyramid.html): push each test down to the lowest edge that still exercises the behavior, keep broad end-to-end tests for the critical journeys, and don't repeat the same check at several levels.

#### Don't Expose Code Just for Tests

Never export a function, make a method public, or widen a module's surface just so a test can reach it. If a test seems to need direct access to something private, test it through its edge instead. If that's truly awkward, it's a design signal: the private piece is probably a separate responsibility. Move it out as a real unit with its own public role.

The same goes for other test-only hooks into production code. Don't add parameters, flags, or "if running under test" branches that exist only for tests.

#### Test Doubles

Replace only what's outside your code's control: the network, the file system, native modules, the clock, randomness. Never mock modules you own. A test that mocks your own modules is tied to how the code is wired together, not to what it does.

Fowler's [test double](https://martinfowler.com/bliki/TestDouble.html) terms make it easier to say what you need:

- **Fake:** a working but simplified implementation, like a fake server or an in-memory store. Prefer fakes at boundaries.
- **Stub:** returns canned answers, like a fixed clock time.
- **Spy:** a stub that also records how it was called. Use it for a callback whose call *is* the behavior, like an `onSelect` handler.
- **Mock:** checks that specific calls happened. Avoid mocks for anything else, because they test interactions instead of outcomes (see [Mocks Aren't Stubs](https://martinfowler.com/articles/mocksArentStubs.html)).

For network calls, fake the network itself, never your own API client or data-access code. That way, the project's real data access, validation and error handling all run in the test.

#### Keep Tests Deterministic

A test that fails at random teaches everyone to ignore failures. Fowler's [Eradicating Non-Determinism in Tests](https://martinfowler.com/articles/nonDeterminism.html) covers the usual causes:

- **Isolation.** Each test sets up its own state and doesn't depend on test order. Watch for state that outlives a test, like module-level caches, global variables and shared databases.
- **Asynchrony.** Wait for a condition, never a fixed delay.
- **Time.** Control the clock with a fake instead of reading the real time.
- **Remote services.** Never call real services from unit or component tests. Use fakes, and check them against the real service with [contract tests](https://martinfowler.com/bliki/ContractTest.html).

Fix a flaky test right away, or quarantine it with a tracked issue. Never retry until it passes.

#### Coverage

Use coverage to find code that has no tests, not as a target. A coverage number is easy to raise with tests that assert nothing useful. Fowler's [Test Coverage](https://martinfowler.com/bliki/TestCoverage.html) puts it plainly: what matters is that few bugs reach production and that people can change code without fear.

## Part 2: TypeScript

This part applies to every TypeScript project, with or without React.

### Let the Compiler Guide the Work

The rules in this part share one goal: wrong code should fail to compile, with an error that says what's wrong and where. That matters most when an AI agent or a new engineer changes code they don't fully know. When a change in one file breaks an assumption in another, `tsc` should report every place that needs attention, so the change can't be left half-finished.

- **Run `tsc --noEmit` on the whole project after every change**, not only on the files you touched. An error in a file you didn't edit is the compiler showing you the rest of the change.
- **Treat a type error as information.** It means the code is wrong or the design doesn't fit. Fix the cause. Never make an error go away with `any`, a cast, `!`, or a suppression comment (see [No `any`](#no-any) and [Type Guards and Narrowing](#type-guards-and-narrowing)).
- **Prefer designs where a change causes a compile error at every place it affects.** [Discriminated unions](#discriminated-unions) with [`assertNever`](#exhaustive-switch-statements), lookup tables and guards checked with `satisfies`, and [generated boundary types](#data-boundaries) all work this way. Adding a member to `ListStatus` below is a compile error until `statusLabels` has a label for it:

	```ts
	const statusLabels = {
		draft: 'Draft',
		published: 'Published',
		archived: 'Archived',
	} as const satisfies Record<ListStatus, string>
	```

- **Give every exported function explicit parameter and return types.** When the function's body stops matching its return type, the error appears in that function, where the mistake is. With an inferred return type, the error appears in callers instead, which can be far from the cause.
- **Name your types.** An error that mentions `SaveState` is easier to act on than one that prints an anonymous ten-line object shape. Give a name to any object type that's used in more than one place or exported.
- **Document what the types can't say** (see [Documentation](#documentation)). The compiler doesn't print docblocks in its errors, but editors and agents show them wherever the function or type is used. Together, the error says what doesn't fit and the docblock says what was expected and why.

### Compiler Settings

Every project turns on these compiler options:

```jsonc
{
	"compilerOptions": {
		"strict": true,
		"noUncheckedIndexedAccess": true,
		"verbatimModuleSyntax": true,
		"erasableSyntaxOnly": true
	}
}
```

- `strict` turns on null checks, implicit `any` errors, and the rest of TypeScript's safety checks.
- `noUncheckedIndexedAccess` types `items[0]` and `record[key]` as possibly `undefined`, which they are.
- `verbatimModuleSyntax` requires `import type` for types (see [Imports](#imports)).
- `erasableSyntaxOnly` rejects TypeScript syntax that generates runtime code, such as enums and namespaces. Code that passes it can run through type stripping in Node and modern bundlers unchanged.

Options that describe where the code runs are the project's own choice, and this guide doesn't set them. That covers `lib`, `target`, `module`, `moduleResolution`, `jsx` and `types`. The one rule for them is that they tell the truth about the runtime:

- `lib` tells TypeScript which built-ins exist at runtime. A browser app might use `["ES2023", "DOM", "DOM.Iterable"]`, a Node service `["ES2023"]` with `@types/node`, and a React Native app whatever its JavaScript engine supports (see [Platform Notes: React Native](#platform-notes-react-native)).
- If `lib` promises more than the runtime has, TypeScript accepts calls to methods that don't exist, and the code fails when it runs. Either lower `lib` to match, or add a polyfill for the gap.
- Some examples in this guide use the ES2023 array methods, such as `toSorted` (see [Immutability](#immutability)). A project whose `lib` doesn't include them uses the equivalent that copies first, such as `[...items].sort()`.

### No `any`

NEVER use `any`. It turns off type checking for the value and everything it touches. When a type is truly unknown, such as parsed JSON, an error in a `catch` block, or a third-party callback, use `unknown` and narrow it before use.

Don't:

```ts
// ❌ Don't
// shared/getErrorMessage.ts (anti-pattern)

/** Turns anything that was thrown into a message that can be shown or logged. */
export const getErrorMessage = (error: any): string => { // ❌ `any` turns off every check on `error`
	return error.message // ❌ compiles for any value; a thrown string gives `undefined`
}
```

Problems with this version:

- `error.message` compiles for any value, so a thrown string or `null` returns `undefined` or crashes at runtime.

Do:

```ts
// ✅ Do
// shared/getErrorMessage.ts

/**
 * Turns anything that was thrown into a message that can be shown or logged.
 *
 * Use it in `catch` blocks, where the caught value is `unknown`.
 */
export const getErrorMessage = (error: unknown): string => {
	if (error instanceof Error) {
		return error.message
	}

	return String(error)
}
```

### Type Guards and Narrowing

Narrow types with checks TypeScript understands: `typeof`, `instanceof`, `in`, `Array.isArray`, and discriminant properties. When a check is reused or too complex to inline, write a type guard that returns `value is T`.

Don't use `as` to tell TypeScript what a value is, and don't use the non-null assertion `!`. Both skip the check instead of making it. `as const` is the exception, since it narrows a value instead of overriding its type. To check that a value matches a type without widening it, use `satisfies`.

`!` is a cast. `myMaybeVar!.attribute1` means exactly the same as `(myMaybeVar as NonNullable<typeof myMaybeVar>).attribute1`: it tells TypeScript the value isn't `null` or `undefined` without checking. If you're wrong, the code crashes at runtime on the line TypeScript said was safe. Handle the missing case instead:

```ts
// Narrow, and decide what happens when it's missing
if (myMaybeVar === undefined) {
	return
}
const value = myMaybeVar.attribute1

// Or, when missing is a normal case, carry it through
const value = myMaybeVar?.attribute1 ?? defaultValue

// Or, when missing is a bug, fail loudly with a message
if (myMaybeVar === undefined) {
	throw new Error('Expected the selected track to be loaded')
}
```

The same goes for every other way of overriding the checker. All of these are banned:

- `value!` and `obj.prop!`: non-null assertions.
- `value as T`, `<T>value` and `value as unknown as T`: type assertions.
- `let value!: T` and `prop!: T` in a class: definite assignment assertions, which claim a variable is set before use without TypeScript checking.
- `// @ts-ignore` and `// @ts-nocheck`: comments that silently switch off type errors.
- A type guard that returns `true` without checking the shape. A guard is a promise TypeScript can't verify, so it has to actually test every field (see [Data Boundaries](#data-boundaries)).

`// @ts-expect-error` is allowed, but it must say why. It's most often useful in tests, for example to check that a function rejects input its types don't allow. Unlike `@ts-ignore`, it fails to compile once the error it covers goes away, so it can't silently outlive its reason. Put the reason on the same line, after a colon:

```ts
it('throws on a save state it does not know', () => {
	// @ts-expect-error: simulates a status from a newer server that SaveState doesn't include yet
	expect(() => getSaveMessage({ status: 'retrying' })).toThrow('Unhandled value')
})
```

When a library's types are wrong, fix them at one place: wrap the call in a small typed function with a guard, or correct the types with a declaration file. Don't scatter assertions through the code that uses it.

Don't:

```ts
// ❌ Don't
// features/editor/getFirstTrackTitle.ts (anti-pattern)

import type { Track } from './types'

/**
 * Returns the title of the first track that has one, for the editor's header.
 *
 * @returns The title, or "Untitled" when no track has a title.
 */
export const getFirstTrackTitle = (tracks: readonly Track[]): string => {
	// ❌ `as` claims the filter removed `null`; use a type guard
	const titles = tracks.map((track) => track.title).filter(Boolean) as string[]

	return titles[0]! // ❌ `!` asserts the list isn't empty
}
```

Problems with this version:

- `as string[]` claims the filter removed `null`, instead of letting a type guard prove it.
- `titles[0]!` asserts the list isn't empty. An empty list returns `undefined` from a function typed to return `string`.

Do:

```ts
// ✅ Do
// shared/isDefined.ts

/**
 * Checks that a value is neither `null` nor `undefined`.
 *
 * Use it with `filter` to remove missing values and narrow the array's type.
 */
export const isDefined = <T>(value: T | null | undefined): value is T => {
	return value !== null && value !== undefined
}
```

```ts
// ✅ Do
// features/editor/getFirstTrackTitle.ts

import { isDefined } from '@/shared/isDefined'

import type { Track } from './types'

/**
 * Returns the title of the first track that has one, for the editor's header.
 *
 * @returns The title, or "Untitled" when no track has a title.
 */
export const getFirstTrackTitle = (tracks: readonly Track[]): string => {
	const titles = tracks.map((track) => track.title).filter(isDefined)

	return titles[0] || 'Untitled'
}
```

When you supply a default, choose the operator by what counts as missing:

- **`||`** falls back on any falsy value: `undefined`, `null`, `''`, `0`, `false` and `NaN`. Use it for strings when an empty string should get the default too, like the empty title above.
- **`??`** falls back only on `null` and `undefined`. Use it whenever `0`, `false` or `''` is a real value. `volume || 50` turns a muted track back up to 50, while `volume ?? 50` keeps it at 0.

Never use `||` for a number or a boolean.

### Data Boundaries

A boundary is anywhere data enters the app from code TypeScript can't see: a server API, a native bridge, storage, a message from another window. TypeScript's types say nothing about that data until it's checked.

- **Types come from the side that owns the data.** Generate types for data crossing a boundary from its source of truth, for example from an OpenAPI schema, GraphQL codegen, or Rust types with `ts-rs`. Never write the same type by hand on both sides, because the two copies drift apart.
- **Every value entering the app goes through a guard** typed against the generated type. Keep the guards with the code that talks to that system, so the rest of the app only sees checked, typed data.
- **A guard that misses a field must fail to compile.** A guard written as a list of hand-written `typeof` checks keeps compiling when a field is added to the type. Describe the fields in an object that `satisfies` a type derived from the generated one, as in the example below, so a missing or changed field is a compile error. For nested or deeply shaped data, generate the guards along with the types, for example as a schema.
- **`unknown` is only a guard's input.** It appears as a guard's parameter, as a caught error, or briefly as the raw value on its way into a guard. Never read properties off an `unknown` value outside a guard.
- **CI fails when generated types are stale.** A CI job regenerates them and fails if the result differs from what's committed.

Don't:

```ts
// ❌ Don't
// api/fetchListItems.ts (anti-pattern)

/** One item in a list. Written by hand to match the server's `ListItem`. */
export type ListItem = { // ❌ a hand-written copy of a type the server owns
	id: string
	label: string
}

/** Loads the items of one list from the server. */
export const fetchListItems = async (listId: string): Promise<ListItem[]> => {
	const response = await fetch(`/api/lists/${listId}/items`) // ❌ never checks `response.ok`
	const data = await response.json()

	return data as ListItem[] // ❌ `as` claims a shape nothing checked
}
```

Problems with this version:

- `ListItem` is a hand-written copy of a type the server owns. When the server changes it, nothing tells the client.
- `response.json()` returns `any`, and `as ListItem[]` claims a shape that was never checked. A bad response fails later, far from the cause.
- A failed response is never checked, so an error body is returned as if it were a list.

Do:

```ts
// ✅ Do
// api/generated/ListItem.ts

// Generated from the server's OpenAPI schema. Do not edit.

export type ListItem = {
	readonly id: string
	readonly label: string
	readonly pinned: boolean
}
```

```ts
// ✅ Do
// api/FieldTypes.ts

/** The name `typeof` returns for a field's type. Only strings, numbers and booleans are supported. */
type FieldTypeOf<T> = T extends string
	? 'string'
	: T extends number
		? 'number'
		: T extends boolean
			? 'boolean'
			: never

/**
 * Maps every field of `T` to the name `typeof` returns for it.
 *
 * Use it with `satisfies` to describe the fields a guard checks, so the guard stops compiling when
 * `T` gains or changes a field. Only works for flat types whose fields are strings, numbers or booleans.
 */
export type FieldTypes<T> = {
	readonly [K in keyof T]-?: FieldTypeOf<T[K]>
}
```

```ts
// ✅ Do
// api/isListItem.ts

import type { FieldTypes } from './FieldTypes'
import type { ListItem } from './generated/ListItem'

/** The fields `isListItem` checks. Stops compiling when it no longer matches `ListItem`. */
const listItemFields = {
	id: 'string',
	label: 'string',
	pinned: 'boolean',
} as const satisfies FieldTypes<ListItem>

/**
 * Checks that a value from outside the app has the shape of a `ListItem`.
 *
 * Use it on every API response before treating the data as list items.
 */
export const isListItem = (value: unknown): value is ListItem => {
	if (typeof value !== 'object' || value === null) {
		return false
	}

	const fields: Readonly<Record<string, unknown>> = { ...value }

	return Object.entries(listItemFields).every(([key, type]) => typeof fields[key] === type)
}
```

If the server adds a `createdAt: string` field and the types are regenerated, `listItemFields` fails to compile with `Property 'createdAt' is missing`, until the guard checks it too.

```ts
// ✅ Do
// api/fetchListItems.ts

import type { ListItem } from './generated/ListItem'
import { isListItem } from './isListItem'

/**
 * Loads the items of one list from the server.
 *
 * @param listId - ID of the list, as the server assigned it.
 * @throws {@link Error} if the server responds with an error status, or if the response isn't a list of items.
 */
export const fetchListItems = async (listId: string): Promise<readonly ListItem[]> => {
	const response = await fetch(`/api/lists/${encodeURIComponent(listId)}/items`)

	if (!response.ok) {
		throw new Error(`Couldn't load list ${listId}: ${response.status}`)
	}

	const data: unknown = await response.json()

	if (!Array.isArray(data) || !data.every(isListItem)) {
		throw new Error(`Unexpected response for list ${listId}`)
	}

	return data
}
```

### Immutability

Prefer immutable data wherever possible:

- Use `const`. Use `let` only when a variable is reassigned.
- Mark object properties `readonly` and arrays `readonly T[]`, in props, function parameters, and return types.
- Use `as const` for fixed values like lookup tables and option lists.
- Create new objects and arrays instead of changing existing ones: spread to update, and use the non-mutating array methods `toSorted`, `toReversed`, `toSpliced`, and `with` instead of `sort`, `reverse`, `splice`, and index assignment. Where the project's runtime doesn't have those methods, copy the array first: `[...items].sort()`.

Don't:

```ts
// ❌ Don't
// features/settings/addTag.ts (anti-pattern)

import type { Settings } from './types'

/** Adds a tag to the settings and keeps the tags sorted. */
export const addTag = (settings: Settings, tag: string): Settings => {
	settings.tags.push(tag) // ❌ changes the caller's object
	settings.tags.sort() // ❌ sorts it in place

	return settings
}
```

Problems with this version:

- Changes the caller's object in place, so any other code holding `settings` sees it change underneath it. Code that detects changes by comparing references, as React does, misses the update.
- Only compiles because `Settings` doesn't mark `tags` as `readonly string[]`.

Do:

```ts
// ✅ Do
// features/settings/addTag.ts

import type { Settings } from './types'

/**
 * Adds a tag to the settings and keeps the tags sorted.
 *
 * @returns New settings. The settings passed in aren't changed.
 */
export const addTag = (settings: Settings, tag: string): Settings => {
	return {
		...settings,
		tags: [...settings.tags, tag].toSorted(),
	}
}
```

### Enums

Don't use `enum`. Enums are one of the few TypeScript features that generate runtime code, so they don't work with `erasableSyntaxOnly` or type stripping. Numeric enums also accept numbers that aren't members, and string enums won't accept the matching string literal. Use an `as const` object and derive a union type from it instead. When no runtime object is needed, a plain union type is enough.

Don't:

```ts
// ❌ Don't
// features/lists/ListStatus.ts (anti-pattern)

/** The states a list can be in. */
export enum ListStatus { // ❌ `enum` generates runtime code; use an `as const` object
	Draft = 'draft',
	Published = 'published',
	Archived = 'archived',
}
```

Problems with this version:

- Generates a runtime object, so it fails under `erasableSyntaxOnly` and type stripping.
- `setStatus('published')` is a type error, even though the value is identical.

Do:

```ts
// ✅ Do
// features/lists/ListStatus.ts

/** The states a list can be in. Use these members instead of writing the strings by hand. */
export const ListStatus = {
	Draft: 'draft',
	Published: 'published',
	Archived: 'archived',
} as const

/** A list's state: one of the values of the `ListStatus` object. */
export type ListStatus = (typeof ListStatus)[keyof typeof ListStatus]
```

```ts
// ✅ Do
const setStatus = (status: ListStatus): void => {
	// ...
}

setStatus(ListStatus.Published)
setStatus('published')
```

### Discriminated Unions

Model state that can be in one of several shapes as a union with a shared literal property, usually `status` or `type`. Each member carries only the data that exists in that state. Separate boolean flags and optional fields allow combinations that can't happen, like saving and failed at once.

Don't:

```ts
// ❌ Don't
// features/editor/SaveState.ts (anti-pattern)

/** Where a document is in the process of being saved. */
export type SaveState = {
	readonly isSaving: boolean // ❌ separate flags allow impossible states
	readonly isSaved: boolean
	readonly savedAt?: Date // ❌ optional even when the state guarantees it
	readonly error?: Error
}
```

Problems with this version:

- Allows impossible states, like `isSaving` and `isSaved` both `true`, or an `error` alongside `isSaved`.
- `savedAt` and `error` are optional everywhere, so every use needs a check even when the state guarantees the value.

Do:

```ts
// ✅ Do
// features/editor/SaveState.ts

/**
 * Where a document is in the process of being saved.
 *
 * Read it with a `switch` on `status`.
 */
export type SaveState =
	/** Nothing has changed since the last save. */
	| { readonly status: 'idle' }
	/** A save is in progress. */
	| { readonly status: 'saving' }
	/** The last save succeeded. */
	| { readonly status: 'saved'; readonly savedAt: Date }
	/** The last save failed. `error` says why. */
	| { readonly status: 'failed'; readonly error: Error }
```

### Exhaustive Switch Statements

Every `switch` on a union type handles every member, and ends with a `default` case that calls `assertNever`. Inside `default`, TypeScript has narrowed the value to `never` if every member was handled. If a member is missing, or one is added to the union later, the value is no longer `never` and the call becomes a compile error at that `switch`. If an unexpected value gets past the types at runtime, for example from an API response, `assertNever` throws instead of letting the `switch` fall through silently.

In projects that lint with `typescript-eslint`, its `switch-exhaustiveness-check` rule reports the same missing cases, so the editor flags them before the compiler runs.

Don't:

```ts
// ❌ Don't
// features/editor/getSaveMessage.ts (anti-pattern)

import type { SaveState } from './SaveState'

/**
 * Describes a save state in words, for the status line under the editor.
 *
 * @returns The message to show. Empty when there's nothing to report.
 */
export const getSaveMessage = (state: SaveState): string => {
	switch (state.status) {
		case 'saving':
			return 'Saving…'
		case 'saved':
			return `Saved at ${state.savedAt.toLocaleTimeString()}`
		case 'failed':
			return `Couldn't save: ${state.error.message}`
		default: // ❌ hides 'idle' and any new member; call `assertNever`
			return ''
	}
}
```

Problems with this version:

- The `default` case quietly handles `'idle'` and any member added in the future. A new state shows an empty message instead of causing a compile error.

Do:

```ts
// ✅ Do
// shared/assertNever.ts

/**
 * Fails when a `switch` reaches a case its union type doesn't know about.
 *
 * Call it in the `default` case of every `switch` on a union. If a member is added to the union
 * later, the call stops compiling until the `switch` handles the new member.
 *
 * @param value - The value the `switch` didn't handle.
 * @throws {@link TypeError} always, with the unhandled value in the message.
 */
export const assertNever = (value: never): never => {
	throw new TypeError(`Unhandled value: ${JSON.stringify(value)}`)
}
```

```ts
// ✅ Do
// features/editor/getSaveMessage.ts

import { assertNever } from '@/shared/assertNever'

import type { SaveState } from './SaveState'

/**
 * Describes a save state in words, for the status line under the editor.
 *
 * @returns The message to show. Empty when there's nothing to report.
 */
export const getSaveMessage = (state: SaveState): string => {
	switch (state.status) {
		case 'idle':
			return ''
		case 'saving':
			return 'Saving…'
		case 'saved':
			return `Saved at ${state.savedAt.toLocaleTimeString()}`
		case 'failed':
			return `Couldn't save: ${state.error.message}`
		default:
			return assertNever(state)
	}
}
```

If a `'retrying'` member is later added to `SaveState`, `assertNever(state)` fails to compile with `Argument of type '{ readonly status: "retrying" }' is not assignable to parameter of type 'never'`, pointing straight at the `switch` that needs a new case.

### Types over Interfaces

Use `type` for all type definitions. Types cover everything interfaces can do in this codebase, as well as unions and mapped types, which interfaces can't express. Interfaces also merge silently when two declarations share a name, which can change a type from far away.

The exception is a file whose format a tool dictates, such as a React Native codegen spec, which must use `interface` (see [Platform Notes: React Native](#platform-notes-react-native)).

### Giver, Receiver and Concept Types

Three kinds of type sit at a boundary between two pieces of code, and they stay apart.

- **Giver types** say what a function or context hands out: a hook's `Use<Domain>Result`, a context's `<Thing>ContextValue`. A giver type describes one producer.
- **Receiver types** say what a function or component needs: its parameter type or its props. A receiver type describes one consumer.
- **Concept types** name a thing in the domain, independent of any one function or component: `PressEvent`, `TriggerRect`, `CACertificate`. They ride along inside giver and receiver types, and any code may share them.

A receiver says "I accept this", and a giver says "I return this". TypeScript compares the two where they meet and reports a mismatch there. When both sides name the same type, directly or through an alias, that comparison can never fail, and the two are coupled. A change to the giver then shows up as errors deep inside the receiver, with nothing at the boundary to say the contract moved, and the noise hides the real question. Keep the types separate and let the error appear at the call site. There the right fix is usually to change what the caller passes, not to rework the receiver.

- Never use a giver type to type another function's parameter or a component's props. That covers a piece of it as much as the whole: `UseX['y']`, `ReturnType<typeof useX>`, `Pick<UseX, 'y'>`.
- Declare a receiver's type next to the code that needs it, even when it matches a giver's type today. The two types have different jobs, and they may diverge. A giver may return more than a receiver wants to take.
- Never take a type from another component's props, whole or in part: `ChildProps['x']`, `Pick<ChildProps, 'x'>`, `Omit<ChildProps, 'x'>`, `ComponentProps<typeof Child>`, or `ChildProps & { ... }`. A child's props are the contract of one consumer. A parent that borrows them is coupled to that child, and a change to the child spreads into every component that borrowed. When a component forwards a value to a child, it declares the value's type itself, or uses a concept type for it. Props of a library's component (`ComponentProps<typeof TextInput>`) are that library's concept, and may be used.
- Share concept types freely. Keep a concept type in its own file when more than one function or component uses it.

Don't:

```ts
// ❌ Don't
import type { UseDropdownResult } from './useDropdown'

export type TriggerButtonProps = {
  triggerProps: UseDropdownResult['triggerProps'] // ❌ borrows the giver's type; declare what the receiver needs
}
```

Problems with this version:

- `TriggerButton` and `useDropdown` now share one type. Reshape `triggerProps` in the hook and the error appears inside `TriggerButton`, far from the call that passes it.
- Nothing records what `TriggerButton` needs from the hook. Reading its props says only "whatever the hook returns".
- The receiver can't take less than the giver returns, or a value from anywhere else, without changing the hook's type.

Exceptions:

- A hook and the context it reads share a domain, so the hook may alias the context's type: `type UseThingResult = ThingContextValue`. The context owns the type and the hook returns it.
- A large configuration value that the receiver defines and callers build elsewhere, such as an array of table column definitions, is a concept type, because callers need a name for it.
- Tests use the types the code already defines. A test that fakes a giver, or captures a real one, types it as the giver. A wrapper component a test writes takes the receiver's type for what it passes on, and has its own props type.
- A type from another library that names a concept beats one rebuilt from a hook's return: `TFunction` from i18next, not `ReturnType<typeof useTranslation>['t']`.

Do:

```ts
// ✅ Do
import type { PressEvent } from './PressEvent'

// useDropdown.ts: the giver.
export type UseDropdownResult = {
  isOpen: boolean
  triggerProps: {
    onPress: (event?: PressEvent) => void
    accessibilityState: { expanded: boolean }
  }
  // ...more than a trigger needs
}

// TriggerButton.tsx: the receiver says what it needs.
export type TriggerButtonProps = {
  triggerProps: {
    onPress: (event?: PressEvent) => void
    accessibilityState: { expanded: boolean }
  }
}
```

Don't:

```ts
// ❌ Don't
// features/filters/FilterPicker.tsx (anti-pattern)

import type { MenuProps } from '@/shared/Menu'

export type FilterPickerProps = {
	placement: MenuProps['placement'] // ❌ borrows Menu's props; a change to Menu now breaks this picker
}
```

Problems with this version:

- `FilterPicker` is coupled to `Menu` only because it forwards a value. Rename or retype `placement` on `Menu` and every component that borrowed it changes with it.
- Reading `FilterPickerProps` says "whatever `Menu` takes", not what the picker needs.
- The same borrowing spreads. The next component to wrap `FilterPicker` borrows from it, and `Menu`'s props reach further each time.

Do:

```ts
// ✅ Do
// shared/MenuPlacement.ts: the concept, in its own file.

/** Where a menu opens relative to its trigger. */
export type MenuPlacement = 'bottom-start' | 'bottom-end' | 'right-end'
```

```ts
// ✅ Do
// features/filters/FilterPicker.tsx: the receiver declares its own props.

import type { MenuPlacement } from '@/shared/MenuPlacement'

export type FilterPickerProps = {
	/** Where the picker opens relative to its trigger. */
	readonly placement: MenuPlacement
}
```

### Functions

Arrow functions are the default, for components and everything else. Arrow functions support generics, so generics alone aren't a reason to switch. In `.tsx` files, write the type parameter as `<T,>` so it isn't read as JSX (see [Generic Components](#generic-components)).

Use a traditional `function` declaration when an arrow function can't express the signature cleanly:

- **Overloads.** Overload signatures are declared as a list of `function` signatures above one implementation.
- **Assertion functions.** A function returning `asserts value is T` must have an explicitly typed name to be called. A `function` declaration has one automatically, while an arrow function needs a separate type annotation on its variable.

Don't:

```ts
// ❌ Don't
// shared/formatDate.ts (anti-pattern)

/**
 * Formats a date for display, in the user's locale.
 *
 * @returns The formatted date, or `null` when there is no date.
 */
export const formatDate = (value: Date | null): string | null => {
	return value === null ? null : value.toLocaleDateString()
}

const label = formatDate(new Date())!.toUpperCase() // ❌ needs `!`: no overload for a `Date`
```

Problems with this version:

- Without overloads, passing a `Date` still returns `string | null`, so callers need a `!` or an extra check for a value that can't be `null`.

Do:

```ts
// ✅ Do
// shared/formatDate.ts

/**
 * Formats a date for display, in the user's locale.
 *
 * @returns The formatted date, or `null` when there is no date.
 */
export function formatDate(value: Date): string
export function formatDate(value: Date | null): string | null
export function formatDate(value: Date | null): string | null {
	return value === null ? null : value.toLocaleDateString()
}
```

```ts
// ✅ Do
// api/assertIsListItem.ts

import type { ListItem } from './generated/ListItem'
import { isListItem } from './isListItem'

/**
 * Stops with an error unless a value has the shape of a `ListItem`.
 *
 * Use it where a wrong value is a bug. To branch on the result instead, use `isListItem`.
 *
 * @throws {@link Error} if the value isn't a list item.
 */
export function assertIsListItem(value: unknown): asserts value is ListItem {
	if (!isListItem(value)) {
		throw new Error('Expected a list item')
	}
}
```

### Documentation

Types say what shape a value has. They can't say what it's for, when to use it, or what goes wrong. Docblocks carry that context. Editors and AI agents show a docblock wherever the function or type is used, so the context is there at the moment someone is about to use it wrongly.

Write docblocks as `/** ... */` comments in [TSDoc](https://tsdoc.org) syntax, directly above the declaration.

**What needs a docblock:**

- Every exported function, including hooks and components.
- Every exported type, and every property on it whose name and type don't tell the whole story.
- Every exported constant that isn't self-explanatory.
- Unexported functions and types when their purpose or their limits aren't obvious from the code.

**A function's docblock says:**

- What the function does, in one sentence, from the caller's point of view.
- What it's meant to be used for, and when to use something else instead.
- `@param` for a parameter that needs more than its name and type: units, allowed ranges, what `null` means, whether the function keeps or changes the value.
- `@returns` when the return value needs explaining, for example whether it's a new object or the one that was passed in.
- `@throws` for every error the function can throw on purpose, and the condition that causes it. Callers can't see thrown errors in the type, so this is the only place they learn about them.
- `@example` when the call isn't obvious.
- `@deprecated` with the replacement, when the function shouldn't be used in new code. Editors strike through deprecated names, and a lint rule can report every use (see [Suggested Lint Rules for TypeScript](#suggested-lint-rules-for-typescript)).

**A type's docblock says:**

- What the type represents.
- Where its values come from, and how to get one.
- Where to use it, and where not to. If a similar type exists, say which one to use when.

**A property's docblock says** what the type can't: units, ranges, formats, what an empty or `null` value means, and which other properties it depends on. For a [discriminated union](#discriminated-unions), document each member with when that state occurs.

**Say what a reader can't see, however little the code around you says.** Before you write a docblock, read the docblocks and code of what your type comes from and what uses it. That is where the facts are: where a value comes from, when it changes, what `null` means, what a caller must do. Then write those facts down. Never take the neighbours' docblocks as the standard to meet. They may be thin, and a thin docblock beside yours is a reason to say more, not a license to match it. A docblock is deep enough when someone who has never seen the code could use the thing correctly from it alone.

**Document these, always, even when the name seems clear:**

- A property whose type is an object, a function or another type. The name says what it is called, and the docblock says what it holds, who sets it, when it changes, and what the caller does with it.
- A type you declare so it stands apart from another (a receiver's narrower view of a giver's result): say what it is for, which type it is built from, and why it is separate.
- A property that carries a state, such as a phase, a status or an error: say which values occur when, and what clears them.

**Keep docblocks worth reading:**


- Don't restate the name. `/** Gets the user. */` above `getUser` adds nothing. If there's truly nothing to add for a property, leave it without one.
- Don't repeat types. TypeScript already has them, and a copy in a comment goes stale. Write `@param fromIndex - Current position`, never `@param {number} fromIndex`.
- Explain why and when, not how. The code already says how.
- Update the docblock in the same change as the code. A wrong docblock is worse than none, because people and agents trust it.

Don't:

```ts
// ❌ Don't
// features/playlists/moveTrack.ts (anti-pattern)

import type { Playlist } from './Playlist'

// ❌ restates the names, repeats the types, and leaves out the `RangeError`
/**
 * Move track.
 *
 * @param {Playlist} playlist - the playlist
 * @param {number} fromIndex - the from index
 * @param {number} toIndex - the to index
 * @returns {Playlist} the playlist
 */
export const moveTrack = (playlist: Playlist, fromIndex: number, toIndex: number): Playlist => {
	// ...
}
```

Problems with this version:

- The description and the `@param` lines only restate the names, so they tell the reader nothing new.
- The types are repeated in braces, where they can drift from the real signature.
- It doesn't say what the function is for, that it returns a new playlist, or that it throws a `RangeError`. A caller finds out about the error at runtime.

Do:

```ts
// ✅ Do
// features/playlists/Playlist.ts

import type { Track } from './Track'

/**
 * A user's playlist as the editor works with it.
 *
 * Build one from an API response with `toPlaylist`. Don't send this type back to the server: use
 * `PlaylistUpdate`, which leaves out the fields the server owns.
 */
export type Playlist = {
	/** Assigned by the server. Never changes for the life of the playlist. */
	readonly id: string
	/** Name shown to the user. May be empty, in which case the UI shows "Untitled". */
	readonly name: string
	/** Tracks in play order. */
	readonly tracks: readonly Track[]
	/** Total length of all tracks, in whole seconds. */
	readonly durationSeconds: number
	/** When the playlist was last burned to a disc, or `null` if it never has been. */
	readonly lastBurnedAt: Date | null
}
```

```ts
// ✅ Do
// features/playlists/moveTrack.ts

import type { Playlist } from './Playlist'

/**
 * Moves one track to a new position in a playlist.
 *
 * Use this for drag-and-drop reordering in the editor. It doesn't save anything: pass the result
 * to `savePlaylist` when the user is done.
 *
 * @param fromIndex - Current position of the track, counting from 0.
 * @param toIndex - Position the track should end up in, counting from 0.
 * @returns A new playlist. The one passed in isn't changed.
 * @throws {@link RangeError} if either index is outside the playlist's tracks.
 *
 * @example
 * const reordered = moveTrack(playlist, 0, 2)
 */
export const moveTrack = (playlist: Playlist, fromIndex: number, toIndex: number): Playlist => {
	const track = playlist.tracks[fromIndex]

	if (track === undefined) {
		throw new RangeError(`No track at position ${fromIndex}`)
	}

	if (toIndex < 0 || toIndex >= playlist.tracks.length) {
		throw new RangeError(`Can't move a track to position ${toIndex}`)
	}

	return {
		...playlist,
		tracks: playlist.tracks.toSpliced(fromIndex, 1).toSpliced(toIndex, 0, track),
	}
}
```

Don't:

```ts
// ❌ Don't
// features/inventory/PanelConnect.ts (anti-pattern)

import type { ConnectPhase } from './ConnectPhase'

// ❌ states the obvious about a type, and says nothing of where it comes from or where to use it
/** The overlay. */
export type PanelConnectOverlay = {
	/** The phase. */
	readonly phase: ConnectPhase
	readonly error: string | null
	readonly reasonCode: string | null
}

export type PanelConnect = {
	overlay: PanelConnectOverlay // ❌ a property holding another type, with nothing to say what it holds or when
}
```

Problems with this version:

- Nothing says how `PanelConnectOverlay` relates to the hook's own result, so the next reader can't tell whether to use one or the other.
- `phase` is a state, and the docblock doesn't say which values occur, when, or what clears them.
- `error` and `reasonCode` are `null` for most phases, and nothing explains what `null` means or what a caller does with a reason code.
- `overlay` holds another type, and its docblock is missing. The type's own docblock is not read at the point where the property is used.

Do:

```ts
// ✅ Do
// features/inventory/PanelConnect.ts

import type { ConnectPhase } from './ConnectPhase'

/**
 * What the detail panel reads of the connection after the hand-off: the status the connect modal
 * draws, and nothing it could act on. `useConnectAttempt` builds it from `useConnectingOverlay`'s
 * result and keeps that hook's `begin` and `dismiss` to itself.
 *
 * Declared here, by the code that needs it, and not borrowed from `UseConnectingOverlayResult`, so a
 * change to the hook's result fails where `useConnectAttempt` builds this. Don't use it to type the
 * hook's own return.
 */
export type PanelConnectOverlay = {
	/**
	 * Where the connection is. `idle` means show nothing: it is the state before an attempt starts
	 * and after it is dismissed. `connected` clears itself to `idle` after 1.5 seconds. `failed` and
	 * `timeout` stay until the next attempt or a close.
	 */
	readonly phase: ConnectPhase
	/** Message from the `failed` event, or `null` when it carried none and for every other phase. */
	readonly error: string | null
	/**
	 * Machine code for a `failed` phase reached from a rule hold, such as `'ruleTimeout'`. `null`
	 * for every other failure and phase. Map it to copy; never render it, since it isn't display text.
	 */
	readonly reasonCode: string | null
}

export type PanelConnect = {
	/**
	 * The connection's status after the hand-off, for the connect modal to draw. Read-only: it can't
	 * start or clear the connection, which only the actions on this object do. Stays `idle` until a
	 * hand-off succeeds, so a launch that never started shows through `launchFailed`, not here.
	 */
	overlay: PanelConnectOverlay
}
```

### Suggested Layout

For projects where the framework doesn't decide the [project layout](#project-layout), organizing by feature works well. Everything one feature needs (its data access, logic and user interface) lives together, so a change to the feature stays in one folder. The examples in this guide use this layout, with the `@/` import alias pointing at `src`.

```
src/
  app/          entry points: routes, screens, windows, commands
  features/
    editor/
    lists/
      ListStatus.ts
  shared/       code no single feature owns
  api/          code that talks to the server: client, generated types, guards
```

- **`app/`** holds entry points such as routes, screens, windows and commands, and wires features together. It has no feature logic of its own.
- **`features/<feature>/`** holds everything one feature owns.
- **`shared/`** holds code that no single feature owns, like `assertNever` and `formatDate`. When a second feature needs something from a feature folder, move it here instead of importing across features.
- **`api/`** holds the code that talks to the server (see [Data Boundaries](#data-boundaries)). Name this folder after the system it talks to, for example `bridge/` for a native module or `db/` for a database, and add one for each system.

Imports point one way: `app` → `features` → `shared` → `api`. Features don't import from each other.

In an Expo Router or Next.js app, `app/` holds the framework's route files instead, and the rest of the layout can stay the same. React projects add two more folders (see [Layout Additions for React](#layout-additions-for-react)).

### Modules

#### Exports

Only one exported function, component or class per file, along with the types that belong to it. NEVER use default exports. ALWAYS use named exports.

Helpers that are only used by that export stay in the file, unexported. A helper used by several files goes in its own file, named after the function (e.g. `formatName.ts`). Never export a helper just so a test can reach it (see [Don't Expose Code Just for Tests](#dont-expose-code-just-for-tests)).

Exceptions:

- **Barrel `index.ts` files** re-export, which is their whole job.
- **Generated files** follow whatever their generator produces. Don't edit them by hand.
- **Files whose format a tool dictates**, such as framework config files that need `export default`, or React Native codegen specs (see [Platform Notes: React Native](#platform-notes-react-native)).

Exclude generated and tool-dictated files from the matching lint rules in the lint config, so the exceptions are explicit in one place rather than scattered as disable comments.

Don't:

```ts
// ❌ Don't
// shared/formatTrackLength.ts (anti-pattern)

/** Pads a number to two digits with a leading zero. */
// ❌ a second export; a helper other files need gets its own file
export const padTwoDigits = (value: number): string => {
	return String(value).padStart(2, '0')
}

/**
 * Formats a track's length as minutes and seconds, like `3:07`.
 *
 * @param totalSeconds - Length in whole seconds. Must not be negative.
 */
const formatTrackLength = (totalSeconds: number): string => {
	const minutes = Math.floor(totalSeconds / 60)
	const seconds = totalSeconds % 60

	return `${minutes}:${padTwoDigits(seconds)}`
}

export default formatTrackLength // ❌ default export; use a named export
```

Problems with this version:

- Exports a helper alongside the function. If other files need `padTwoDigits`, it belongs in its own file.
- Uses a default export, so every importing file can give the function a different name, and renaming it doesn't update them.

Do:

```ts
// ✅ Do
// shared/formatTrackLength.ts

const padTwoDigits = (value: number): string => {
	return String(value).padStart(2, '0')
}

/**
 * Formats a track's length as minutes and seconds, like `3:07`.
 *
 * @param totalSeconds - Length in whole seconds. Must not be negative.
 */
export const formatTrackLength = (totalSeconds: number): string => {
	const minutes = Math.floor(totalSeconds / 60)
	const seconds = totalSeconds % 60

	return `${minutes}:${padTwoDigits(seconds)}`
}
```

#### Imports

- Group imports in this order, with a blank line between groups: packages, then `@/` project imports, then relative imports from the same folder.
- Files in the same folder import each other, and files in folders inside it, with relative `./` paths. Anything outside the folder uses an `@/` absolute import. Never reach out of a folder with `../`. Since no import climbs out of its folder, moving a folder never breaks its internal imports, and the outside imports that point to it can be rewritten mechanically.
- `@/` imports also have to follow the import direction of the project's layout (see [Suggested Layout](#suggested-layout)).
- Leave off file extensions: `'./toCsvRow'`, not `'./toCsvRow.ts'`. The exception is a project that runs its TypeScript files directly through Node's type stripping, where relative imports need the `.ts` extension. Then use the extension everywhere.
- Import types with `import type`, or mark them inline with `type` when mixed with values.
- Don't create import cycles, type-only imports included. `import type` is erased at runtime, so lint rules such as `import/no-cycle` skip it, but the two files are still tied together: neither can change without the other. A common cycle is a context file that imports its value type from the hook that imports the context. The context owns its value type and the hook imports it. When two files need one type, give it its own file, so neither imports the other for it. Check for cycles with a script that follows type imports too.

Don't:

```ts
// ❌ Don't
// features/lists/exportList.ts (anti-pattern)

// ❌ packages, project and relative imports aren't grouped
import { toCsvRow } from '@/features/lists/toCsvRow' // ❌ same folder: use './toCsvRow'
import { PathLike, writeFileSync } from 'node:fs' // ❌ `PathLike` is a type: import it with `type`
import { formatDate } from '../../shared/formatDate' // ❌ outside the folder: use '@/shared/formatDate'
import type { ListItem } from '@/api/generated/ListItem.ts' // ❌ no file extension
```

Problems with this version:

- Packages, project imports, and relative imports are mixed together with no grouping.
- A file in the same folder is imported with `@/`, while a file outside the folder is reached with `../`.
- An import includes the file extension.
- `PathLike` is a type, but it's imported as a value, which fails when `verbatimModuleSyntax` is enabled.

Do:

```ts
// ✅ Do
// features/lists/exportList.ts

import { type PathLike, writeFileSync } from 'node:fs'

import type { ListItem } from '@/api/generated/ListItem'
import { formatDate } from '@/shared/formatDate'

import { toCsvRow } from './toCsvRow'
```

#### File Names

A file is named after the thing it exports, with the same spelling and casing: `formatTrackLength.ts` exports `formatTrackLength`, and `MyComponent.tsx` exports `MyComponent`. Anyone looking for a function can then find it by file name.

Types that are shared within a folder go in that folder's `types.ts`. Name a file after a type, like `SaveState.ts` or `ListStatus.ts`, only when that type and its related values are the file's whole subject.

### Testing in TypeScript

These are the TypeScript tools and conventions for the practices in [Testing](#testing).

- Put a test next to the file it tests, named after it with `.test` added: `fetchListItems.test.ts` for `fetchListItems.ts`.
- Keep end-to-end tests in their own folder, since they test the whole app rather than one file. Playwright is a good default for web apps.
- Test code follows the rest of this guide, apart from what testing tools require.
- Never mock a module the project owns, such as `vi.mock('./getListItems')`.
- Use `// @ts-expect-error` with a reason to check that code rejects input its types don't allow (see [Type Guards and Narrowing](#type-guards-and-narrowing)).
- Control time with the test runner's fake timers, for example `vi.useFakeTimers()`.

To fake the network, there are two good options:

- **Mock Service Worker (MSW)** intercepts requests and answers them with route handlers. It works with any test runner, in Node and in the browser, and the same handlers can serve fake data during development. The example in [Testing React Components](#testing-react-components) uses it.
- **[`vitest-fetch-mock`](https://www.npmjs.com/package/vitest-fetch-mock)** replaces the global `fetch` in Vitest projects, which makes it a good fit for Vite apps. Setup is lighter than MSW's. Reset it after each test so one test's responses can't leak into the next. `mockResponse` answers every request, while `mockIf` fakes only matching requests and lets the rest through to the real network, so prefer `mockResponse` unless you're deliberately letting some requests through.

Don't:

```ts
// ❌ Don't
// api/fetchListItems.test.ts (anti-pattern)

import { describe, expect, it, vi } from 'vitest'

import { fetchListItems } from './fetchListItems'
import { isListItem } from './isListItem'

// ❌ mocks a module the project owns, so the real guard never runs
vi.mock('./isListItem', () => ({
	isListItem: vi.fn(() => true),
}))

describe('fetchListItems', () => {
	it('works', async () => { // ❌ the name describes nothing
		// ❌ replaces `fetch` by hand and never restores it
		globalThis.fetch = vi.fn(() => Promise.resolve(new Response('[{}]')))

		await fetchListItems('fruit')

		expect(isListItem).toHaveBeenCalled() // ❌ checks a call, not the result
	})
})
```

Problems with this version:

- It mocks `isListItem`, a module the project owns, so the real guard never runs. The test passes with data that should be rejected.
- It checks that a function was called, not what the caller gets back.
- It replaces the global `fetch` by hand and never restores it, so the fake leaks into every test that runs after it.
- The test name "works" describes nothing.

Do:

```ts
// ✅ Do
// vitest.setup.ts

import { vi } from 'vitest'
import createFetchMock from 'vitest-fetch-mock'

const fetchMocker = createFetchMock(vi)

fetchMocker.enableMocks()
```

```ts
// ✅ Do
// api/fetchListItems.test.ts

import { afterEach, describe, expect, it } from 'vitest'

import { fetchListItems } from './fetchListItems'

afterEach(() => {
	fetchMock.resetMocks()
})

describe('fetchListItems', () => {
	describe('given the server returns list items', () => {
		it('returns the items', async () => {
			const items = [{ id: '1', label: 'Banana', pinned: false }]
			fetchMock.mockResponse(JSON.stringify(items))

			await expect(fetchListItems('fruit')).resolves.toEqual(items)
		})
	})

	describe('given the server returns an item that is missing a field', () => {
		it('rejects instead of returning unchecked data', async () => {
			fetchMock.mockResponse(JSON.stringify([{ id: '1', label: 'Banana' }]))

			await expect(fetchListItems('fruit')).rejects.toThrow('Unexpected response for list fruit')
		})
	})

	describe('given the server fails', () => {
		it('rejects with the status', async () => {
			fetchMock.mockResponse('', { status: 500 })

			await expect(fetchListItems('fruit')).rejects.toThrow("Couldn't load list fruit: 500")
		})
	})
})
```

### Suggested Lint Rules for TypeScript

Linting is more a matter of preference than compiler settings are. The compiler options and the rules in the rest of this part are requirements. The lint rules in this section are suggestions. Each one catches a violation of this guide automatically, and each team adopts the ones that fit its codebase. A team can reasonably leave some out, especially the custom rules at the end.

A few things to keep in mind:

- **This guide isn't the source of truth for a lint config.** It names rules and says what each one is for. The config lives in each project. The custom rules live in [eslint-guardrails](https://github.com/curiosity26/eslint-guardrails), where each rule is its own npm package with its own version, so projects can install and upgrade them one at a time.
- **Rule names and options change between versions.** The names below are for ESLint with `typescript-eslint` 8. ESLint 8 and earlier use `.eslintrc` files, ESLint 9 and later use flat config, and plugins rename and retire rules between major versions. Check each rule against the versions the project uses.
- **Other linters work too.** A project that uses Biome or Oxlint can apply whichever of its rules cover the same ground.
- **Changing a project's lint setup is its own change.** Don't add or tighten rules as part of an unrelated change. Agree on it with the team first.

A good starting point is the `typescript-eslint` `strict-type-checked` config. Its `no-unsafe-*` rules catch `any` leaking in from untyped sources like `response.json()`. On top of that, these rules cover parts of this guide:

Type safety:

- `@typescript-eslint/no-explicit-any`: no `any` (see [No `any`](#no-any)).
- `@typescript-eslint/no-non-null-assertion` and `@typescript-eslint/consistent-type-assertions` with `assertionStyle: 'never'`: no `!` and no `as` or `<T>` casts, while still allowing `as const` (see [Type Guards and Narrowing](#type-guards-and-narrowing)).
- `@typescript-eslint/ban-ts-comment` with `ts-ignore` and `ts-nocheck` set to `true`, and `ts-expect-error` set to `'allow-with-description'`: no `@ts-ignore` or `@ts-nocheck`, and every `@ts-expect-error` gives a reason. Set `minimumDescriptionLength` to about 10, so a reason like "fix" doesn't pass.
- `no-restricted-syntax` with the selectors `VariableDeclarator[definite=true]` and `PropertyDefinition[definite=true]`: no definite assignment assertions (`let value!: T`).
- `@typescript-eslint/prefer-nullish-coalescing` with `ignorePrimitives: { string: true }`: `??` instead of `||` for defaults, except for strings, where `||` is allowed (see [Type Guards and Narrowing](#type-guards-and-narrowing)).
- `@typescript-eslint/explicit-module-boundary-types`: explicit parameter and return types on exported functions (see [Let the Compiler Guide the Work](#let-the-compiler-guide-the-work)).
- `prefer-const`: no `let` unless the variable is reassigned (see [Immutability](#immutability)).
- `no-restricted-syntax` with the `TSEnumDeclaration` selector: no enums (see [Enums](#enums)).
- `no-restricted-syntax` with selectors that match `TSIndexedAccessType` and `Pick`, `Omit`, `Partial`, `Required` or `Readonly` on a type named `Use<Domain>Result`, `<Thing>ContextValue` or `<Component>Props`: no borrowed giver or props types (see [Giver, Receiver and Concept Types](#giver-receiver-and-concept-types)). Skip the props of a library's components, and the concept types that have `Props` in their name. The `ReturnType`, `Parameters` and `ComponentProps` forms can't be told apart from a library's by syntax, so a project script that follows the imports checks them, and checks that no shared type is imported from a hook's file.
- `@typescript-eslint/switch-exhaustiveness-check`: every case of a union is handled (see [Exhaustive Switch Statements](#exhaustive-switch-statements)).
- `@typescript-eslint/consistent-type-definitions` set to `type`: no interfaces (see [Types over Interfaces](#types-over-interfaces)).

Documentation (see [Documentation](#documentation)):

- `jsdoc/require-jsdoc` from `eslint-plugin-jsdoc`, with `publicOnly: true` and `contexts` that include `TSTypeAliasDeclaration` and exported arrow functions: every exported function and type has a docblock.
- `jsdoc/require-description`: a docblock has a description, not only tags.
- `jsdoc/require-throws`: a function with a `throw` statement has a `@throws` tag. It only sees `throw` statements in the function's own body, so errors thrown by the functions it calls still need documenting by hand.
- `jsdoc/no-types`: no types repeated in `@param` and `@returns`.
- `jsdoc/informative-docs`: a description can't just restate the name.
- `jsdoc/require-jsdoc` with a `contexts` selector for the properties of `Use<Domain>Result`, `<Thing>ContextValue` and `<Component>Props` types whose type is an object literal, or a function that isn't a handler or a setter (a key that doesn't start with `on` or `set`): a property that holds an object or does work has a docblock. Handlers and setters, and plain strings, numbers and booleans, can stay undocumented when the name says it all. Requiring a docblock on every property would only get restated names.
- `tsdoc/syntax` from `eslint-plugin-tsdoc`: docblocks are valid TSDoc.
- `@typescript-eslint/no-deprecated`: no use of anything marked `@deprecated`.

Modules:

- `import/no-default-export`: named exports only (see [Exports](#exports)).
- `import/order` with groups for packages, `@/` imports and relative imports: import grouping (see [Imports](#imports)).
- `no-restricted-imports` with the pattern `../*`: no imports that reach out of a folder (see [Imports](#imports)).
- `import/no-restricted-paths` zones, or `eslint-plugin-boundaries`: imports only point one way between the areas of the project's layout (see [Suggested Layout](#suggested-layout)).
- `@typescript-eslint/consistent-type-imports`: `import type` for type-only imports (see [Imports](#imports)).

Generated files and files whose format a tool dictates are excluded from these rules in the lint config (see [Exports](#exports)).

Some rules in this guide have no off-the-shelf lint rule. [eslint-guardrails](https://github.com/curiosity26/eslint-guardrails) publishes a small plugin for each one, so a team installs only the ones it wants. Each plugin holds a single rule, supports ESLint 8, 9 and 10, and comes with a recommended config that turns the rule on as a warning:

| Rule in this guide | Package |
| --- | --- |
| `unknown` only as a guard's parameter or a caught error (see [Data Boundaries](#data-boundaries)) | [`@curiosity26/eslint-plugin-unknown-only-in-guards`](https://www.npmjs.com/package/@curiosity26/eslint-plugin-unknown-only-in-guards) |
| A `switch` on a union ends with `default: return assertNever(...)` (see [Exhaustive Switch Statements](#exhaustive-switch-statements)) | [`@curiosity26/eslint-plugin-require-assert-never`](https://www.npmjs.com/package/@curiosity26/eslint-plugin-require-assert-never). Uses type information by default |
| One export per file, in a file named after it (see [Exports](#exports) and [File Names](#file-names)) | [`@curiosity26/eslint-plugin-filename-matches-export`](https://www.npmjs.com/package/@curiosity26/eslint-plugin-filename-matches-export) |
| Tests don't mock modules the project owns (see [Testing in TypeScript](#testing-in-typescript)) | [`@curiosity26/eslint-plugin-no-mock-own-modules`](https://www.npmjs.com/package/@curiosity26/eslint-plugin-no-mock-own-modules) |

Two rules need the whole project at once, which a linter can't see, so they're CI checks instead:

| Rule in this guide | How to check it |
| --- | --- |
| Generated boundary types are current (see [Data Boundaries](#data-boundaries)) | CI job that regenerates them and fails on a diff |
| No exports used only by tests (see [Don't Expose Code Just for Tests](#dont-expose-code-just-for-tests)) | `knip --production`, which ignores test files and so reports exports that only tests use |

## Part 3: React

This part applies to React and React Native apps written in TypeScript. Everything in Parts 1 and 2 applies as well.

### Layout Additions for React

React projects add two folders to the [suggested layout](#suggested-layout):

```
src/
  app/
  features/
    lists/
      DataList/
  components/   common components used across the app
  hooks/        general-purpose hooks used across the app
  shared/
  api/
```

- **`components/`** holds common components that aren't tied to a feature, like buttons, layout primitives, and generic components like `ItemList`. A component that belongs to one feature stays in that feature.
- **`hooks/`** holds hooks that are general purpose or used across the whole app, like `useDebounce` or `useMediaQuery`. A hook that belongs to one feature stays in that feature.

Both sit in the same layer as `shared/`, so imports point one way: `app` → `features` → `components`, `hooks` and `shared` → `api`. `components`, `hooks` and `shared` can import from each other, but never from a feature. When a second feature needs something from a feature folder, move it to `components/`, `hooks/` or `shared/`, depending on what it is, instead of importing across features.

### Component Files

Components follow the same module rules as any other TypeScript code (see [Modules](#modules)): one exported component per file, named exports only, and a file named after its component. The component's `Props` type is exported from the same file.

In the case of more complex components where there are multiple files in the domain, a folder can group the files together, but the folder name should be the same as the name of the entry component. Child components used only by that component live in its folder too (see [Decomposition](#decomposition)).

Don't:

- MyComponent
  + MyChildComponent.tsx
  + MyBadComponent.tsx
  - index.ts

```tsx
// ❌ Don't
// MyComponent/MyChildComponent.tsx (anti-pattern)

import type { FC } from 'react'

/** What a parent passes to `MyChildComponent`. */
export type MyChildComponentProps = {
	/** Name to show. */
	readonly name: string
}

/** Shows a name. Used only by its parent component. */
export const MyChildComponent: FC<MyChildComponentProps> = ({ name }) => {
	return <div>{name}</div>
}
```

```tsx
// ❌ Don't
// MyComponent/MyBadComponent.tsx (anti-pattern)

import type { FC } from 'react'

import { MyChildComponent } from './MyChildComponent'

/** What a parent passes to `MyBadComponent`. */
export type MyBadComponentProps = {
	/** Name to show. */
	readonly name: string
}

/** Shows a name. */
// ❌ named `MyBadComponent`, but its folder is `MyComponent`
export const MyBadComponent: FC<MyBadComponentProps> = ({ name }) => {
	return <MyChildComponent name={name} />
}
```

```ts
// ❌ Don't
// MyComponent/index.ts (anti-pattern)

// ❌ the folder's entry doesn't match the folder's name
export { MyBadComponent, type MyBadComponentProps } from './MyBadComponent'
```

Problems with this version:

- The entry component is named `MyBadComponent`, but the folder is `MyComponent`. Imports from the folder no longer match what they return.

Do:

- MyComponent
  + MyChildComponent.tsx
  + MyComponent.tsx
  - index.ts

```tsx
// ✅ Do
// MyComponent/MyChildComponent.tsx

import type { FC } from 'react'

/** What a parent passes to `MyChildComponent`. */
export type MyChildComponentProps = {
	/** Name to show. */
	readonly name: string
}

/** Shows a name. Used only by its parent component. */
export const MyChildComponent: FC<MyChildComponentProps> = ({ name }) => {
	return <div>{name}</div>
}
```

```tsx
// ✅ Do
// MyComponent/MyComponent.tsx

import type { FC } from 'react'

import { MyChildComponent } from './MyChildComponent'

/** What a parent passes to `MyComponent`. */
export type MyComponentProps = {
	/** Name to show. */
	readonly name: string
}

/** Shows a name. */
export const MyComponent: FC<MyComponentProps> = ({ name }) => {
	return <MyChildComponent name={name} />
}
```

```ts
// ✅ Do
// MyComponent/index.ts

export { MyComponent, type MyComponentProps } from './MyComponent'
```

### Function Components

Modern React prefers function components over class components. There's no rule that states we can't use class components, but there should be strong justification that proves a class component is the better solution.

Arrow functions are also preferred over traditional functions (see [Functions](#functions) for the exceptions). When using arrow functions for components, they should be typed using the `FC` type from the `react` library. `FC` is a type, so import it with `import type` (see [Imports](#imports)). If the component takes props, a well defined prop type should accompany the component, reusing the same name as the component the props are used for, appending `Props` to the end of the type's name.

Every prop is marked `readonly`. Props are inputs owned by the parent, and a component should never mutate them.

Don't:

```tsx
// ❌ Don't
// MyComponent.tsx (anti-pattern)

/** What a parent passes to `MyComponent`. */
export type MyComponentProps = {
	/** Name to show. */
	readonly name: string
}

/** Shows a name. */
export const MyComponent = ({ name }: MyComponentProps) => { // ❌ not typed with `FC`
	return <div>{name}</div>
}
```

Problems with this version:

- The component isn't typed with `FC`.

Don't:

```tsx
// ❌ Don't
// MyComponent.tsx (anti-pattern)

/** What a parent passes to `MyComponent`. */
export type MyComponentProps = {
	/** Name to show. */
	readonly name: string
}

/** Shows a name. */
export function MyComponent({ name }: MyComponentProps) { // ❌ a function declaration; use an arrow function typed with `FC`
	return <div>{name}</div>
}
```

Problems with this version:

- Uses a function declaration instead of an arrow function typed with `FC`.

Don't:

```tsx
// ❌ Don't
// MyComponent.tsx (anti-pattern)

import type { FC } from 'react'

/** What a parent passes to `MyComponent`. */
export type SomeProps = { // ❌ name it `MyComponentProps`
	/** Name to show. */
	readonly name: string
}

/** Shows a name. */
export const MyComponent: FC<SomeProps> = ({ name }) => {
	return <div>{name}</div>
}
```

Problems with this version:

- The props type isn't named after the component. It should be `MyComponentProps`.

Don't:

```tsx
// ❌ Don't
// MyComponent.tsx (anti-pattern)

import type { FC } from 'react'

/** What a parent passes to `MyComponent`. */
export type MyComponentProps = {
	/** Name to show. */
	name: string // ❌ not `readonly`
}

/** Shows a name. */
export const MyComponent: FC<MyComponentProps> = ({ name }) => {
	return <div>{name}</div>
}
```

Problems with this version:

- The prop isn't marked `readonly`.

Do:

```tsx
// ✅ Do
// MyComponent.tsx

import type { FC } from 'react'

/** What a parent passes to `MyComponent`. */
export type MyComponentProps = {
	/** Name to show. */
	readonly name: string
}

/** Shows a name. */
export const MyComponent: FC<MyComponentProps> = ({ name }) => {
	return <div>{name}</div>
}
```

#### Generic Components

`FC<Props>` can't express a generic component, because the type parameter has to belong to the function itself. Generic components are the one exception to the `FC` rule: write them as a generic arrow function with typed props and a `ReactNode` return type. The trailing comma in `<T,>` keeps the `.tsx` parser from reading it as JSX.

Do:

```tsx
// ✅ Do
// components/ItemList.tsx

import type { ComponentType, ReactNode } from 'react'

/** What a parent passes to `ItemList`. */
export type ItemListProps<T> = {
	/** Items to show, in order. */
	readonly items: readonly T[]
	/** Returns a key that is unique and stable for an item. */
	readonly getKey: (item: T) => string
	/** Draws one item. `ItemList` renders it once per item as JSX, so it can hold its own state and hooks. */
	readonly Item: ComponentType<ItemProps<T>>
}

/** What `ItemList` passes to each `Item`. */
export type ItemProps<T> = {
	/** The item to draw. */
	readonly item: T
}

/**
 * Shows any kind of items as a list.
 *
 * Use it when a list needs no behavior of its own. The caller decides how each item looks.
 */
export const ItemList = <T,>({ items, getKey, Item }: ItemListProps<T>): ReactNode => {
	return (
		<ul>
			{items.map((item) => (
				<li key={getKey(item)}>
					<Item item={item} />
				</li>
			))}
		</ul>
	)
}
```

`Item` is rendered for every item each time `ItemList` renders. For a list of any size, pass a row component wrapped in `memo()`, and a component that stays the same between renders (see [List Rows](#list-rows)). A caller passes the component and never a function that returns elements.

### Decomposition

- **A child component used by one parent lives in that parent's folder.** If the child has files of its own, it gets its own folder inside the parent's folder. A component used more widely moves up only as far as it needs to: one shared within an area of the app stays in that area, and common components used across the app go in a top-level folder like `components/` (see [Layout Additions for React](#layout-additions-for-react)).
- **A named region of JSX becomes a named component.** If you'd describe part of a component's JSX by name, like "the title bar", "the footer" or "the toolbar", or you're tempted to label it with a comment, extract it into a component with that name.
- **Each component calls the hooks whose results it uses.** A parent doesn't call a hook just to pass its result down as props. This works because shared state lives in a provider or store (see [State Placement](#state-placement)), so every component that calls the hook gets the same state. If two siblings need the same local state, move that state into a provider instead of calling the hook in their parent. Passing a plain value a child needs, like a `listId`, is still fine. A value that changes often should never pass through a component that doesn't draw it (see [Subscribe Where It's Drawn](#subscribe-where-its-drawn)).

Don't:

```tsx
// ❌ Don't
// features/recorder/RecorderScreen.tsx (anti-pattern)

import type { FC } from 'react'

import { RecordButton } from '@/features/recorder/RecordButton' // ❌ used only here; move it into this screen's folder
import { useRecorder } from '@/features/recorder/useRecorder'

/** The recorder's screen: its title bar and the record button. */
export const RecorderScreen: FC = () => {
	const recorder = useRecorder() // ❌ called only to pass down; `RecordButton` should call it

	return (
		<main>
			{/* ❌ a region labeled with a comment; make it a `RecorderTitleBar` component */}
			<header>
				<h1>Recorder</h1>
				{recorder.isRecording ? <span>Recording</span> : null}
			</header>
			<RecordButton recorder={recorder} />
		</main>
	)
}
```

Problems with this version:

- `RecordButton` is only used here, but it sits at the feature level instead of in `RecorderScreen`'s folder.
- The title bar is a named region of JSX, labeled with a comment, instead of a `RecorderTitleBar` component.
- `RecorderScreen` calls `useRecorder` only to pass the result to `RecordButton` as a prop. `RecordButton` should call the hook itself.

Do:

- RecorderScreen
  + RecorderTitleBar.tsx
  + RecorderScreen.tsx
  + RecordButton.tsx
  - index.ts

```tsx
// ✅ Do
// features/recorder/RecorderScreen/RecorderScreen.tsx

import type { FC } from 'react'

import { RecordButton } from './RecordButton'
import { RecorderTitleBar } from './RecorderTitleBar'

/** The recorder's screen: its title bar and the record button. */
export const RecorderScreen: FC = () => {
	return (
		<main>
			<RecorderTitleBar />
			<RecordButton />
		</main>
	)
}
```

```tsx
// ✅ Do
// features/recorder/RecorderScreen/RecordButton.tsx

import type { FC } from 'react'

import { useRecorder } from '@/features/recorder/useRecorder'

/** Starts a recording, or stops the one that's running. */
export const RecordButton: FC = () => {
	const { isRecording, start, stop } = useRecorder()

	return (
		<button type="button" onClick={isRecording ? stop : start}>
			{isRecording ? 'Stop' : 'Record'}
		</button>
	)
}
```

### Composition

A component can get its content in two ways. Its props can describe the content, with flags and data that the component turns into elements. Or the caller can pass the elements in. The second way is composition, and it's the default for shared components, because each caller arranges the content it needs without the component having to know about it.

When to compose:

- **A shared component takes its content as elements, not as flags and data.** A prop that exists only to show, hide, swap or fill in a region of the component, like `showCloseButton`, `footerText` or `headerActionLabel`, means that region should be passed in instead.
- **A shared component has at most two of those props.** At the third, split it into parts that the caller puts together. Props that only change how the component looks, like `size` or `tone`, don't count.
- **Don't compose what has one arrangement.** A feature component with one caller takes the props it needs. Parts that always appear together, in the same order, are one component.

How to compose:

- **Use `children` for the main content, and a named `ReactNode` prop for a region whose place the component decides**, like `icon`.
- **A component with several regions that callers arrange becomes a set of parts**: a root, and the pieces that go inside it. Each part is its own file with its own named export. Its name starts with the root's name, like `Panel`, `PanelHeader` and `PanelBody`. The parts live in a folder named after the root, and the folder's `index.ts` exports the ones callers use (see [Component Files](#component-files)).
- **Never attach a part to its root, as in `Panel.Header`.** It puts several components behind one export, the bundler can't drop the parts a caller doesn't use, and a server component can't reach a part through a client component.
- **The root holds the state the parts share, and provides it.** Parts read it with a `use<Root>` hook that throws outside the root, so a part in the wrong place fails with a clear message (see [State Placement](#state-placement)). The root holds only what two or more parts need. State that one part draws stays in that part.
- **Read a context only through its hook.** A component never calls `useContext` itself, not even for a context in its own folder. The `use<Thing>` hook owns the context, the error for a missing provider and what the reader gets. Write the hook if there isn't one.
- **Export the hook.** A caller that needs a part the folder doesn't have can then write its own, without a change to the shared component.
- **Never pass a function that returns elements for a component to call.** A `renderTrigger`, `renderHeader` or `renderItem` prop is a function the component calls to get content, and that skirts how React renders. The function runs inside the caller's component, not as a component of its own, so it can't hold state or call hooks, and it can't be replaced without changing the component that takes it. Pass the element. When the content needs data the component owns, pass a component (`ComponentType<Props>`) and render it as JSX, as `Item` does in [Generic Components](#generic-components). When the content needs state the root holds, the root provides it, and the part reads it with a hook (`use<Root>`), as above.
- **A slot the root repeats is a child component.** A table's columns, a grid's card and a view's detail panel are children of the root, as in `<DataTable><DataTableColumn title="Name"><NameCell /></DataTableColumn></DataTable>`. The root reads each column's props for its layout, and draws the cell inside a context that holds the current row. The cell is an ordinary component that reads the row through a hook. Since the root can hold any item, the hook takes a type guard and throws outside a row or when the guard rejects the item. Pass what a cell needs beyond the row as props on the cell element (`<FieldCell field="name" />`), and memoize the elements, since the root keeps its rows as they were while the children are unchanged.
- **Hand a part its state through the root's context, not a prop.** A `DropdownPanel` draws from the `Dropdown` around it through `useDropdownHandle`, so the owner doesn't pass the handle down to it. A parent that only forwards a prop to a part is a sign the root should provide it.
- **Library APIs that take a render function are the one exception**, such as React Native's `FlatList` `renderItem`. Pass a stable function that returns a memoized component, and keep your own components free of the pattern.

Composition doesn't reduce rendering on its own. A part that receives `children` doesn't re-render them when its own state changes, but the parts' shared context still follows [Contexts and Stores](#contexts-and-stores), and a caller that builds the parts from a value that changes re-renders all of them (see [Subscribe Where It's Drawn](#subscribe-where-its-drawn)).

Don't:

```tsx
// ❌ Don't
// components/Panel.tsx (anti-pattern)

import { type FC, type ReactNode, useState } from 'react'

/** What a parent passes to `Panel`. */
export type PanelProps = {
	/** The panel's heading. */
	readonly title: string
	/** The panel's main content. */
	readonly children: ReactNode
	/** Whether the user can collapse the body. */
	readonly isCollapsible?: boolean
	/** Whether to show a close button in the header. */
	readonly showCloseButton?: boolean // ❌ needs `onClose`, but nothing ties the two together
	/** Called when the user presses the close button. */
	readonly onClose?: () => void
	/** Label for an extra button in the header. */
	readonly headerActionLabel?: string // ❌ a prop for each region; every new need adds another
	/** Called when the user presses the extra button. */
	readonly onHeaderAction?: () => void
	/** Text for a footer under the body. */
	readonly footerText?: string
}

/** A titled box, with an optional collapse button, close button, header action and footer. */
export const Panel: FC<PanelProps> = ({
	title,
	children,
	isCollapsible = false,
	showCloseButton = false,
	onClose,
	headerActionLabel,
	onHeaderAction,
	footerText,
}) => {
	const [isOpen, setIsOpen] = useState(true)

	return (
		<section>
			<header>
				<h2>{title}</h2>
				{headerActionLabel ? (
					<button type="button" onClick={onHeaderAction}>
						{headerActionLabel}
					</button>
				) : null}
				{isCollapsible ? (
					<button type="button" onClick={() => setIsOpen(!isOpen)}>
						{isOpen ? 'Collapse' : 'Expand'}
					</button>
				) : null}
				{showCloseButton ? (
					<button type="button" onClick={onClose}>
						Close
					</button>
				) : null}
			</header>
			{/* ❌ collapsing removes the body from the tree, and loses what the user typed */}
			{isOpen ? <div>{children}</div> : null}
			{footerText ? <footer>{footerText}</footer> : null}
		</section>
	)
}
```

Problems with this version:

- Six of the eight props exist only to show or fill in a region. Each new caller with a new need adds another prop, and another branch in `Panel`.
- Props that only work together aren't tied together. `showCloseButton` without `onClose` type-checks, and renders a button that does nothing.
- A caller can't change the order of the header's buttons, or put anything else in the header, without a change to the shared component.
- The body is removed from the tree when the panel collapses, so anything the user typed in it is lost (see [Tree Shape](#tree-shape)).

Do:

- components/Panel
  + Panel.tsx
  + PanelBody.tsx
  + PanelContext.ts
  + PanelHeader.tsx
  + PanelTitle.tsx
  + PanelToggle.tsx
  + usePanel.ts
  - index.ts

```ts
// ✅ Do
// components/Panel/PanelContext.ts

import { createContext } from 'react'

/** What a `Panel` shares with the parts inside it. */
export type PanelContextValue = {
	/** Whether the panel's body is showing. */
	readonly isOpen: boolean
	/** The `id` of the body's element, for `aria-controls`. */
	readonly bodyId: string
	/** Opens the body if it's closed, and closes it if it's open. */
	readonly toggle: () => void
}

/** Carries a panel's state to its parts. Read it with `usePanel`, not directly. */
export const PanelContext = createContext<PanelContextValue | null>(null)
```

```tsx
// ✅ Do
// components/Panel/Panel.tsx

import { type FC, type ReactNode, useId, useMemo, useState } from 'react'

import { PanelContext } from './PanelContext'

/** What a parent passes to `Panel`. */
export type PanelProps = {
	/** The panel's parts, such as `PanelHeader` and `PanelBody`, in the order they should appear. */
	readonly children: ReactNode
	/** Whether the body shows at first. Later changes to this value are ignored. */
	readonly isInitiallyOpen?: boolean
}

/**
 * A titled box whose body can be collapsed.
 *
 * The root of a set of parts. Put `PanelHeader` and `PanelBody` inside it, and anything else the
 * panel needs. It decides nothing about what the header or the body contain.
 */
export const Panel: FC<PanelProps> = ({ children, isInitiallyOpen = true }) => {
	const [isOpen, setIsOpen] = useState(isInitiallyOpen)
	const bodyId = useId()

	const value = useMemo(
		() => ({
			isOpen,
			bodyId,
			toggle: () => {
				setIsOpen((previous) => !previous)
			},
		}),
		[isOpen, bodyId],
	)

	return (
		<section>
			<PanelContext value={value}>{children}</PanelContext>
		</section>
	)
}
```

```ts
// ✅ Do
// components/Panel/usePanel.ts

import { use } from 'react'

import { PanelContext, type PanelContextValue } from './PanelContext'

/** What `usePanel` returns. */
export type UsePanelResult = PanelContextValue

/**
 * Gives a part the state of the `Panel` it's inside.
 *
 * Use it to write a part the `Panel` folder doesn't have.
 *
 * @throws {@link Error} if the component isn't inside a `Panel`.
 */
export const usePanel = (): UsePanelResult => {
	const value = use(PanelContext)

	if (value === null) {
		throw new Error('usePanel must be used inside <Panel>')
	}

	return value
}
```

```tsx
// ✅ Do
// components/Panel/PanelToggle.tsx

import type { FC } from 'react'

import { usePanel } from './usePanel'

/** A button that collapses or expands the body of the `Panel` it's inside. */
export const PanelToggle: FC = () => {
	const { isOpen, bodyId, toggle } = usePanel()

	return (
		<button type="button" aria-expanded={isOpen} aria-controls={bodyId} onClick={toggle}>
			{isOpen ? 'Collapse' : 'Expand'}
		</button>
	)
}
```

```tsx
// ✅ Do
// components/Panel/PanelBody.tsx

import type { FC, ReactNode } from 'react'

import { usePanel } from './usePanel'

/** What a parent passes to `PanelBody`. */
export type PanelBodyProps = {
	/** The panel's main content. It stays mounted while the panel is collapsed. */
	readonly children: ReactNode
}

/** The part of a `Panel` that collapses. */
export const PanelBody: FC<PanelBodyProps> = ({ children }) => {
	const { isOpen, bodyId } = usePanel()

	return (
		<div id={bodyId} hidden={!isOpen}>
			{children}
		</div>
	)
}
```

```ts
// ✅ Do
// components/Panel/index.ts

export { Panel, type PanelProps } from './Panel'
export { PanelBody, type PanelBodyProps } from './PanelBody'
export { PanelHeader, type PanelHeaderProps } from './PanelHeader'
export { PanelTitle, type PanelTitleProps } from './PanelTitle'
export { PanelToggle } from './PanelToggle'
export { usePanel, type UsePanelResult } from './usePanel'
```

`PanelHeader` and `PanelTitle` only wrap their `children` in a `header` and an `h2`. One context is enough here, because every part that reads it draws `isOpen`.

```tsx
// ✅ Do
// features/checkout/ShippingPanel/ShippingPanel.tsx

import type { FC } from 'react'

import { Panel, PanelBody, PanelHeader, PanelTitle, PanelToggle } from '@/components/Panel'

import { ShippingForm } from './ShippingForm'

/** What a parent passes to `ShippingPanel`. */
export type ShippingPanelProps = {
	/** Called when the user dismisses the panel. */
	readonly onClose: () => void
}

/** The shipping step of checkout, in a panel the user can collapse or dismiss. */
export const ShippingPanel: FC<ShippingPanelProps> = ({ onClose }) => {
	return (
		<Panel>
			<PanelHeader>
				<PanelTitle>Shipping</PanelTitle>
				<PanelToggle />
				<button type="button" onClick={onClose}>
					Close
				</button>
			</PanelHeader>
			<PanelBody>
				<ShippingForm />
			</PanelBody>
		</Panel>
	)
}
```

The close button is the caller's own. `Panel` didn't have to change to allow it.

Don't:

```tsx
// ❌ Don't
// components/Menu.tsx (anti-pattern)

import { type FC, type ReactNode, useState } from 'react'

/** What a parent passes to `Menu`. */
export type MenuProps = {
	/** Draws the button that opens the menu. */
	readonly renderTrigger: (props: { onClick: () => void }, state: { isOpen: boolean }) => ReactNode // ❌ a function `Menu` calls to get content
	/** The menu's rows. */
	readonly children: ReactNode
}

/** A button and the menu it opens. */
export const Menu: FC<MenuProps> = ({ renderTrigger, children }) => {
	const [isOpen, setIsOpen] = useState(false)

	return (
		<div>
			{renderTrigger({ onClick: () => setIsOpen(!isOpen) }, { isOpen })}
			{isOpen ? <ul>{children}</ul> : null}
		</div>
	)
}
```

Problems with this version:

- `renderTrigger` runs inside `Menu`'s render, so what it returns isn't a component. It has no state or hooks of its own, and `Menu` runs it again on every render.
- The trigger is wired into a function that nothing outside it controls. To change how the trigger looks or works, you change the function the caller passes, and `isOpen` reaches the trigger only through that call.
- Every caller has to know to spread `props` on the right element. Nothing checks that they did.

Do:

```tsx
// ✅ Do
// components/MenuContext.ts

import { createContext } from 'react'

/** What a `Menu`'s parts share: whether it is open, and how to toggle it. */
export type MenuContextValue = {
	/** Whether the rows are showing. */
	readonly isOpen: boolean
	/** Opens the menu when closed, closes it when open. */
	readonly toggle: () => void
}

/** Provided by `Menu`; `null` outside one. */
export const MenuContext = createContext<MenuContextValue | null>(null)
```

```tsx
// ✅ Do
// components/Menu.tsx

import { type FC, type ReactNode, useMemo, useState } from 'react'

import { MenuContext } from './MenuContext'

/** What a parent passes to `Menu`. */
export type MenuProps = {
	/** A `MenuToggle` and a `MenuContent`, side by side. */
	readonly children: ReactNode
}

/** Holds a menu's open state for its parts. It draws nothing itself. */
export const Menu: FC<MenuProps> = ({ children }) => {
	const [isOpen, setIsOpen] = useState(false)
	const value = useMemo(() => ({ isOpen, toggle: () => setIsOpen((open) => !open) }), [isOpen])

	return <MenuContext.Provider value={value}>{children}</MenuContext.Provider>
}
```

```tsx
// ✅ Do
// components/useMenuToggle.ts

import { useContext } from 'react'

import { type MenuContextValue, MenuContext } from './MenuContext'

/**
 * For a menu's trigger: any component can call it, so the trigger can be swapped without
 * touching `Menu`.
 *
 * @throws When used outside a `Menu`.
 */
export const useMenuToggle = (): MenuContextValue => {
	const menu = useContext(MenuContext)

	if (menu === null) {
		throw new Error('useMenuToggle must be used inside a Menu')
	}

	return menu
}
```

```tsx
// ✅ Do
// features/toolbar/ActionsMenu.tsx: the caller composes, and the trigger is its own component.

import type { FC } from 'react'

import { Menu } from '@/components/Menu'
import { MenuContent } from '@/components/MenuContent'
import { useMenuToggle } from '@/components/useMenuToggle'

/** The button that opens the actions menu. */
const ActionsTrigger: FC = () => {
	const { isOpen, toggle } = useMenuToggle()

	return (
		<button type="button" aria-expanded={isOpen} onClick={toggle}>
			Actions
		</button>
	)
}

/** The toolbar's actions menu. */
export const ActionsMenu: FC = () => (
	<Menu>
		<ActionsTrigger />
		<MenuContent>
			<li>Rename</li>
			<li>Delete</li>
		</MenuContent>
	</Menu>
)
```

#### Layers, Settings and Controlled State

A family of components (a dropdown, a menu, a select) is easier to change when it is built in layers, where each layer uses only the one below it.

1. **Plumbing.** A root that holds the state, the parts that read it (an anchor, positioned content with no look), and one settings component. It has no opinions: no look, no defaults a caller can't change.
2. **Opinionated parts.** A `Menu` is the dropdown root with the menu's defaults, semantics and look put on top. It lets a caller narrow or bypass what it permits, and nothing else.
3. **Roll-ups.** A finished component for a use that repeats, such as a `Select` or a launch menu, built from the parts below.

Build upward and never reach down. There is one root for the domain: a `Menu` is the `Dropdown` with menu settings, not a second root that copies its logic.

- **One settings component configures the plumbing.** `DropdownSettings` takes placement, width and scrolling, and a part reads them through a hook. Nest one inside another to change some: a setting left out is inherited, one given replaces it. A prop on a part beats the nearest setting, and a setting beats the part's default. A layer above wraps it and offers only what it permits, as `MenuSettings` does, which leaves out what a menu fixes. Don't give every setting its own child component, and don't pass a configuration object down as a prop.
- **State crosses a boundary as a value and a change callback.** A root takes `open`, `defaultOpen` and `onOpenChange`, as an `<input>` takes `value`, `defaultValue` and `onChange`. Leave `open` out and the root holds its own state (uncontrolled); pass it and the owner holds it (controlled), and answers `onOpenChange` by changing `open`. Keep to one mode for a component's life. A controlled root only asks: it opens when the owner says so, and takes no slot or measurement before then. Build the mode on one hook that takes plain values, and that decides the mode at the first render.
- **Support both modes through the plumbing and the opinionated parts.** A roll-up that forms opinions about its own state may be uncontrolled only, as a `Select` that closes itself on a choice. It still calls `onOpenChange`, and it is built on the controlled plumbing.
- **Never pass a handle object as a prop.** A `dropdown={{ isOpen, open, close, anchorRef, ... }}` prop makes every part depend on one large type and makes the caller build it. A part reads what it needs through a hook (`useDropdownHandle`) from the root around it. When something outside needs to open or close a dropdown in reaction to something else (a layout shift, a timer), do it from an event callback, or from a small child inside the root that reads the hook. Don't set state in an effect for it.
- **A trigger is a part that is the button.** `MenuTriggerButton` reads the handle, toggles on a press, tells assistive tech whether the menu is open and draws the button. A caller that needs a different look builds a trigger from the same hook. Don't spread a bundle of props (`triggerProps`) on a button the caller writes, and don't put a pressable inside another one: the inner one takes the press, and the outer one never sees it.
- **A part's `style` merges over its default look.** Name only what differs, such as a smaller `borderRadius`. A prop that replaces the whole look hides the defaults (the border, the shadow, the colors) and makes every caller restate them. A second named style prop for an inner region (`itemsStyle`) is fine. When you change a prop from replacing to merging, compare what each caller drew before and after: a caller that relied on the replacement now draws the default underneath.
- **A part that teleports its content provides again what the content needs.** Content drawn into a window layer doesn't see the context of the place it was mounted. The part that teleports it provides the dropdown's handle and settings again inside the layer, so a row in the panel reads them as it would anywhere else.

```ts
// ✅ Do
// hooks/useControllableState.ts

import { useCallback, useState } from 'react'

/** What `useControllableState` takes. */
export type ControllableStateOptions<T> = {
	/** The owner's value (controlled), or `undefined` for state the hook holds (uncontrolled). Which one is fixed at the first render. */
	readonly value: T | undefined
	/** The starting value when uncontrolled. */
	readonly defaultValue: T
	/** Called with every value the hook is asked to set, in both modes. */
	readonly onChange?: (next: T) => void
}

/**
 * State that its owner holds (controlled) or the hook holds (uncontrolled). Build a component's
 * `open`, `defaultOpen` and `onOpenChange` on it. The setter takes a plain value, so `T` can be
 * anything; in controlled mode it does not change what the hook returns.
 */
export const useControllableState = <T,>({
	value,
	defaultValue,
	onChange,
}: ControllableStateOptions<T>): readonly [T, (next: T) => void] => {
	const [inner, setInner] = useState<T>(defaultValue)
	const [isControlled] = useState(() => value !== undefined)
	const current = isControlled && value !== undefined ? value : inner
	const set = useCallback(
		(next: T) => {
			if (!isControlled) setInner(next)
			onChange?.(next)
		},
		[isControlled, onChange],
	)

	return [current, set]
}
```

```tsx
// ✅ Do
// features/toolbar/ActionsMenu.tsx: the caller composes, and changes where the menu opens by nesting settings.

import type { FC } from 'react'

import { Menu } from '@/components/Menu'
import { MenuContent } from '@/components/MenuContent'
import { MenuSettings } from '@/components/MenuSettings'
import { MenuToggle } from '@/components/MenuToggle'
import { MenuTriggerButton } from '@/components/MenuTriggerButton'

/** The toolbar's actions menu, opening to the right of its button. */
export const ActionsMenu: FC = () => (
	<Menu>
		<MenuToggle>
			<MenuTriggerButton text="Actions" chevron />
		</MenuToggle>
		<MenuSettings placement="right-end" width={240}>
			<MenuContent>
				<li>Rename</li>
				<li>Delete</li>
			</MenuContent>
		</MenuSettings>
	</Menu>
)
```

### State Placement

Put each piece of state in the narrowest place that every component using it can reach:

1. **State used by one component stays in that component**, or in a hook the component calls (see [Hooks](#hooks)).
2. **State shared by several components in one tree goes in a provider**: a context, a provider component that holds the state, and a `use<Thing>` hook that throws when it's used outside the provider. Split these into three files, following [Exports](#exports).
3. **State shared across separate React roots, windows or tabs lives in whatever outlives all of them**, such as the server, the native layer, or storage. Each root mirrors that state by subscribing to change events. Context can't cross roots.

A context holds values that change together. The recorder below keeps its state and its controls in one context, because every component that uses it also shows whether it's recording. As soon as one component uses only the controls, or one part of the state changes much more often than the rest, split the context (see [Contexts and Stores](#contexts-and-stores)).

Never keep mutable state in module scope for UI. A `let` or a `Map` at the top of a file outlives the component tree, survives unmounts, leaks between tests, and changes without React knowing, so nothing re-renders. There are two exceptions, and each lives in one file that is neither a component nor a hook:

- **A cache of fetched data**, with an explicit eviction rule. It's a data cache rather than UI state (see [Stable Promises](#stable-promises)).
- **A subscription to something outside React**, like the clock, the window or a socket, that components read with `useSyncExternalStore`. It needs a set of listeners, and it must start with the first subscriber and stop with the last (see [Values That Change on Their Own](#values-that-change-on-their-own)).

Don't:

```ts
// ❌ Don't
// features/recorder/recorderSession.ts (anti-pattern)

let isRecording = false // ❌ module state React can't see; use a provider

/** Starts a recording. */
export const startRecording = (): void => {
	isRecording = true
}

/** Stops the recording. */
export const stopRecording = (): void => {
	isRecording = false
}

/** Says whether a recording is running. */
export const getIsRecording = (): boolean => {
	return isRecording
}
```

Problems with this version:

- React doesn't know when `isRecording` changes, so components that read it don't re-render.
- The value outlives the component tree. It survives unmounting and hot reloads, and leaks from one test into the next.
- A file of related functions breaks the one-export-per-file rule. It's a sign the state needs a provider.

Do:

```ts
// ✅ Do
// features/recorder/RecorderContext.ts

import { createContext } from 'react'

/** The recorder's state and controls, shared with everything inside `RecorderProvider`. */
export type RecorderContextValue = {
	/** Whether a recording is running right now. */
	readonly isRecording: boolean
	/** Starts a recording. Does nothing if one is already running. */
	readonly start: () => void
	/** Stops the running recording. Does nothing if there isn't one. */
	readonly stop: () => void
}

/** Carries the recorder to components. Read it with `useRecorder`, not directly. */
export const RecorderContext = createContext<RecorderContextValue | null>(null)
```

```tsx
// ✅ Do
// features/recorder/RecorderProvider.tsx

import { type FC, type ReactNode, useMemo, useState } from 'react'

import { RecorderContext } from './RecorderContext'

/** What a parent passes to `RecorderProvider`. */
export type RecorderProviderProps = {
	/** The part of the app that can use the recorder. */
	readonly children: ReactNode
}

/**
 * Holds the recorder's state for the components inside it.
 *
 * Place it once, above every component that calls `useRecorder`.
 */
export const RecorderProvider: FC<RecorderProviderProps> = ({ children }) => {
	const [isRecording, setIsRecording] = useState(false)

	const value = useMemo(
		() => ({
			isRecording,
			start: () => setIsRecording(true),
			stop: () => setIsRecording(false),
		}),
		[isRecording],
	)

	return <RecorderContext value={value}>{children}</RecorderContext>
}
```

```ts
// ✅ Do
// features/recorder/useRecorder.ts

import { use } from 'react'

import { RecorderContext, type RecorderContextValue } from './RecorderContext'

/** What `useRecorder` returns. */
export type UseRecorderResult = RecorderContextValue

/**
 * Gives a component the recorder's state and controls.
 *
 * @throws {@link Error} if the component isn't inside a `RecorderProvider`.
 */
export const useRecorder = (): UseRecorderResult => {
	const value = use(RecorderContext)

	if (value === null) {
		throw new Error('useRecorder must be used inside <RecorderProvider>')
	}

	return value
}
```

### Hooks

Hooks let us group stateful logic by domain and keep components focused on rendering. A component should call hooks and render their results. It shouldn't fetch, filter, or transform data itself.

Guidelines:

- Hook names start with `use` and describe the domain, e.g. `useDataList` and not `useData`.
- One exported hook per file, and the file name matches the hook name.
- Hooks return a typed object named after the hook with `Result` appended, e.g. `UseDataListResult`. A hook that returns a single primitive, like `useIsPast(): boolean`, returns it directly with no named type.
- Logic that is only meaningful together belongs in one hook. Split a hook when its parts can be used on their own, or when they change at different rates (see [Subscribe Where It's Drawn](#subscribe-where-its-drawn)).
- A component can hold a little state of its own: up to two state hooks (`useState` or `useReducer`) and one simple effect. Past that, move the logic into a `use<Domain>` hook.
- Never fetch data inside a component's `useEffect`. Read it with `use()`, or call a hook that owns the fetching.
- Hooks used only by one component live in that component's folder. A hook used more widely moves up only as far as it needs to: a hook shared within one area of the app stays in that area, and only general-purpose or app-wide hooks go in a top-level folder like `hooks/` (see [Layout Additions for React](#layout-additions-for-react)).

Loading and error states:

- **Default:** for data that's only displayed, read it with `use()` and let `<Suspense>` and an error boundary handle the loading and error states. In that case, don't track `isLoading` or `error` in the component or hook. The example below follows this default.
- **Exception:** when a read is mixed with edits to the same data, polled on an interval, or comes from a synchronous source, a `use<Domain>` hook that owns its own loading and error state is fine. Model that state as a discriminated union (see [Discriminated Unions](#discriminated-unions)), not as separate `isLoading` and `error` flags.
- Promises passed to `use()` must be stable across renders. Create them in a cache or a parent, never inline during render (see [Stable Promises](#stable-promises)).

Don't:

```tsx
// ❌ Don't
// DataList.tsx (anti-pattern)

import { type FC, useEffect, useState } from 'react'

import { fetchListItems } from '@/api/fetchListItems'

/** What a parent passes to `DataList`. */
export type DataListProps = {
	/** ID of the list to show. */
	readonly listId: string
}

/**
 * Shows a list of items that the user can search and sort.
 *
 * Handles its own loading and error states.
 */
export const DataList: FC<DataListProps> = ({ listId }) => {
	const [items, setItems] = useState<any[]>([]) // ❌ `any`
	const [loading, setLoading] = useState(true) // ❌ loading and errors by hand; use `use()` and `<Suspense>`
	const [err, setErr] = useState<any>(null)
	const [q, setQ] = useState('') // ❌ a name that hides what it holds
	const [asc, setAsc] = useState(true)

	// ❌ no cleanup: a slow response can overwrite a newer one
	useEffect(() => {
		setLoading(true)
		fetchListItems(listId)
			.then((res) => {
				setItems(res)
				setLoading(false)
			})
			.catch((e) => {
				setErr(e)
				setLoading(false)
			})
	}, [listId])

	if (loading) return <p>Loading…</p>
	if (err) return <p>Error: {err.message}</p>

	// ❌ sorts state in place, and again on every keystroke
	const sorted = items.sort((a, b) =>
		asc ? a.label.localeCompare(b.label) : b.label.localeCompare(a.label),
	)

	return (
		<section>
			<input value={q} onChange={(e) => setQ(e.target.value)} placeholder="Search" />
			<button onClick={() => setAsc(!asc)}>Sort {asc ? 'A–Z' : 'Z–A'}</button>
			<ul>
				{sorted
					.filter((i) => i.label.toLowerCase().includes(q.trim().toLowerCase()))
					.map((i) => (
						<li key={i.id}>{i.label}</li>
					))}
			</ul>
		</section>
	)
}
```

Problems with this version:

- Fetching, filtering, sorting, and rendering are tangled together in one component, so none of them can be reused or tested on their own.
- Loading and error states are managed by hand with `useState` and `useEffect` instead of `use()`, `<Suspense>`, and an error boundary.
- The effect has no cleanup. If `listId` changes quickly, a slow earlier response can overwrite a newer one.
- `items.sort()` mutates state directly, and the sort runs again on every keystroke.
- `any` types and short names like `q` and `err` hide what the state represents.

Do:

- features/lists/DataList
  + DataList.tsx
  + DataListContent.tsx
  + getListItems.ts
  + useDataList.ts
  - index.ts

`ListItem` is the generated type from [Data Boundaries](#data-boundaries), and `fetchListItems` is the guarded fetch from the same section.

```ts
// ✅ Do
// features/lists/DataList/getListItems.ts

import { fetchListItems } from '@/api/fetchListItems'
import type { ListItem } from '@/api/generated/ListItem'

const maxCachedLists = 20

const cache = new Map<string, Promise<readonly ListItem[]>>()

/**
 * Returns the promise for a list's items, and starts loading them on first use.
 *
 * The same list always gets the same promise, so the result is safe to pass to `use()`.
 * Keeps up to 20 lists, then drops the oldest.
 */
export const getListItems = (listId: string): Promise<readonly ListItem[]> => {
	const cached = cache.get(listId)

	if (cached) {
		return cached
	}

	const promise = fetchListItems(listId)
	promise.catch(() => cache.delete(listId))
	cache.set(listId, promise)

	if (cache.size > maxCachedLists) {
		const oldestListId = cache.keys().next().value

		if (oldestListId !== undefined) {
			cache.delete(oldestListId)
		}
	}

	return promise
}
```

```ts
// ✅ Do
// features/lists/DataList/useDataList.ts

import { use, useMemo, useState } from 'react'

import type { ListItem } from '@/api/generated/ListItem'

import { getListItems } from './getListItems'

type SortDirection = 'asc' | 'desc'

/** What `useDataList` returns. */
export type UseDataListResult = {
	/** The list's items after searching and sorting. */
	readonly visibleItems: readonly ListItem[]
	/** The current search text. */
	readonly query: string
	/** Replaces the search text. */
	readonly setQuery: (query: string) => void
	/** The order the items are sorted in, by label. */
	readonly sortDirection: SortDirection
	/** Switches between ascending and descending order. */
	readonly toggleSortDirection: () => void
}

/**
 * Loads a list's items and lets the user search and sort them.
 *
 * Suspends while the items load, so call it under `<Suspense>` and an error boundary.
 *
 * @param listId - ID of the list to load.
 */
export const useDataList = (listId: string): UseDataListResult => {
	const items = use(getListItems(listId))
	const [query, setQuery] = useState('')
	const [sortDirection, setSortDirection] = useState<SortDirection>('asc')

	const visibleItems = useMemo(() => {
		const normalizedQuery = query.trim().toLowerCase()

		return items
			.filter((item) => item.label.toLowerCase().includes(normalizedQuery))
			.toSorted((a, b) =>
				sortDirection === 'asc'
					? a.label.localeCompare(b.label)
					: b.label.localeCompare(a.label),
			)
	}, [items, query, sortDirection])

	const toggleSortDirection = () => {
		setSortDirection((previous) => (previous === 'asc' ? 'desc' : 'asc'))
	}

	return { visibleItems, query, setQuery, sortDirection, toggleSortDirection }
}
```

```tsx
// ✅ Do
// features/lists/DataList/DataListContent.tsx

import type { FC } from 'react'

import { useDataList } from './useDataList'

/** What a parent passes to `DataListContent`. */
export type DataListContentProps = {
	/** ID of the list to show. */
	readonly listId: string
}

/** Shows a loaded list with its search box and sort button. Used only by `DataList`. */
export const DataListContent: FC<DataListContentProps> = ({ listId }) => {
	const { visibleItems, query, setQuery, sortDirection, toggleSortDirection } = useDataList(listId)

	return (
		<section>
			<input
				type="search"
				aria-label="Search items"
				value={query}
				onChange={(event) => setQuery(event.target.value)}
				placeholder="Search"
			/>
			<button type="button" onClick={toggleSortDirection}>
				Sort {sortDirection === 'asc' ? 'A–Z' : 'Z–A'}
			</button>
			<ul>
				{visibleItems.map((item) => (
					<li key={item.id}>{item.label}</li>
				))}
			</ul>
		</section>
	)
}
```

```tsx
// ✅ Do
// features/lists/DataList/DataList.tsx

import { type FC, Suspense } from 'react'
import { ErrorBoundary } from 'react-error-boundary'

import { DataListContent } from './DataListContent'

/** What a parent passes to `DataList`. */
export type DataListProps = {
	/** ID of the list to show. */
	readonly listId: string
}

/**
 * Shows a list of items that the user can search and sort.
 *
 * Handles its own loading and error states.
 */
export const DataList: FC<DataListProps> = ({ listId }) => {
	return (
		<ErrorBoundary
			resetKeys={[listId]}
			fallbackRender={({ error }) => (
				<p role="alert">Couldn't load the list: {error.message}</p>
			)}
		>
			<Suspense fallback={<p>Loading…</p>}>
				<DataListContent listId={listId} />
			</Suspense>
		</ErrorBoundary>
	)
}
```

```ts
// ✅ Do
// features/lists/DataList/index.ts

export { DataList, type DataListProps } from './DataList'
```

#### Error Boundaries

React 19 still has no hook-based error boundary, so catching render errors needs a class component. Use the `react-error-boundary` package's `ErrorBoundary` rather than writing one per feature. If a custom boundary is needed, it is one of the cases where a class component is justified (see [Function Components](#function-components)). Keep it in its own file named after the class, and pass `resetKeys` so the boundary recovers when the inputs that caused the error change.

Error boundaries only catch errors thrown while rendering, which includes a rejected promise read with `use()`. They don't catch errors in event handlers, timers, or callbacks from native code or other libraries. Code in those places still needs `try`/`catch`, and has to put the error into state or report it some other way.

#### Stable Promises

`use()` suspends until a promise settles and expects the same promise on every render. A promise created inline during render is a new promise each time, which causes the component to suspend forever. Promises must come from a cache or be passed down from a parent.

In application code, prefer the project's data layer instead of hand-rolled caches: TanStack Query (`useSuspenseQuery`), the router's loaders, or React's `cache()` in Server Components. The module-level `Map` in `getListItems` keeps the example above self-contained. Any hand-rolled cache like it needs the same rules:

- **It lives in one data-access file.** This is one of the two places module-level mutable state is allowed (see [State Placement](#state-placement)).
- **It has an explicit eviction rule.** Otherwise it grows for the life of the app. `getListItems` caps the cache at 20 lists and drops the oldest. It also drops a rejected promise, so a retry can fetch again.
- **Entries are invalidated when their data changes.** After an edit, delete the affected key so the next read fetches fresh data.

When a new promise replaces one that's already showing, such as after a refresh or when `listId` changes, wrap the state update that causes it in `startTransition`. React then keeps showing the current content until the new data is ready, instead of flashing back to the `<Suspense>` fallback.

```tsx
const [listId, setListId] = useState(initialListId)

const selectList = (nextListId: string) => {
	startTransition(() => {
		setListId(nextListId)
	})
}
```

#### Memoization and the React Compiler

If the project uses the React Compiler, it memoizes values and callbacks automatically, so `useMemo` and `useCallback` can be left out. Without the compiler, memoize derived data that is expensive to compute, like the filtered and sorted list above. Only wrap a callback in `useCallback` when it is passed to a memoized child or used in a dependency array, which is why `toggleSortDirection` above is a plain function.

The compiler doesn't replace `memo()`. A list row, and any component that receives `...rest` props, still needs it (see [What the Compiler Doesn't Do](#what-the-compiler-doesnt-do)).

Memoization only removes a render where nothing changed. It does nothing for a value that changes too often, or that reaches components that don't draw it. [Rendering](#rendering) covers those.

### Rendering

A component should run when what it draws changes, and at no other time. Memoization, by hand or by the React Compiler, removes one kind of extra render: a parent re-renders and passes its child the same props again (see [Memoization and the React Compiler](#memoization-and-the-react-compiler)). It can't help when a value really changes, but changes too often, reaches components that don't draw it, or changes only its reference. Those renders come from where state lives and how it's passed around. This section covers them, and assumes memoization is already in place.

#### What Makes a Component Render

React runs a component function for one of four reasons:

1. **It mounted.** Nothing with the same position, `key` and component type was there before.
2. **Its parent gave it a new props object.** React compares the object, not what's in it, so a parent that renders `<Row label="A" />` a second time has changed its child's props. `memo()` swaps that check for a comparison of each prop. The React Compiler avoids the check by handing back the very same element when nothing the element reads has changed.
3. **It scheduled an update.** It set state, a store it subscribes to changed, or a transition it started changed its pending flag.
4. **A context it read has a new value.** This reaches the component through any number of memoized parents.

Ask five questions about any value that changes. Each "yes" is a render that can be removed:

| Question | Covered in |
| --- | --- |
| Does it change more often than what's drawn from it? | [State Holds What Is Drawn](#state-holds-what-is-drawn), [Values That Change on Their Own](#values-that-change-on-their-own) |
| Does a component that doesn't draw it subscribe to it? | [Subscribe Where It's Drawn](#subscribe-where-its-drawn), [Contexts and Stores](#contexts-and-stores), [List Rows](#list-rows) |
| Does it pass through components that don't draw it? | [Subscribe Where It's Drawn](#subscribe-where-its-drawn) |
| Did its reference change while its content stayed the same? | [State Updates](#state-updates), [List Rows](#list-rows) |
| Did one change take more than one render? | [State Updates](#state-updates) |

A remount costs more than any re-render. The component's state is lost, all its effects run again, and its DOM is rebuilt. [Tree Shape](#tree-shape) covers what causes one.

#### State Holds What Is Drawn

- **State holds a value at the resolution it's drawn.** If a header gets a shadow once the page has scrolled, the state is `isScrolled`, not `scrollY`. If a clock shows hours and minutes, its state changes once a minute, not once a second.
- **A value that's never drawn isn't state.** Something only read in an event handler or an effect, like the last pointer position, a timer ID, or whether an event was already reported, goes in a ref. Setting state renders the component even when nothing on screen depends on it.
- **An effect that follows a continuous input doesn't go through state.** Hover styles, scroll-linked effects, dragging and animation belong in CSS, or in a ref with a direct write to the element. On React Native, use an animated value (see [Platform Notes: React Native](#platform-notes-react-native)).
- **Never read the clock or a random number while rendering.** `Date.now()`, `new Date()` and `Math.random()` give a different answer on every call, and the React Compiler caches the first answer for good. Read the time through a subscription (see [Values That Change on Their Own](#values-that-change-on-their-own)), or inside an event handler at the moment it's needed.

Don't:

```tsx
// ❌ Don't
// features/layout/SplitHandle.tsx (anti-pattern)

import { type FC, type PointerEvent, useState } from 'react'

/** What a parent passes to `SplitHandle`. */
export type SplitHandleProps = {
	/** Called once when a drag ends, with how far the handle moved to the right, in pixels. */
	readonly onResize: (deltaX: number) => void
}

/** A bar the user drags sideways to resize the panel next to it. */
export const SplitHandle: FC<SplitHandleProps> = ({ onResize }) => {
	const [startX, setStartX] = useState<number | null>(null) // ❌ never drawn; use a ref
	const [currentX, setCurrentX] = useState(0) // ❌ renders on every pointer move

	const startDrag = (event: PointerEvent<HTMLDivElement>) => {
		setStartX(event.clientX)
	}

	const trackDrag = (event: PointerEvent<HTMLDivElement>) => {
		setCurrentX(event.clientX)
	}

	const endDrag = () => {
		if (startX !== null) {
			onResize(currentX - startX)
			setStartX(null)
		}
	}

	return (
		<div
			role="separator"
			aria-orientation="vertical"
			onPointerDown={startDrag}
			onPointerMove={trackDrag}
			onPointerUp={endDrag}
		/>
	)
}
```

Problems with this version:

- `startX` and `currentX` are never drawn. They're only read when the drag ends, so they belong in a ref.
- `currentX` is set on every pointer move, so the component re-renders many times a second while the pointer is over it, to draw the same `div`.

Do:

```tsx
// ✅ Do
// features/layout/SplitHandle.tsx

import { type FC, type PointerEvent, useRef } from 'react'

/** What a parent passes to `SplitHandle`. */
export type SplitHandleProps = {
	/** Called once when a drag ends, with how far the handle moved to the right, in pixels. */
	readonly onResize: (deltaX: number) => void
}

/** A bar the user drags sideways to resize the panel next to it. */
export const SplitHandle: FC<SplitHandleProps> = ({ onResize }) => {
	const startXRef = useRef<number | null>(null)

	const startDrag = (event: PointerEvent<HTMLDivElement>) => {
		startXRef.current = event.clientX
	}

	const endDrag = (event: PointerEvent<HTMLDivElement>) => {
		if (startXRef.current !== null) {
			onResize(event.clientX - startXRef.current)
			startXRef.current = null
		}
	}

	return <div role="separator" aria-orientation="vertical" onPointerDown={startDrag} onPointerUp={endDrag} />
}
```

#### Values That Change on Their Own

The time, the scroll position, the pointer, the window's size, a socket and an upload's progress all change without the user doing anything in the component. For values like these:

- **Read the value with `useSyncExternalStore`, and make the snapshot return exactly what the component draws.** React calls the snapshot function every time the source reports a change, and renders the component only when the result differs from the last one. A snapshot that returns `Date.now() >= deadline` renders its component once, when the deadline passes.
- **Use one shared subscription for each source.** A hook that pairs `useState` with its own `setInterval` or event listener gives every component that calls it a separate timer and a separate render. Put the subscription in one file, shared by every caller.
- **A snapshot returns a primitive, or a value the source already holds.** A snapshot that builds a new object or array never equals the one before it, and React re-renders in a loop until it throws. To read two fields, call the hook twice.
- **An event handler that needs the current value reads it when it runs.** It doesn't subscribe.

The file that owns a subscription keeps a set of listeners in module scope, and often a timer. That is one of the two exceptions to the rule against module-level state (see [State Placement](#state-placement)), on these conditions:

- One file owns the subscription, and that file is neither a component nor a hook.
- It starts with the first subscriber and stops with the last, so nothing outlives the components that use it.
- It keeps no copy of the value when the source can be asked for it, as the clock and the window can. A source that can't be asked, like a socket, may keep its latest message, and drops it when the last subscriber leaves.

Don't:

```ts
// ❌ Don't
// hooks/useNow.ts (anti-pattern)

import { useEffect, useState } from 'react'

/** Gives the current time as an ISO 8601 string, updated every second. */
export const useNow = (): string => {
	const [now, setNow] = useState(() => new Date().toISOString())

	useEffect(() => {
		const timer = setInterval(() => { // ❌ a timer and a render for every caller
			setNow(new Date().toISOString())
		}, 1000)

		return () => {
			clearInterval(timer)
		}
	}, [])

	return now
}
```

```tsx
// ❌ Don't
// features/tasks/TaskList/TaskList.tsx (anti-pattern)

import type { FC } from 'react'

import type { Task } from '@/features/tasks/Task'
import { useNow } from '@/hooks/useNow'

import { TaskRow } from './TaskRow'

/** What a parent passes to `TaskList`. */
export type TaskListProps = {
	/** The tasks to show, in order. */
	readonly tasks: readonly Task[]
}

/** Shows the user's tasks, and marks the overdue ones. */
export const TaskList: FC<TaskListProps> = ({ tasks }) => {
	const now = useNow() // ❌ draws nothing from it, and renders every row every second

	return (
		<ul>
			{tasks.map((task) => (
				<TaskRow key={task.id} task={task} now={now} />
			))}
		</ul>
	)
}
```

Problems with this version:

- `now` changes every second, but a row only looks different at the moment its task becomes overdue. With 20 tasks, the rows render 1,200 times a minute to draw the same thing. In the version above, one `DueBadge` renders once.
- `TaskList` draws nothing from `now`. It holds the value only to pass it down, so it re-renders every second too.
- Each component that calls `useNow` gets its own timer and its own render. Moving the call into each row would stop `TaskList` re-rendering, and start 20 timers.

Do:

```ts
// ✅ Do
// shared/subscribeToClock.ts

const listeners = new Set<() => void>()

let timer: ReturnType<typeof setInterval> | undefined

/**
 * Calls a function once a second, until the returned function is called.
 *
 * Every subscriber shares one timer. It starts with the first subscriber and stops with the last.
 * Pass this to `useSyncExternalStore`. Components call a hook like `useIsPast`, not this.
 *
 * @returns A function that ends the subscription.
 */
export const subscribeToClock = (onTick: () => void): (() => void) => {
	listeners.add(onTick)

	timer ??= setInterval(() => {
		for (const listener of listeners) {
			listener()
		}
	}, 1000)

	return () => {
		listeners.delete(onTick)

		if (listeners.size === 0) {
			clearInterval(timer)
			timer = undefined
		}
	}
}
```

```ts
// ✅ Do
// hooks/useIsPast.ts

import { useSyncExternalStore } from 'react'

import { subscribeToClock } from '@/shared/subscribeToClock'

/**
 * Says whether a moment has passed, and re-renders the component once, when it does.
 *
 * On the server the answer is always `false`.
 *
 * @param isoTime - The moment to wait for, as an ISO 8601 string.
 */
export const useIsPast = (isoTime: string): boolean => {
	return useSyncExternalStore(
		subscribeToClock,
		() => Date.now() >= Date.parse(isoTime),
		() => false,
	)
}
```

```tsx
// ✅ Do
// features/tasks/TaskList/DueBadge.tsx

import type { FC } from 'react'

import { useIsPast } from '@/hooks/useIsPast'

/** What a parent passes to `DueBadge`. */
export type DueBadgeProps = {
	/** When the task is due, as an ISO 8601 string. */
	readonly dueAt: string
}

/** Shows "Overdue" once a task's due time has passed. */
export const DueBadge: FC<DueBadgeProps> = ({ dueAt }) => {
	const isOverdue = useIsPast(dueAt)

	return isOverdue ? <span>Overdue</span> : null
}
```

A clock that shows hours and minutes uses the same subscription, with a snapshot rounded down to the minute. Its component then renders once a minute.

#### Subscribe Where It's Drawn

- **The component that draws a changing value is the one that subscribes to it.** It calls the hook, reads the context or reads the store itself (see [Decomposition](#decomposition)). Don't hold the value in an ancestor and pass it down. Every component it passes through re-renders with it.
- **Building `children` in the component that holds the state doesn't avoid this.** In `<Layout><Panel><Badge count={count} /></Panel></Layout>`, a new `count` makes a new `Badge` element, which makes a new `Panel` element, which makes a new `Layout` element, and all three components run. Composition helps in the other direction: a component that holds state and receives `children` doesn't re-render them.
- **State lives in the lowest component that draws it.** The text being typed into a message box belongs to the message box, not to the screen around it. When the text is only needed on submit, leave the input uncontrolled and read it in the form's action.
- **A hook returns values that change together.** A component that calls a hook re-renders for every piece of state inside that hook, including state behind the fields it never reads. When one value changes on a different schedule from the rest, give it its own hook.
- **Pass a child the fields it draws, not the object that holds them.** Write `<Avatar avatarUrl={user.avatarUrl} />`, not `<Avatar user={user} />`, when `user` has other fields that change.
- **Don't forward `...rest` to a component that isn't wrapped in `memo()`.** The rest object is new on every render, so the child re-renders every time, with or without the compiler. Name the props you forward, or wrap the child.
- **Take primitives out of a library hook's result before passing anything down.** Some hooks build a new object on every call. Pass `params.get('q')`, not `params`.
- **Read a context in a component that's on screen.** A component that reads a context and then returns `null` still re-renders when the context changes. Move the read into a child that's only rendered when there's something to show.
- **Call `useTransition` and `useFormStatus` in the control that shows the pending state.** Each one re-renders the component that calls it when the pending state starts and again when it ends. In a button, that's the button. In a screen, it's the screen.

Don't:

```tsx
// ❌ Don't
// features/chat/ChatScreen/ChatScreen.tsx (anti-pattern)

import { type FC, useState } from 'react'

import { useChat } from '@/features/chat/useChat'

import { MessageComposer } from './MessageComposer'
import { MessageList } from './MessageList'

/** The chat screen: the conversation so far, and a box to write the next message. */
export const ChatScreen: FC = () => {
	const { sendMessage } = useChat() // ❌ called only to pass down
	const [draft, setDraft] = useState('') // ❌ never drawn here; renders the screen on every keystroke

	return (
		<main>
			<MessageList />
			<MessageComposer draft={draft} onDraftChange={setDraft} onSend={() => sendMessage(draft)} />
		</main>
	)
}
```

Problems with this version:

- `ChatScreen` re-renders on every keystroke, and it draws nothing from `draft`.
- `onSend` reads `draft`, so it's a new function on every keystroke. Anything it's passed to re-renders with it.
- `ChatScreen` calls `useChat` only to hand `sendMessage` to its child.

Do:

```tsx
// ✅ Do
// features/chat/ChatScreen/ChatScreen.tsx

import type { FC } from 'react'

import { MessageComposer } from './MessageComposer'
import { MessageList } from './MessageList'

/** The chat screen: the conversation so far, and a box to write the next message. */
export const ChatScreen: FC = () => {
	return (
		<main>
			<MessageList />
			<MessageComposer />
		</main>
	)
}
```

```tsx
// ✅ Do
// features/chat/ChatScreen/MessageComposer.tsx

import { type FC, type FormEvent, useState } from 'react'

import { useChat } from '@/features/chat/useChat'

/** A box to write a message in, and a button to send it. Used only by `ChatScreen`. */
export const MessageComposer: FC = () => {
	const { sendMessage } = useChat()
	const [draft, setDraft] = useState('')

	const submit = (event: FormEvent<HTMLFormElement>) => {
		event.preventDefault()
		sendMessage(draft)
		setDraft('')
	}

	return (
		<form onSubmit={submit}>
			<input
				aria-label="Message"
				value={draft}
				onChange={(event) => setDraft(event.target.value)}
			/>
			<button type="submit">Send</button>
		</form>
	)
}
```

#### Contexts and Stores

A context has no way to select part of its value. When the value changes, every component that reads the context re-renders, whichever field it uses, and whether or not its parents are memoized.

- **A context holds values that change together.** Put state that changes at different rates in separate contexts, each with its own `use<Thing>` hook.
- **Put the actions in their own context as soon as one component uses only the actions.** Functions that are created once never change, so a component that reads only the actions context never re-renders because of it.
- **A value that changes many times a second doesn't go in a context.** Put it behind a subscription, where each component's snapshot picks what it draws (see [Values That Change on Their Own](#values-that-change-on-their-own)).
- **Subscribe to a store with a selector that returns one primitive, or one object the store already holds.** Never subscribe to the store's whole state, and never build a new object in a selector.

Don't:

```tsx
// ❌ Don't
// features/cart/CartProvider.tsx (anti-pattern)

import { type FC, type ReactNode, useMemo, useState } from 'react'

import { CartContext } from './CartContext'

/** What a parent passes to `CartProvider`. */
export type CartProviderProps = {
	/** The part of the app that can use the cart. */
	readonly children: ReactNode
}

/** Holds the cart for the components inside it. */
export const CartProvider: FC<CartProviderProps> = ({ children }) => {
	const [productIds, setProductIds] = useState<readonly string[]>([])

	// ❌ one value rebuilt on every change, so every reader renders
	const value = useMemo(
		() => ({
			productIds,
			addProduct: (productId: string) => {
				setProductIds([...productIds, productId]) // ❌ reads the closure; use an updater
			},
			clear: () => {
				setProductIds([]) // ❌ a new array even when the cart is empty
			},
		}),
		[productIds],
	)

	return <CartContext value={value}>{children}</CartContext>
}
```

```tsx
// ❌ Don't
// features/cart/AddToCartButton.tsx (anti-pattern)

import type { FC } from 'react'

import { useCart } from './useCart'

/** What a parent passes to `AddToCartButton`. */
export type AddToCartButtonProps = {
	/** ID of the product the button adds. */
	readonly productId: string
}

/** Adds one of a product to the cart. */
export const AddToCartButton: FC<AddToCartButtonProps> = ({ productId }) => {
	const { addProduct } = useCart() // ❌ renders whenever the cart changes

	return (
		<button type="button" onClick={() => addProduct(productId)}>
			Add to cart
		</button>
	)
}
```

Problems with this version:

- `AddToCartButton` only calls `addProduct`, but it reads a context whose value is rebuilt whenever `productIds` changes. Adding one product re-renders every add button on the page.
- Wrapping the button in `memo()` wouldn't help. A context change reaches a component through memoized parents.
- `addProduct` reads `productIds` from the closure, so it has to be rebuilt after every change. An updater that takes the previous state never needs rebuilding (see [State Updates](#state-updates)).
- `clear` sets a new empty array even when the cart is already empty, which re-renders every component that reads the context for no change.

Do:

```ts
// ✅ Do
// features/cart/CartActionsContext.ts

import { createContext } from 'react'

/** The cart's controls. They stay the same for the life of `CartProvider`. */
export type CartActions = {
	/** Adds one of a product to the cart. */
	readonly addProduct: (productId: string) => void
	/** Empties the cart. */
	readonly clear: () => void
}

/** Carries the cart's controls to components. Read it with `useCartActions`, not directly. */
export const CartActionsContext = createContext<CartActions | null>(null)
```

```tsx
// ✅ Do
// features/cart/CartProvider.tsx

import { type FC, type ReactNode, useMemo, useState } from 'react'

import { CartActionsContext } from './CartActionsContext'
import { CartProductIdsContext } from './CartProductIdsContext'

/** What a parent passes to `CartProvider`. */
export type CartProviderProps = {
	/** The part of the app that can use the cart. */
	readonly children: ReactNode
}

/**
 * Holds the cart for the components inside it.
 *
 * The contents and the controls are in separate contexts, so a component that only adds to the
 * cart doesn't re-render when the contents change.
 */
export const CartProvider: FC<CartProviderProps> = ({ children }) => {
	const [productIds, setProductIds] = useState<readonly string[]>([])

	const actions = useMemo(
		() => ({
			addProduct: (productId: string) => {
				setProductIds((previous) => [...previous, productId])
			},
			clear: () => {
				setProductIds((previous) => (previous.length === 0 ? previous : []))
			},
		}),
		[],
	)

	return (
		<CartActionsContext value={actions}>
			<CartProductIdsContext value={productIds}>{children}</CartProductIdsContext>
		</CartActionsContext>
	)
}
```

```tsx
// ✅ Do
// features/cart/AddToCartButton.tsx

import type { FC } from 'react'

import { useCartActions } from './useCartActions'

/** What a parent passes to `AddToCartButton`. */
export type AddToCartButtonProps = {
	/** ID of the product the button adds. */
	readonly productId: string
}

/** Adds one of a product to the cart. */
export const AddToCartButton: FC<AddToCartButtonProps> = ({ productId }) => {
	const { addProduct } = useCartActions()

	return (
		<button type="button" onClick={() => addProduct(productId)}>
			Add to cart
		</button>
	)
}
```

`CartProductIdsContext`, `useCartActions` and `useCartProductIds` follow the shape of `RecorderContext` and `useRecorder` in [State Placement](#state-placement).

#### List Rows

- **A row is its own component, wrapped in `memo()`, with or without the React Compiler.** The compiler caches a whole `items.map(...)` as one value. When anything the callback reads changes, every element in the list is rebuilt, and every row gets a new props object. Only `memo()` then compares each row's props and skips the rows where nothing changed.
- **A row's props are its item, primitives, and functions that are the same for every row.**
- **Never hand every row a value that belongs to the whole list**, like `selectedId`, `hoveredId` or the items array. Give each row its own answer, such as `isSelected={item.id === selectedId}`, so only the rows whose answer changed re-render. When the list itself has no use for the value, each row can subscribe to its own answer instead (see [Values That Change on Their Own](#values-that-change-on-their-own)).
- **Don't create a function or an object for each row inside `map`.** `onSelect={() => select(item.id)}` is a new function for every row on every render. Pass one function to all rows, and let each row call it with its own ID.
- **A key is a stable ID.** Never the index, for a list that can be reordered or added to. Never a string built from data that changes, because each change remounts the row.
- **When one item changes, the other items keep their references** (see [State Updates](#state-updates)).

Write a memoized component as an arrow function passed to `memo()`, typed with `FC` like any other component. `memo()` hides the arrow function's name from React's developer tools and from error stacks, so set `displayName` on the line after.

Don't:

```tsx
// ❌ Don't
// features/tasks/TaskList/TaskList.tsx (anti-pattern)

import { type FC, useState } from 'react'

import type { Task } from '@/features/tasks/Task'

import { TaskRow } from './TaskRow'
import { useTaskList } from './useTaskList'

/** What a parent passes to `TaskList`. */
export type TaskListProps = {
	/** The tasks to start with. Later changes to this value are ignored. */
	readonly initialTasks: readonly Task[]
}

/** Shows the user's tasks. The user can check tasks off and select one of them. */
export const TaskList: FC<TaskListProps> = ({ initialTasks }) => {
	const { tasks, remainingCount, toggleTask } = useTaskList(initialTasks)
	const [selectedTaskId, setSelectedTaskId] = useState<string | null>(null)

	return (
		<section>
			<p>{remainingCount} left</p>
			<ul>
				{tasks.map((task, index) => (
					<TaskRow
						key={index} // ❌ an index key gives rows each other's props after an insert
						task={task}
						selectedTaskId={selectedTaskId} // ❌ every row renders on each selection; pass `isSelected`
						// ❌ new functions for every row on every render, so `memo()` never skips one
						onSelect={() => setSelectedTaskId(task.id)}
						onToggle={() => toggleTask(task.id)}
					/>
				))}
			</ul>
		</section>
	)
}
```

Problems with this version:

- Every row receives `selectedTaskId`, so selecting a task re-renders every row. Only two of them look different afterwards.
- `onSelect` and `onToggle` are new functions for every row on every render, so `memo()` on `TaskRow` can never skip a row.
- The key is the index. Adding a task at the top gives every row the props of the row above it, and any state inside a row stays with its position instead of its task.

Do:

```tsx
// ✅ Do
// features/tasks/TaskList/TaskList.tsx

import { type FC, useState } from 'react'

import type { Task } from '@/features/tasks/Task'

import { TaskRow } from './TaskRow'
import { useTaskList } from './useTaskList'

/** What a parent passes to `TaskList`. */
export type TaskListProps = {
	/** The tasks to start with. Later changes to this value are ignored. */
	readonly initialTasks: readonly Task[]
}

/** Shows the user's tasks. The user can check tasks off and select one of them. */
export const TaskList: FC<TaskListProps> = ({ initialTasks }) => {
	const { tasks, remainingCount, toggleTask } = useTaskList(initialTasks)
	const [selectedTaskId, setSelectedTaskId] = useState<string | null>(null)

	return (
		<section>
			<p>{remainingCount} left</p>
			<ul>
				{tasks.map((task) => (
					<TaskRow
						key={task.id}
						task={task}
						isSelected={task.id === selectedTaskId}
						onSelect={setSelectedTaskId}
						onToggle={toggleTask}
					/>
				))}
			</ul>
		</section>
	)
}
```

```tsx
// ✅ Do
// features/tasks/TaskList/TaskRow.tsx

import { type FC, memo } from 'react'

import type { Task } from '@/features/tasks/Task'

import { DueBadge } from './DueBadge'

/** What `TaskList` passes to each `TaskRow`. */
export type TaskRowProps = {
	/** The task to show. */
	readonly task: Task
	/** Whether this is the selected task. */
	readonly isSelected: boolean
	/** Called with the task's ID when the user selects it. Must be the same function for every row. */
	readonly onSelect: (taskId: string) => void
	/** Called with the task's ID when the user checks or unchecks it. Must be the same function for every row. */
	readonly onToggle: (taskId: string) => void
}

/**
 * Shows one task. Used only by `TaskList`.
 *
 * Re-renders only when its own props change, not whenever the list does.
 */
export const TaskRow: FC<TaskRowProps> = memo(({ task, isSelected, onSelect, onToggle }) => {
	return (
		<li>
			<input
				type="checkbox"
				aria-label={`Done: ${task.title}`}
				checked={task.isDone}
				onChange={() => onToggle(task.id)}
			/>
			<button type="button" aria-pressed={isSelected} onClick={() => onSelect(task.id)}>
				{task.title}
			</button>
			<DueBadge dueAt={task.dueAt} />
		</li>
	)
})

TaskRow.displayName = 'TaskRow'
```

`useTaskList` is the hook in [State Updates](#state-updates), and `DueBadge` is the component in [Values That Change on Their Own](#values-that-change-on-their-own).

#### State Updates

- **Compute what can be computed while rendering.** Never set state in an effect to mirror props or other state. Every effect that sets state adds a whole extra render, and a chain of them adds one for each link.
- **Update from the previous state: `setTasks((previous) => ...)`.** A function that reads `tasks` from the closure has to be rebuilt whenever `tasks` changes, and every memoized child it's passed to re-renders with it. An updater that takes the previous state never needs rebuilding.
- **Return the previous state when nothing changed.** React skips the render when an updater returns the reference it was given. When a refetch or a poll brings back the same data, compare it with what's there and keep the old object.
- **When one item in a collection changes, keep the references of the others**: `previous.map((task) => (task.id === taskId ? { ...task, isDone: true } : task))`. A new object for every item re-renders every row.
- **One user action is one render.** React batches the updates made in one task. Updates on either side of an `await` are in different tasks, and each one renders. Collect the results and set state once, unless showing them as they arrive is the point. Keep values that always change together in one state value.
- **Check before dispatching from a frequent source.** A component re-runs on every `useReducer` dispatch, even when the reducer returns the state it was given.

Don't:

```ts
// ❌ Don't
// features/tasks/TaskList/useTaskList.ts (anti-pattern)

import { useCallback, useEffect, useState } from 'react'

import type { Task } from '@/features/tasks/Task'

/** What `useTaskList` returns. */
export type UseTaskListResult = {
	/** The tasks, in the order they're shown. */
	readonly tasks: readonly Task[]
	/** How many tasks aren't done yet. */
	readonly remainingCount: number
	/** Checks or unchecks one task. */
	readonly toggleTask: (taskId: string) => void
}

/**
 * Holds a list of tasks and lets the user check them off.
 *
 * @param initialTasks - The tasks to start with. Later changes to this value are ignored.
 */
export const useTaskList = (initialTasks: readonly Task[]): UseTaskListResult => {
	const [tasks, setTasks] = useState(initialTasks)
	const [remainingCount, setRemainingCount] = useState(0) // ❌ derived; compute it while rendering

	// ❌ state set from an effect: two renders per change, the first one stale
	useEffect(() => {
		setRemainingCount(tasks.filter((task) => !task.isDone).length)
	}, [tasks])

	const toggleTask = useCallback(
		(taskId: string) => {
			setTasks(
				// ❌ reads `tasks` from the closure, and copies every task
				tasks.map((task) => ({
					...task,
					isDone: task.id === taskId ? !task.isDone : task.isDone,
				})),
			)
		},
		[tasks], // ❌ a new `toggleTask` after every change
	)

	return { tasks, remainingCount, toggleTask }
}
```

Problems with this version:

- `remainingCount` is set from an effect, so every change to `tasks` renders twice, and the first of the two shows the old count.
- `toggleTask` reads `tasks` from the closure, so it's a new function after every change. Every row it's passed to re-renders, whichever task was checked.
- The update makes a new object for every task, so every row's `task` prop changes when one task does.

Do:

```ts
// ✅ Do
// features/tasks/TaskList/useTaskList.ts

import { useCallback, useState } from 'react'

import type { Task } from '@/features/tasks/Task'

/** What `useTaskList` returns. */
export type UseTaskListResult = {
	/** The tasks, in the order they're shown. */
	readonly tasks: readonly Task[]
	/** How many tasks aren't done yet. */
	readonly remainingCount: number
	/** Checks or unchecks one task. The function never changes, so it's safe to pass to every row. */
	readonly toggleTask: (taskId: string) => void
}

/**
 * Holds a list of tasks and lets the user check them off.
 *
 * @param initialTasks - The tasks to start with. Later changes to this value are ignored.
 */
export const useTaskList = (initialTasks: readonly Task[]): UseTaskListResult => {
	const [tasks, setTasks] = useState(initialTasks)

	const remainingCount = tasks.filter((task) => !task.isDone).length

	const toggleTask = useCallback((taskId: string) => {
		setTasks((previous) =>
			previous.map((task) => (task.id === taskId ? { ...task, isDone: !task.isDone } : task)),
		)
	}, [])

	return { tasks, remainingCount, toggleTask }
}
```

`toggleTask` is passed to memoized rows, so it's wrapped in `useCallback`. With the React Compiler the wrapper can be left out.

#### Tree Shape

React keeps a component's state only while the same component type sits at the same place in the tree with the same key. Anything else is a remount.

- **Declare every component at the top level of a module.** A component declared inside another component is a new type on every render, so React unmounts the old one and mounts the new one each time, and its state is lost.
- **Keep the tree the same shape in every state, and change props instead of wrappers.** Putting a wrapper around a child in one state and not in another remounts the child each time the state flips.
- **Put `<Suspense>` around only what waits.** Everything inside a boundary is hidden while its fallback shows, and its layout effects are torn down. On first load, a component inside the boundary is rendered, thrown away and rendered again once the data arrives.
- **Wrap an update that can suspend in a transition** (see [Stable Promises](#stable-promises)). React then keeps the current content on screen and skips the fallback.

Don't:

```tsx
// ❌ Don't: a wrapper in only one branch, so `TaskList` remounts on every flip
{isCompact ? (
	<TaskList initialTasks={tasks} />
) : (
	<section>
		<TaskList initialTasks={tasks} />
	</section>
)}
```

Problems with this version:

- In one branch `TaskList` sits directly in that place in the tree. In the other a `section` sits there, with `TaskList` inside it. Each time `isCompact` flips, React unmounts the list and mounts a new one, and every checked task and the selection are lost.

Do:

```tsx
// ✅ Do
<section className={isCompact ? 'compact' : undefined}>
	<TaskList initialTasks={tasks} />
</section>
```

#### What the Compiler Doesn't Do

The React Compiler works on one component at a time, and skips any component it can't prove is safe to change. A skipped component still works. It just isn't memoized, and nothing fails to tell you. So with the compiler turned on:

- **Never disable a `react-hooks` lint rule.** The compiler skips every component that contains an `eslint-disable` comment for one.
- **Give each component a PascalCase name and its own `const`.** The compiler skips a component returned from a factory function, and one with a lowercase name, without reporting either.
- **Follow the rules it checks for.** Don't read or write `ref.current` while rendering, don't change a value after it's been used in JSX, don't call a state setter in the body of a component, and call hooks at the top level. Each of these makes the compiler skip the component. The `react-hooks` lint preset reports them (see [Suggested Lint Rules for React](#suggested-lint-rules-for-react)).
- **Don't change props or state in place.** The compiler doesn't catch every case, and the cached output then shows old data.
- **Still write `memo()`** for list rows and for components that receive `...rest` props (see [List Rows](#list-rows) and [Subscribe Where It's Drawn](#subscribe-where-its-drawn)).

One thing the compiler does make unnecessary: moving state out of a component only to protect its siblings. A component that sits next to changing state, and receives none of it, is skipped without any restructuring. What's left to fix is the component that holds the state, and every component the changing value is passed to.

### Testing React Components

These are the React tools and conventions for the practices in [Testing](#testing) and [Testing in TypeScript](#testing-in-typescript).

- Use Testing Library (React Testing Library on the web, React Native Testing Library on native) with `user-event` for interactions.
- Find elements by role and accessible name first (`getByRole('button', { name: 'Sort A–Z' })`), then by label or text. `data-testid` is a last resort for elements with no accessible name. A component that's hard to query by role is usually hard to use with a screen reader too.
- Assert on output the user can observe: text, roles, what's enabled or selected. Don't assert on component state, hook return values, props passed to children, or class names.
- Wait for async results with `findBy*` queries or `waitFor`, never with fixed delays.
- Test a feature through its entry component. The hooks it uses internally, its children and its helpers are covered through it. Use `renderHook` only for a general-purpose hook that other areas of the app use.
- Use a spy for a callback prop whose call *is* the behavior, like `onSelect`.
- Register `@testing-library/jest-dom` in the test setup file, for readable matchers like `toHaveTextContent` and `toBeDisabled`.
- Watch for state that outlives a test. In the example below, each test uses its own `listId` so the `getListItems` cache can't leak between them.

Don't:

```tsx
// ❌ Don't
// features/lists/DataList/useDataList.test.tsx (anti-pattern)

import { render, renderHook } from '@testing-library/react'
import { describe, expect, it, vi } from 'vitest'

import { DataList } from './DataList'
import { getListItems } from './getListItems'
import { sortItems, useDataList } from './useDataList' // ❌ `sortItems` is exported only for this test

// ❌ mocks a module the project owns
vi.mock('./getListItems', () => ({
	getListItems: vi.fn(() => Promise.resolve([])),
}))

describe('sortItems', () => {
	it('works', () => { // ❌ the name describes nothing
		const items = [
			{ id: '1', label: 'b', pinned: false },
			{ id: '2', label: 'a', pinned: false },
		]

		expect(sortItems(items, 'asc')[0]?.label).toBe('a')
	})
})

describe('useDataList', () => { // ❌ tests an internal of `DataList`
	it('calls getListItems with the list id', () => {
		renderHook(() => useDataList('fruit'))

		expect(getListItems).toHaveBeenCalledWith('fruit') // ❌ checks a call, not what the user sees
	})
})

describe('DataList', () => {
	it('matches the snapshot', () => {
		const { container } = render(<DataList listId="fruit" />)

		expect(container).toMatchSnapshot() // ❌ says nothing about what should be true
	})
})
```

Problems with this version:

- `sortItems` was exported from `useDataList.ts` only so the test could import it.
- It tests too low. `useDataList` and `getListItems` are internals of `DataList`, so inlining or renaming them breaks the tests even though users see no difference.
- It mocks a module the project owns, so the real fetching, guarding and error handling never run.
- It checks that a function was called, not what the user sees.
- Test names like "works" and "calls getListItems" describe code, not behavior.
- The snapshot fails on any markup change, so it gets updated without anyone reading it, and it doesn't say what was supposed to be true. Here it only captures the Suspense fallback anyway.

Do:

```tsx
// ✅ Do
// features/lists/DataList/DataList.test.tsx

import { render, screen } from '@testing-library/react'
import userEvent from '@testing-library/user-event'
import { http, HttpResponse } from 'msw'
import { setupServer } from 'msw/node'
import { afterAll, afterEach, beforeAll, describe, expect, it } from 'vitest'

import { DataList } from './DataList'

const server = setupServer(
	http.get('/api/lists/:listId/items', () => {
		return HttpResponse.json([
			{ id: '1', label: 'Banana', pinned: false },
			{ id: '2', label: 'Apple', pinned: false },
			{ id: '3', label: 'Cherry', pinned: true },
		])
	}),
)

beforeAll(() => server.listen())
afterEach(() => server.resetHandlers())
afterAll(() => server.close())

const getItemLabels = (): readonly (string | null)[] => {
	return screen.getAllByRole('listitem').map((item) => item.textContent)
}

describe('DataList', () => {
	describe('given a list with items', () => {
		it('shows the items sorted A to Z', async () => {
			render(<DataList listId="fruit" />)

			await screen.findByRole('list')

			expect(getItemLabels()).toEqual(['Apple', 'Banana', 'Cherry'])
		})

		describe('when the user searches', () => {
			it('shows only the matching items', async () => {
				const user = userEvent.setup()
				render(<DataList listId="fruit-search" />)

				await user.type(await screen.findByRole('searchbox', { name: 'Search items' }), 'an')

				expect(getItemLabels()).toEqual(['Banana'])
			})
		})

		describe('when the user changes the sort order', () => {
			it('shows the items sorted Z to A', async () => {
				const user = userEvent.setup()
				render(<DataList listId="fruit-sort" />)

				await user.click(await screen.findByRole('button', { name: 'Sort A–Z' }))

				expect(getItemLabels()).toEqual(['Cherry', 'Banana', 'Apple'])
			})
		})
	})

	describe('given the server fails', () => {
		it('shows an error message', async () => {
			server.use(
				http.get('/api/lists/:listId/items', () => {
					return new HttpResponse(null, { status: 500 })
				}),
			)

			render(<DataList listId="broken" />)

			expect(await screen.findByRole('alert')).toHaveTextContent("Couldn't load the list")
		})
	})
})
```

### Suggested Lint Rules for React

Like the [lint rules for TypeScript](#suggested-lint-rules-for-typescript), these are suggestions, and the same cautions about versions apply. They cover the React parts of this guide:

- `react/function-component-definition`, configured for arrow functions: the component style (see [Function Components](#function-components)).
- `react-refresh/only-export-components`: flags extra non-component exports in component files.
- `eslint-plugin-react-hooks`, with its recommended config: the Rules of Hooks, and the checks the React Compiler relies on. Those include `react-hooks/purity` (reading the clock or a random number while rendering), `react-hooks/refs`, `react-hooks/set-state-in-effect`, `react-hooks/set-state-in-render`, `react-hooks/static-components` (a component declared inside another), `react-hooks/immutability` and `react-hooks/unsupported-syntax`. Never turn one off with a comment: the compiler then skips that whole component (see [What the Compiler Doesn't Do](#what-the-compiler-doesnt-do)).
- `react/no-array-index-key`, `react/no-unstable-nested-components` and `react/display-name`: keys, components declared during render, and the name of a `memo()` component (see [List Rows](#list-rows) and [Tree Shape](#tree-shape)).
- `no-restricted-syntax` with two selectors: `TSPropertySignature > TSTypeAnnotation > TSFunctionType > TSTypeAnnotation > TSTypeReference[typeName.name=/^(?:ReactNode|ReactElement)$/]`, a property that is a function returning elements, and `TSPropertySignature[key.name=/^render[A-Z]/][typeAnnotation.typeAnnotation.type='TSFunctionType']`, a function property named `render...`: no function that returns elements for a component to call (see [Composition](#composition)). Allow the callbacks of a library that requires them, such as `FlatList`'s `renderItem`.
- `no-restricted-syntax` with the selector `CallExpression[callee.name='useContext']`, turned off for the `use*` hook files: a component reads a context through its hook.
- `eslint-plugin-testing-library` and `eslint-plugin-jest-dom`: Testing Library queries and matchers used the recommended way (see [Testing React Components](#testing-react-components)).

The React rules with no off-the-shelf lint rule are also published from [eslint-guardrails](https://github.com/curiosity26/eslint-guardrails), one plugin for each:

| Rule in this guide | Package |
| --- | --- |
| At most two state hooks and one effect per component (see [Hooks](#hooks)) | [`@curiosity26/eslint-plugin-max-component-hooks`](https://www.npmjs.com/package/@curiosity26/eslint-plugin-max-component-hooks) |
| No fetching inside a component's `useEffect` (see [Hooks](#hooks)) | [`@curiosity26/eslint-plugin-no-effect-fetch`](https://www.npmjs.com/package/@curiosity26/eslint-plugin-no-effect-fetch) |
| Hooks are named `use<Domain>` and return `Use<Domain>Result` (see [Hooks](#hooks)) | [`@curiosity26/eslint-plugin-hook-naming`](https://www.npmjs.com/package/@curiosity26/eslint-plugin-hook-naming) |
| A props type is named `<Component>Props` and exported with its component (see [Function Components](#function-components)) | [`@curiosity26/eslint-plugin-props-type-naming`](https://www.npmjs.com/package/@curiosity26/eslint-plugin-props-type-naming) |
| No module-level mutable state in UI code (see [State Placement](#state-placement)) | [`@curiosity26/eslint-plugin-no-module-state`](https://www.npmjs.com/package/@curiosity26/eslint-plugin-no-module-state). Turn it on for component and hook files only |

One rule needs the whole project at once, so it's a CI check: a child used by one parent nests in that parent's folder (see [Decomposition](#decomposition)). A script over the import graph can check it.

Most of [Rendering](#rendering) has no lint rule: where state lives, what a hook or a context bundles, and what a list passes to its rows. Neither does [Composition](#composition). Check those in review.

### Platform Notes: React Native

Parts 1 to 3 apply to React Native as written, with these differences:

- **`lib` and built-ins.** React Native has no DOM, so drop `DOM` and `DOM.Iterable` from `lib`. Hermes may also be missing newer built-ins, such as the ES2023 array methods, depending on its version. Either set `lib` to what the engine supports, or add a polyfill (for example from `core-js`) and import it first in the app's entry file. Unit tests that run on Node can't catch a missing built-in, because Node has it, so test on a device or emulator.
- **Codegen specs** for native modules and components must use `interface` and `export default`, because the codegen tool requires them. They're an exception to [Exports](#exports) and [Types over Interfaces](#types-over-interfaces). Exclude them from those lint rules in the lint config.
- **Each native window is its own React root.** Context doesn't cross roots, so state shared between windows belongs in the native layer, with each window mirroring it through events (see [State Placement](#state-placement)).
- **Error boundaries in development builds.** The red error screen still appears when an error boundary catches an error. This is expected. Check the boundary's fallback in a release build.
- **An extra render costs more than on the web.** React Native's renderer never changes a native view in place. For every native component that a re-rendered component returns, it compares the old props with the new ones in JavaScript, and one real change makes a new copy of every view above it, up to the root. Follow [Rendering](#rendering) closely, and keep anything that follows a continuous input, like a scroll offset, a gesture, the keyboard's height or an animation's progress, in an animated value rather than in state (see [State Holds What Is Drawn](#state-holds-what-is-drawn)).
