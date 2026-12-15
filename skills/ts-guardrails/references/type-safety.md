# TypeScript: type safety

Generated from `guide/code-style-guide.md` by `tools/split-guide.py`. Edit the guide, not this file.

## Let the Compiler Guide the Work

The rules in this part share one goal: wrong code should fail to compile, with an error that says what's wrong and where. That matters most when an AI agent or a new engineer changes code they don't fully know. When a change in one file breaks an assumption in another, `tsc` should report every place that needs attention, so the change can't be left half-finished.

- **Run `tsc --noEmit` on the whole project after every change**, not only on the files you touched. An error in a file you didn't edit is the compiler showing you the rest of the change.
- **Treat a type error as information.** It means the code is wrong or the design doesn't fit. Fix the cause. Never make an error go away with `any`, a cast, `!`, or a suppression comment (see [No `any`](#no-any) and [Type Guards and Narrowing](#type-guards-and-narrowing)).
- **Prefer designs where a change causes a compile error at every place it affects.** [Discriminated unions](#discriminated-unions) with [`assertNever`](#exhaustive-switch-statements), lookup tables and guards checked with `satisfies`, and [generated boundary types](data-boundaries.md#data-boundaries) all work this way. Adding a member to `ListStatus` below is a compile error until `statusLabels` has a label for it:

	```ts
	const statusLabels = {
		draft: 'Draft',
		published: 'Published',
		archived: 'Archived',
	} as const satisfies Record<ListStatus, string>
	```

- **Give every exported function explicit parameter and return types.** When the function's body stops matching its return type, the error appears in that function, where the mistake is. With an inferred return type, the error appears in callers instead, which can be far from the cause.
- **Name your types.** An error that mentions `SaveState` is easier to act on than one that prints an anonymous ten-line object shape. Give a name to any object type that's used in more than one place or exported.
- **Document what the types can't say** (see [Documentation](documentation.md#documentation)). The compiler doesn't print docblocks in its errors, but editors and agents show them wherever the function or type is used. Together, the error says what doesn't fit and the docblock says what was expected and why.

## Compiler Settings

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
- `verbatimModuleSyntax` requires `import type` for types (see [Imports](modules.md#imports)).
- `erasableSyntaxOnly` rejects TypeScript syntax that generates runtime code, such as enums and namespaces. Code that passes it can run through type stripping in Node and modern bundlers unchanged.

Options that describe where the code runs are the project's own choice, and this guide doesn't set them. That covers `lib`, `target`, `module`, `moduleResolution`, `jsx` and `types`. The one rule for them is that they tell the truth about the runtime:

- `lib` tells TypeScript which built-ins exist at runtime. A browser app might use `["ES2023", "DOM", "DOM.Iterable"]`, a Node service `["ES2023"]` with `@types/node`, and a React Native app whatever its JavaScript engine supports (see [Platform Notes: React Native](react-native.md#platform-notes-react-native)).
- If `lib` promises more than the runtime has, TypeScript accepts calls to methods that don't exist, and the code fails when it runs. Either lower `lib` to match, or add a polyfill for the gap.
- Some examples in this guide use the ES2023 array methods, such as `toSorted` (see [Immutability](#immutability)). A project whose `lib` doesn't include them uses the equivalent that copies first, such as `[...items].sort()`.

## No `any`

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

## Type Guards and Narrowing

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
- A type guard that returns `true` without checking the shape. A guard is a promise TypeScript can't verify, so it has to actually test every field (see [Data Boundaries](data-boundaries.md#data-boundaries)).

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

## Immutability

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

## Enums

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

## Discriminated Unions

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

## Exhaustive Switch Statements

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

## Types over Interfaces

Use `type` for all type definitions. Types cover everything interfaces can do in this codebase, as well as unions and mapped types, which interfaces can't express. Interfaces also merge silently when two declarations share a name, which can change a type from far away.

The exception is a file whose format a tool dictates, such as a React Native codegen spec, which must use `interface` (see [Platform Notes: React Native](react-native.md#platform-notes-react-native)).

## Giver, Receiver and Concept Types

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

export type FilterPickerProps = Pick<MenuProps, 'anchorStyle'> & {
	renderTrigger: MenuProps['renderTrigger'] // ❌ borrows Menu's props; a change to Menu now breaks this picker
}
```

Problems with this version:

- `FilterPicker` is coupled to `Menu` only because it forwards two values. Rename `renderTrigger` on `Menu` and every picker that borrowed it changes with it.
- Reading `FilterPickerProps` says "whatever `Menu` takes", not what the picker needs.
- The same borrowing spreads. The next component to wrap `FilterPicker` borrows from it, and `Menu`'s props reach further each time.

Do:

```ts
// ✅ Do
// shared/MenuTriggerProps.ts: the concept, in its own file.

import type { PressEvent } from './PressEvent'

/** What a `Menu` hands the button that opens it, to spread on that button. */
export type MenuTriggerProps = {
	onPress: (event?: PressEvent) => void
	accessibilityState: { expanded: boolean }
}
```

```ts
// ✅ Do
// features/filters/FilterPicker.tsx: the receiver declares its own props.

import type { StyleProp, ViewStyle } from 'react-native'
import type { MenuTriggerProps } from '@/shared/MenuTriggerProps'

export type FilterPickerProps = {
	/** The view around the trigger, which the picker is placed from. */
	readonly anchorStyle?: StyleProp<ViewStyle>
	/** What the picker opens from. Spread `props` on it. */
	readonly renderTrigger: (props: MenuTriggerProps, state: { isOpen: boolean }) => ReactNode
}
```

## Functions

Arrow functions are the default, for components and everything else. Arrow functions support generics, so generics alone aren't a reason to switch. In `.tsx` files, write the type parameter as `<T,>` so it isn't read as JSX (see [Generic Components](react-components.md#generic-components)).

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
