# React: components

Generated from `guide/code-style-guide.md` by `tools/split-guide.py`. Edit the guide, not this file.

## Layout Additions for React

React projects add two folders to the [suggested layout](modules.md#suggested-layout):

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

## Component Files

Components follow the same module rules as any other TypeScript code (see [Modules](modules.md#modules)): one exported component per file, named exports only, and a file named after its component. The component's `Props` type is exported from the same file.

In the case of more complex components where there are multiple files in the domain, a folder can group the files together, but the folder name should be the same as the name of the entry component. Child components used only by that component live in its folder too (see [Decomposition](#decomposition)).

Do:

- MyComponent
  + MyChildComponent.tsx
  + MyComponent.tsx
  - index.ts

```tsx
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
// MyComponent/index.ts

export { MyComponent, type MyComponentProps } from './MyComponent'
```

Don't:

- MyComponent
  + MyChildComponent.tsx
  + MyBadComponent.tsx
  - index.ts

```tsx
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
// MyComponent/MyBadComponent.tsx

import type { FC } from 'react'

import { MyChildComponent } from './MyChildComponent'

/** What a parent passes to `MyBadComponent`. */
export type MyBadComponentProps = {
	/** Name to show. */
	readonly name: string
}

/** Shows a name. */
export const MyBadComponent: FC<MyBadComponentProps> = ({ name }) => {
	return <MyChildComponent name={name} />
}
```

```ts
// MyComponent/index.ts

export { MyBadComponent, type MyBadComponentProps } from './MyBadComponent'
```

Problems with this version:

- The entry component is named `MyBadComponent`, but the folder is `MyComponent`. Imports from the folder no longer match what they return.

## Function Components

Modern React prefers function components over class components. There's no rule that states we can't use class components, but there should be strong justification that proves a class component is the better solution.

Arrow functions are also preferred over traditional functions (see [Functions](type-safety.md#functions) for the exceptions). When using arrow functions for components, they should be typed using the `FC` type from the `react` library. `FC` is a type, so import it with `import type` (see [Imports](modules.md#imports)). If the component takes props, a well defined prop type should accompany the component, reusing the same name as the component the props are used for, appending `Props` to the end of the type's name.

Every prop is marked `readonly`. Props are inputs owned by the parent, and a component should never mutate them.

Do:

```tsx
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

Don't:

```tsx
// MyComponent.tsx

/** What a parent passes to `MyComponent`. */
export type MyComponentProps = {
	/** Name to show. */
	readonly name: string
}

/** Shows a name. */
export const MyComponent = ({ name }: MyComponentProps) => {
	return <div>{name}</div>
}
```

Problems with this version:

- The component isn't typed with `FC`.

Don't:

```tsx
// MyComponent.tsx

/** What a parent passes to `MyComponent`. */
export type MyComponentProps = {
	/** Name to show. */
	readonly name: string
}

/** Shows a name. */
export function MyComponent({ name }: MyComponentProps) {
	return <div>{name}</div>
}
```

Problems with this version:

- Uses a function declaration instead of an arrow function typed with `FC`.

Don't:

```tsx
// MyComponent.tsx

import type { FC } from 'react'

/** What a parent passes to `MyComponent`. */
export type SomeProps = {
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
// MyComponent.tsx

import type { FC } from 'react'

/** What a parent passes to `MyComponent`. */
export type MyComponentProps = {
	/** Name to show. */
	name: string
}

/** Shows a name. */
export const MyComponent: FC<MyComponentProps> = ({ name }) => {
	return <div>{name}</div>
}
```

Problems with this version:

- The prop isn't marked `readonly`.

### Generic Components

`FC<Props>` can't express a generic component, because the type parameter has to belong to the function itself. Generic components are the one exception to the `FC` rule: write them as a generic arrow function with typed props and a `ReactNode` return type. The trailing comma in `<T,>` keeps the `.tsx` parser from reading it as JSX.

Do:

```tsx
// components/ItemList.tsx

import type { ReactNode } from 'react'

/** What a parent passes to `ItemList`. */
export type ItemListProps<T> = {
	/** Items to show, in order. */
	readonly items: readonly T[]
	/** Returns a key that is unique and stable for an item. */
	readonly getKey: (item: T) => string
	/** Renders one item's content. */
	readonly renderItem: (item: T) => ReactNode
}

/**
 * Shows any kind of items as a list.
 *
 * Use it when a list needs no behavior of its own. The caller decides how each item looks.
 */
export const ItemList = <T,>({ items, getKey, renderItem }: ItemListProps<T>): ReactNode => {
	return (
		<ul>
			{items.map((item) => (
				<li key={getKey(item)}>{renderItem(item)}</li>
			))}
		</ul>
	)
}
```

`renderItem` runs for every item each time `ItemList` renders. For a list of any size, have it return a row component wrapped in `memo()`, and pass a `renderItem` function that stays the same between renders (see [List Rows](react-rendering.md#list-rows)).

## Decomposition

- **A child component used by one parent lives in that parent's folder.** If the child has files of its own, it gets its own folder inside the parent's folder. A component used more widely moves up only as far as it needs to: one shared within an area of the app stays in that area, and common components used across the app go in a top-level folder like `components/` (see [Layout Additions for React](#layout-additions-for-react)).
- **A named region of JSX becomes a named component.** If you'd describe part of a component's JSX by name, like "the title bar", "the footer" or "the toolbar", or you're tempted to label it with a comment, extract it into a component with that name.
- **Each component calls the hooks whose results it uses.** A parent doesn't call a hook just to pass its result down as props. This works because shared state lives in a provider or store (see [State Placement](react-state-and-hooks.md#state-placement)), so every component that calls the hook gets the same state. If two siblings need the same local state, move that state into a provider instead of calling the hook in their parent. Passing a plain value a child needs, like a `listId`, is still fine. A value that changes often should never pass through a component that doesn't draw it (see [Subscribe Where It's Drawn](react-rendering.md#subscribe-where-its-drawn)).

Do:

- RecorderScreen
  + RecorderTitleBar.tsx
  + RecorderScreen.tsx
  + RecordButton.tsx
  - index.ts

```tsx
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

Don't:

```tsx
// features/recorder/RecorderScreen.tsx

import type { FC } from 'react'

import { RecordButton } from '@/features/recorder/RecordButton'
import { useRecorder } from '@/features/recorder/useRecorder'

/** The recorder's screen: its title bar and the record button. */
export const RecorderScreen: FC = () => {
	const recorder = useRecorder()

	return (
		<main>
			{/* Title bar */}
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
