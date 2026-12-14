# TypeScript: data boundaries

Generated from `guide/code-style-guide.md` by `tools/split-guide.py`. Edit the guide, not this file.

## Data Boundaries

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
