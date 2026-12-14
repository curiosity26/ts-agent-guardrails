# React: rendering

Generated from `guide/code-style-guide.md` by `tools/split-guide.py`. Edit the guide, not this file.

## Rendering

A component should run when what it draws changes, and at no other time. Memoization, by hand or by the React Compiler, removes one kind of extra render: a parent re-renders and passes its child the same props again (see [Memoization and the React Compiler](react-state-and-hooks.md#memoization-and-the-react-compiler)). It can't help when a value really changes, but changes too often, reaches components that don't draw it, or changes only its reference. Those renders come from where state lives and how it's passed around. This section covers them, and assumes memoization is already in place.

### What Makes a Component Render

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

### State Holds What Is Drawn

- **State holds a value at the resolution it's drawn.** If a header gets a shadow once the page has scrolled, the state is `isScrolled`, not `scrollY`. If a clock shows hours and minutes, its state changes once a minute, not once a second.
- **A value that's never drawn isn't state.** Something only read in an event handler or an effect, like the last pointer position, a timer ID, or whether an event was already reported, goes in a ref. Setting state renders the component even when nothing on screen depends on it.
- **An effect that follows a continuous input doesn't go through state.** Hover styles, scroll-linked effects, dragging and animation belong in CSS, or in a ref with a direct write to the element. On React Native, use an animated value (see [Platform Notes: React Native](react-native.md#platform-notes-react-native)).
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

### Values That Change on Their Own

The time, the scroll position, the pointer, the window's size, a socket and an upload's progress all change without the user doing anything in the component. For values like these:

- **Read the value with `useSyncExternalStore`, and make the snapshot return exactly what the component draws.** React calls the snapshot function every time the source reports a change, and renders the component only when the result differs from the last one. A snapshot that returns `Date.now() >= deadline` renders its component once, when the deadline passes.
- **Use one shared subscription for each source.** A hook that pairs `useState` with its own `setInterval` or event listener gives every component that calls it a separate timer and a separate render. Put the subscription in one file, shared by every caller.
- **A snapshot returns a primitive, or a value the source already holds.** A snapshot that builds a new object or array never equals the one before it, and React re-renders in a loop until it throws. To read two fields, call the hook twice.
- **An event handler that needs the current value reads it when it runs.** It doesn't subscribe.

The file that owns a subscription keeps a set of listeners in module scope, and often a timer. That is one of the two exceptions to the rule against module-level state (see [State Placement](react-state-and-hooks.md#state-placement)), on these conditions:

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

### Subscribe Where It's Drawn

- **The component that draws a changing value is the one that subscribes to it.** It calls the hook, reads the context or reads the store itself (see [Decomposition](react-components.md#decomposition)). Don't hold the value in an ancestor and pass it down. Every component it passes through re-renders with it.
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

### Contexts and Stores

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

`CartProductIdsContext`, `useCartActions` and `useCartProductIds` follow the shape of `RecorderContext` and `useRecorder` in [State Placement](react-state-and-hooks.md#state-placement).

### List Rows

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

### State Updates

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

### Tree Shape

React keeps a component's state only while the same component type sits at the same place in the tree with the same key. Anything else is a remount.

- **Declare every component at the top level of a module.** A component declared inside another component is a new type on every render, so React unmounts the old one and mounts the new one each time, and its state is lost.
- **Keep the tree the same shape in every state, and change props instead of wrappers.** Putting a wrapper around a child in one state and not in another remounts the child each time the state flips.
- **Put `<Suspense>` around only what waits.** Everything inside a boundary is hidden while its fallback shows, and its layout effects are torn down. On first load, a component inside the boundary is rendered, thrown away and rendered again once the data arrives.
- **Wrap an update that can suspend in a transition** (see [Stable Promises](react-state-and-hooks.md#stable-promises)). React then keeps the current content on screen and skips the fallback.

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

### What the Compiler Doesn't Do

The React Compiler works on one component at a time, and skips any component it can't prove is safe to change. A skipped component still works. It just isn't memoized, and nothing fails to tell you. So with the compiler turned on:

- **Never disable a `react-hooks` lint rule.** The compiler skips every component that contains an `eslint-disable` comment for one.
- **Give each component a PascalCase name and its own `const`.** The compiler skips a component returned from a factory function, and one with a lowercase name, without reporting either.
- **Follow the rules it checks for.** Don't read or write `ref.current` while rendering, don't change a value after it's been used in JSX, don't call a state setter in the body of a component, and call hooks at the top level. Each of these makes the compiler skip the component. The `react-hooks` lint preset reports them (see [Suggested Lint Rules for React](react-lint.md#suggested-lint-rules-for-react)).
- **Don't change props or state in place.** The compiler doesn't catch every case, and the cached output then shows old data.
- **Still write `memo()`** for list rows and for components that receive `...rest` props (see [List Rows](#list-rows) and [Subscribe Where It's Drawn](#subscribe-where-its-drawn)).

One thing the compiler does make unnecessary: moving state out of a component only to protect its siblings. A component that sits next to changing state, and receives none of it, is skipped without any restructuring. What's left to fix is the component that holds the state, and every component the changing value is passed to.
