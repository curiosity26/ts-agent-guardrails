# React: state and hooks

Generated from `guide/code-style-guide.md` by `tools/split-guide.py`. Edit the guide, not this file.

## State Placement

Put each piece of state in the narrowest place that every component using it can reach:

1. **State used by one component stays in that component**, or in a hook the component calls (see [Hooks](#hooks)).
2. **State shared by several components in one tree goes in a provider**: a context, a provider component that holds the state, and a `use<Thing>` hook that throws when it's used outside the provider. Split these into three files, following [Exports](modules.md#exports).
3. **State shared across separate React roots, windows or tabs lives in whatever outlives all of them**, such as the server, the native layer, or storage. Each root mirrors that state by subscribing to change events. Context can't cross roots.

A context holds values that change together. The recorder below keeps its state and its controls in one context, because every component that uses it also shows whether it's recording. As soon as one component uses only the controls, or one part of the state changes much more often than the rest, split the context (see [Contexts and Stores](react-rendering.md#contexts-and-stores)).

Never keep mutable state in module scope for UI. A `let` or a `Map` at the top of a file outlives the component tree, survives unmounts, leaks between tests, and changes without React knowing, so nothing re-renders. There are two exceptions, and each lives in one file that is neither a component nor a hook:

- **A cache of fetched data**, with an explicit eviction rule. It's a data cache rather than UI state (see [Stable Promises](#stable-promises)).
- **A subscription to something outside React**, like the clock, the window or a socket, that components read with `useSyncExternalStore`. It needs a set of listeners, and it must start with the first subscriber and stop with the last (see [Values That Change on Their Own](react-rendering.md#values-that-change-on-their-own)).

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

## Hooks

Hooks let us group stateful logic by domain and keep components focused on rendering. A component should call hooks and render their results. It shouldn't fetch, filter, or transform data itself.

Guidelines:

- Hook names start with `use` and describe the domain, e.g. `useDataList` and not `useData`.
- One exported hook per file, and the file name matches the hook name.
- Hooks return a typed object named after the hook with `Result` appended, e.g. `UseDataListResult`. A hook that returns a single primitive, like `useIsPast(): boolean`, returns it directly with no named type.
- Logic that is only meaningful together belongs in one hook. Split a hook when its parts can be used on their own, or when they change at different rates (see [Subscribe Where It's Drawn](react-rendering.md#subscribe-where-its-drawn)).
- A component can hold a little state of its own: up to two state hooks (`useState` or `useReducer`) and one simple effect. Past that, move the logic into a `use<Domain>` hook.
- Never fetch data inside a component's `useEffect`. Read it with `use()`, or call a hook that owns the fetching.
- Hooks used only by one component live in that component's folder. A hook used more widely moves up only as far as it needs to: a hook shared within one area of the app stays in that area, and only general-purpose or app-wide hooks go in a top-level folder like `hooks/` (see [Layout Additions for React](react-components.md#layout-additions-for-react)).

Loading and error states:

- **Default:** for data that's only displayed, read it with `use()` and let `<Suspense>` and an error boundary handle the loading and error states. In that case, don't track `isLoading` or `error` in the component or hook. The example below follows this default.
- **Exception:** when a read is mixed with edits to the same data, polled on an interval, or comes from a synchronous source, a `use<Domain>` hook that owns its own loading and error state is fine. Model that state as a discriminated union (see [Discriminated Unions](type-safety.md#discriminated-unions)), not as separate `isLoading` and `error` flags.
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

`ListItem` is the generated type from [Data Boundaries](data-boundaries.md#data-boundaries), and `fetchListItems` is the guarded fetch from the same section.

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

### Error Boundaries

React 19 still has no hook-based error boundary, so catching render errors needs a class component. Use the `react-error-boundary` package's `ErrorBoundary` rather than writing one per feature. If a custom boundary is needed, it is one of the cases where a class component is justified (see [Function Components](react-components.md#function-components)). Keep it in its own file named after the class, and pass `resetKeys` so the boundary recovers when the inputs that caused the error change.

Error boundaries only catch errors thrown while rendering, which includes a rejected promise read with `use()`. They don't catch errors in event handlers, timers, or callbacks from native code or other libraries. Code in those places still needs `try`/`catch`, and has to put the error into state or report it some other way.

### Stable Promises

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

### Memoization and the React Compiler

If the project uses the React Compiler, it memoizes values and callbacks automatically, so `useMemo` and `useCallback` can be left out. Without the compiler, memoize derived data that is expensive to compute, like the filtered and sorted list above. Only wrap a callback in `useCallback` when it is passed to a memoized child or used in a dependency array, which is why `toggleSortDirection` above is a plain function.

The compiler doesn't replace `memo()`. A list row, and any component that receives `...rest` props, still needs it (see [What the Compiler Doesn't Do](react-rendering.md#what-the-compiler-doesnt-do)).

Memoization only removes a render where nothing changed. It does nothing for a value that changes too often, or that reaches components that don't draw it. [Rendering](react-rendering.md#rendering) covers those.
