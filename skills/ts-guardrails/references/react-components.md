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

## Function Components

Modern React prefers function components over class components. There's no rule that states we can't use class components, but there should be strong justification that proves a class component is the better solution.

Arrow functions are also preferred over traditional functions (see [Functions](type-safety.md#functions) for the exceptions). When using arrow functions for components, they should be typed using the `FC` type from the `react` library. `FC` is a type, so import it with `import type` (see [Imports](modules.md#imports)). If the component takes props, a well defined prop type should accompany the component, reusing the same name as the component the props are used for, appending `Props` to the end of the type's name.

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

### Generic Components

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

`Item` is rendered for every item each time `ItemList` renders. For a list of any size, pass a row component wrapped in `memo()`, and a component that stays the same between renders (see [List Rows](react-rendering.md#list-rows)). A caller passes the component and never a function that returns elements.

## Decomposition

- **A child component used by one parent lives in that parent's folder.** If the child has files of its own, it gets its own folder inside the parent's folder. A component used more widely moves up only as far as it needs to: one shared within an area of the app stays in that area, and common components used across the app go in a top-level folder like `components/` (see [Layout Additions for React](#layout-additions-for-react)).
- **A named region of JSX becomes a named component.** If you'd describe part of a component's JSX by name, like "the title bar", "the footer" or "the toolbar", or you're tempted to label it with a comment, extract it into a component with that name.
- **Each component calls the hooks whose results it uses.** A parent doesn't call a hook just to pass its result down as props. This works because shared state lives in a provider or store (see [State Placement](react-state-and-hooks.md#state-placement)), so every component that calls the hook gets the same state. If two siblings need the same local state, move that state into a provider instead of calling the hook in their parent. Passing a plain value a child needs, like a `listId`, is still fine. A value that changes often should never pass through a component that doesn't draw it (see [Subscribe Where It's Drawn](react-rendering.md#subscribe-where-its-drawn)).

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

## Composition

A component can get its content in two ways. Its props can describe the content, with flags and data that the component turns into elements. Or the caller can pass the elements in. The second way is composition, and it's the default for shared components, because each caller arranges the content it needs without the component having to know about it.

When to compose:

- **A shared component takes its content as elements, not as flags and data.** A prop that exists only to show, hide, swap or fill in a region of the component, like `showCloseButton`, `footerText` or `headerActionLabel`, means that region should be passed in instead.
- **A shared component has at most two of those props.** At the third, split it into parts that the caller puts together. Props that only change how the component looks, like `size` or `tone`, don't count.
- **Don't compose what has one arrangement.** A feature component with one caller takes the props it needs. Parts that always appear together, in the same order, are one component.

How to compose:

- **Use `children` for the main content, and a named `ReactNode` prop for a region whose place the component decides**, like `icon`.
- **A component with several regions that callers arrange becomes a set of parts**: a root, and the pieces that go inside it. Each part is its own file with its own named export. Its name starts with the root's name, like `Panel`, `PanelHeader` and `PanelBody`. The parts live in a folder named after the root, and the folder's `index.ts` exports the ones callers use (see [Component Files](#component-files)).
- **Never attach a part to its root, as in `Panel.Header`.** It puts several components behind one export, the bundler can't drop the parts a caller doesn't use, and a server component can't reach a part through a client component.
- **The root holds the state the parts share, and provides it.** Parts read it with a `use<Root>` hook that throws outside the root, so a part in the wrong place fails with a clear message (see [State Placement](react-state-and-hooks.md#state-placement)). The root holds only what two or more parts need. State that one part draws stays in that part.
- **Read a context only through its hook.** A component never calls `useContext` itself, not even for a context in its own folder. The `use<Thing>` hook owns the context, the error for a missing provider and what the reader gets. Write the hook if there isn't one.
- **Export the hook.** A caller that needs a part the folder doesn't have can then write its own, without a change to the shared component.
- **Never pass a function that returns elements for a component to call.** A `renderTrigger`, `renderHeader` or `renderItem` prop is a function the component calls to get content, and that skirts how React renders. The function runs inside the caller's component, not as a component of its own, so it can't hold state or call hooks, and it can't be replaced without changing the component that takes it. Pass the element. When the content needs data the component owns, pass a component (`ComponentType<Props>`) and render it as JSX, as `Item` does in [Generic Components](#generic-components). When the content needs state the root holds, the root provides it, and the part reads it with a hook (`use<Root>`), as above.
- **A slot the root repeats is a child component.** A table's columns, a grid's card and a view's detail panel are children of the root, as in `<DataTable><DataTableColumn title="Name"><NameCell /></DataTableColumn></DataTable>`. The root reads each column's props for its layout, and draws the cell inside a context that holds the current row. The cell is an ordinary component that reads the row through a hook. Since the root can hold any item, the hook takes a type guard and throws outside a row or when the guard rejects the item. Pass what a cell needs beyond the row as props on the cell element (`<FieldCell field="name" />`), and memoize the elements, since the root keeps its rows as they were while the children are unchanged.
- **Hand a part its state through the root's context, not a prop.** A `DropdownPanel` draws from the `Dropdown` around it through `useDropdownHandle`, so the owner doesn't pass the handle down to it. A parent that only forwards a prop to a part is a sign the root should provide it.
- **Library APIs that take a render function are the one exception**, such as React Native's `FlatList` `renderItem`. Pass a stable function that returns a memoized component, and keep your own components free of the pattern.

Composition doesn't reduce rendering on its own. A part that receives `children` doesn't re-render them when its own state changes, but the parts' shared context still follows [Contexts and Stores](react-rendering.md#contexts-and-stores), and a caller that builds the parts from a value that changes re-renders all of them (see [Subscribe Where It's Drawn](react-rendering.md#subscribe-where-its-drawn)).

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
- The body is removed from the tree when the panel collapses, so anything the user typed in it is lost (see [Tree Shape](react-rendering.md#tree-shape)).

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

### Layers, Settings and Controlled State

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
