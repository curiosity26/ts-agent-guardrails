# React render containment: findings

The research behind the Rendering section of the guide, written before that section existed. Section 8 lists the rules as first drafted, and how the places they collided with the skill were settled. The guide holds the current rules.

## Summary

The question: if every value that can be memoized is memoized, by the React Compiler or by hand, what code still renders more than it needs to?

1. **React runs a component function for one of four reasons**, and the list is closed: it mounted, its parent handed it a new props object, an update was scheduled on it (state, store, transition), or a context it read has a new value. Section 1 traces each to the reconciler source.
2. **Memoization only addresses the second reason.** What remains is a design problem, and it breaks into five questions about any piece of changing data: does it change more often than the screen does (rate), do components that don't draw it subscribe to it (width), does it travel through components that don't draw it (path), did only its reference change (identity), and did one change take several render passes (sequence). A sixth, lifetime, covers remounts.
3. **The React Compiler is not `memo()`.** It keeps element objects identical when their inputs are identical. It does not compare props. Three measured gaps follow from that: elements created in a loop, `...rest` props, and components the compiler silently skips. List rows still need `memo()` under the compiler.
4. **A per-second `useNow` hook, measured** over 60 seconds with 20 rows: 1,200 row renders and 60 renders each of the page, header, list and clock. With one shared clock and a snapshot only as fine as what each component draws: 2 renders total.
5. **Composition is not a fix on its own.** Passing a changing element down as `children` from the component that owns the state re-runs every wrapper in the chain, exactly like prop drilling.
6. **Five places in the skill collided with these rules** when this was written, including the `RecorderProvider` example, which puts state and actions in one context. Section 8.2 says how each was settled.

## Scope and method

**Source read.** React 19.3.1 (tag `v19.3.1`), `packages/react-reconciler/src`. On the name: the reconciler is called Fiber. Fabric is the React Native host renderer that plugs into the same reconciler. I read both. Sections 1 to 6 apply to React DOM and React Native alike; section 7 covers what Fabric adds.

**Measurement.** 29 scenario groups (79 variants, most as a bad and good pair, a few as controls), run on `react-dom` 19.3.1 in jsdom (development build, no StrictMode). Every variant ran twice: once with no memoization at all, and once through `babel-plugin-react-compiler` 1.0.0. A counter in each component body records how many times the function ran. "Commits" is the number of render passes React committed.

**Limits.**

- The numbers are counts, not milliseconds. They show which components run, not how long they take.
- Each timer callback and each resolved request is delivered as its own task, which is how a browser delivers them. Two timers due in the same millisecond can share a render pass in practice, so "1,260 commits" for 21 independent timers is the upper bound.
- Nothing was measured on React Native. The Fabric claims in section 7 come from reading the renderer.
- The "No memoization" column has no `useCallback`, so fixes that depend on a stable handler only show in the compiler column. Two scenarios (S09, S13) add a hand-written `useCallback` variant to confirm that manual memoization gives the same counts as the compiler.

These are recorded results. The harness that produced them was not kept. Appendix A has the full tables, and Appendix C describes the harness.

## 1. How Fiber decides to run a component

Every update starts at the root and walks down. For each fiber, `beginWork` decides whether to call the component function or skip it. All paths below are in `packages/react-reconciler/src`.

### The four reasons a component function runs

| # | Reason | The check | Source |
|---|---|---|---|
| 1 | **It mounted.** No previous fiber exists for this position, key and type. | `current === null` | `ReactFiberBeginWork.js:4296`; reuse rule in `ReactChildFiber.js:580` (`current.elementType === elementType`) and `:1703` (`child.key === key`) |
| 2 | **Its parent produced a new props object.** | `current.memoizedProps !== workInProgress.pendingProps`, a reference comparison | `ReactFiberBeginWork.js:4251-4262` |
| 3 | **An update is scheduled on it.** | `current.lanes` overlaps the lanes being rendered | `ReactFiberBeginWork.js:3945-3948` |
| 4 | **A context it read last time has a new value.** | `Object.is` on each context dependency | `ReactFiberBeginWork.js:3951-3953`, `ReactFiberNewContext.js:515-537` |

Details that matter for the rules:

- **Reason 2 compares the props object, not the props.** `pendingProps` is `element.props` from the element the parent returned (`ReactChildFiber.js:502`, `useFiber(current, element.props)`). A parent that re-runs and writes `<Child a={1} />` again creates a new element, so the child runs even though `a` is unchanged. Two things can stop that. `memo()` swaps the reference check for a shallow `Object.is` comparison of each prop (`ReactFiberBeginWork.js:560`). Or the parent returns the *same element object* as last time, which is what the compiler arranges.
- **Reason 3 is set by**: `useState` and `useReducer` dispatch, a `useSyncExternalStore` snapshot change, the pending flag of `useTransition`, `useActionState`, `useOptimistic`, the follow-up render of `useDeferredValue`, and the retry after a promise read by `use()` settles.
- **Reason 4 has no selector.** A consumer runs when the context value is not `Object.is`-equal to the one it read, whichever part of it the consumer uses. Propagation is lazy: when a subtree is about to be skipped, React walks up to find providers whose value changed, then walks down marking every consumer (`ReactFiberNewContext.js:411-513`, `:214-377`). So a context change passes straight through memoized and skipped ancestors.
- **The dependency list is rebuilt on every render** (`ReactFiberNewContext.js:539-551`). A component that returns before reading a context is not subscribed to it. S30 uses this.

### Ran, but stopped there

A component function can run and still not re-render its children. After the function returns, React reconciles children only if something actually changed (`ReactFiberBeginWork.js:1549-1552`): the props object was new, a state hook produced a value that is not `Object.is`-equal to the old one (`ReactFiberHooks.js:1554`), a store snapshot changed (`:1775`), or a context changed (`:724-728`).

Three consequences, all measured in S18:

| Update | What runs | Why |
|---|---|---|
| `setState(sameValue)` on an idle component | Nothing | Eager bailout: the next state is computed at dispatch and compared (`ReactFiberHooks.js:3675-3707`) |
| `setState(sameValue)` right after a real change | The owner once, no children | The eager path needs both copies of the fiber to be idle; one is not until the next render clears it |
| `dispatch(action)` where the reducer returns the same state | The owner every time, no children | `dispatchReducerAction` has no eager path (`ReactFiberHooks.js:3583-3624`) |
| `setState({ ...equalContent })` | The owner and every child that receives it | A new reference is a new value |

### What an external store adds

`useSyncExternalStore` calls `getSnapshot` on every store notification and schedules a render only if the result is not `Object.is`-equal to the last one (`ReactFiberHooks.js:1884-1911`). That makes the snapshot function a selector: return a boolean and the component renders when the boolean flips, however often the store notifies. Two costs come with it. Store updates always render synchronously (`:1913-1918`), so they cannot be part of a transition. And a snapshot that builds a new object is never equal to the previous one, which loops until React throws (S33).

### Batching and extra passes

- Updates made in the same task are batched into one render pass (`ReactFiberRootScheduler.js:259`). Updates on either side of an `await` that waits on real I/O are in different tasks and render separately (S12).
- An update made in a layout effect is rendered synchronously before the browser paints (`ReactFiberWorkLoop.js:4400-4401`). An update made in a passive effect is a second pass after the first one commits. Either way one change costs two passes (S11).
- `startTransition` from `useTransition` schedules two updates on the component that holds the hook: pending on, then pending off with the new state (`ReactFiberHooks.js:3162`, `:3196-3208`). That component runs twice per transition (S20).

### What a wasted render costs after the function returns

When a component function runs, every host element it returns has a new props object. On React DOM each of those is marked for a commit-time prop diff (`ReactFiberCompleteWork.js:474-481`), whether or not anything differs. On Fabric the diff runs during render and a real difference clones every ancestor up to the root (section 7).

## 2. What memoization covers, and where it stops

### What it covers

The compiler caches each JSX element against the values it reads. If those are unchanged, the parent returns the identical element, reason 2 is false, and the child is skipped without any `memo()`. Control scenario S14 confirms it: a toggle next to an unrelated `<ExpensiveTree />` re-ran the tree 10 times with no memoization and 0 times under the compiler, with no change to how the code is arranged.

So the classic advice "move state down so siblings don't re-render" is no longer about the siblings. Under the compiler the cost that's left is the state owner itself and everything that actually receives the changing value.

### Where it stops

**Elements created in a loop.** The compiler caches the whole `items.map(...)` result as one unit. When any value the callback reads changes, every element in the list is recreated. Each row then gets a new props object and runs, even if its own props are equal. Measured in S08: passing each row `isSelected` instead of `selectedId` still ran all 100 rows under the compiler. Only `memo(Row)` brought it to 2.

**Rest and spread props.** `const { label, ...rest } = props` makes `rest` depend on the whole props object, which is new on every render. The element built from `{...rest}` is recreated every time. Measured in S19: the child ran 10 of 10 times under the compiler, and 0 times when it was wrapped in `memo()` or given explicit props.

**Components the compiler skips.** It compiles per component and skips any it cannot prove safe, mostly without stopping the build. Section 6 lists the skips I reproduced. Two are silent, with no diagnostic at all.

**Values with no stable source.** A library hook that builds a new object on every call (S23) invalidates everything downstream of it, however well the rest is memoized.

**Values that really changed.** No memoization helps when the value is different. This is the largest group, and it's what sections 3 and 4 are about.

## 3. The cause matrix

Each row is a channel a change can travel through. Each column is a question to ask about it. A cell names the pattern that fails that question and the scenario that measures it. Section 4 has the code for each.

| | Rate: changes more often than the screen | Width: subscribers that don't draw it | Path: travels through non-users | Identity: same content, new reference | Sequence: one change, several passes |
|---|---|---|---|---|---|
| **Component state** | State finer than what's drawn (S06). State that's never drawn (S22). One timer per caller (S01) | State held above its only reader (S02). Hook bundles fast and slow values (S04) | Prop drilling (S03). Children built by the state owner (S03) | Equal data set as a new object (S16, S18). Update clones every item (S10) | State set from an effect (S11). Updates split by awaits (S12). No-op reducer dispatch (S18) |
| **Context** | Fast-changing value in a context (no selector exists) | One context for unrelated fields, or for state plus actions (S05) | Context read before an early return (S30) | Provider value rebuilt each render (fixed by memoization) | "Has mounted" flag flipped in an effect (S28) |
| **External store** | Snapshot finer than what's drawn (S01, S06) | Whole-state subscription (S07) | Subscribe in a parent, pass down (same as S03) | Selector builds an object (S33, throws) | Store updates are always synchronous and can't join a transition |
| **Props and elements** | Inherited from the source | Collection-level prop given to every item (S08) | Prop wider than what the child draws (S32). Rest and spread (S19) | Per-item closures in a loop (S09). Handler closes over the state it updates (S13). Unstable hook result (S23) | None of its own |
| **Transitions and Suspense** | None of its own | Pending flag held in a container (S20) | Boundary wraps more than what waits (S26) | Promise created during render (already in the skill) | Suspending update outside a transition (S26) |

**Lifetime** sits outside the grid because it is a remount, not a re-render: keys built from changing data or from the index (S17a), components declared during render (S17b), a wrapper whose type changes around the same child (S17c), and siblings inside a Suspense boundary on first load (S26m).

## 4. Catalog

Examples follow the skill's code style but leave out doc comments and imports to stay short. Counts are from the compiler column unless noted. Full tables are in Appendix A.

### 4.1 Rate

#### R1. State finer than what is drawn

A component should render when its output changes. A per-second ISO timestamp feeding a clock that shows hours and minutes changes 60 times for each change on screen.

Don't:

```tsx
// useNow.ts
export const useNow = (): string => {
	const [now, setNow] = useState(() => new Date().toISOString())

	useEffect(() => {
		const id = setInterval(() => {
			setNow(new Date().toISOString())
		}, 1000)

		return () => {
			clearInterval(id)
		}
	}, [])

	return now
}

// TaskPage.tsx
export const TaskPage: FC = () => {
	const now = useNow()

	return (
		<>
			<Header now={now} />
			<TaskList tasks={tasks} now={now} />
			<Footer />
		</>
	)
}
```

Do:

```ts
// clock.ts: one timer for the app, started by the first subscriber
const listeners = new Set<() => void>()
let timer: ReturnType<typeof setInterval> | undefined

export const subscribeToClock = (onTick: () => void): (() => void) => {
	listeners.add(onTick)
	timer ??= setInterval(() => {
		for (const listener of listeners) listener()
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
// useClockBucket.ts: the caller renders once per bucket, not once per tick
export const useClockBucket = (bucketMs: number): number =>
	useSyncExternalStore(subscribeToClock, () => Math.floor(Date.now() / bucketMs))

// useIsPast.ts: the caller renders once, when the deadline passes
export const useIsPast = (deadline: string): boolean =>
	useSyncExternalStore(subscribeToClock, () => Date.now() >= Date.parse(deadline))
```

```tsx
export const Clock: FC = () => {
	const minute = useClockBucket(60_000)

	return <time>{formatTime(minute * 60_000)}</time>
}

export const TaskRow: FC<TaskRowProps> = ({ task }) => {
	const isOverdue = useIsPast(task.dueAt)

	return <li className={isOverdue ? 'overdue' : undefined}>{task.title}</li>
}
```

A handler that needs the time calls `Date.now()` when it runs. It doesn't subscribe to anything.

| 60 ticks, 20 rows | Page | Header | Clock | TaskList | TaskRow | Timers | Commits |
|---|---|---|---|---|---|---|---|
| Hook at the top, value drilled | 60 | 60 | 60 | 60 | 1,200 | 1 | 60 |
| Same state hook called in each leaf | 0 | 0 | 60 | 0 | 1,200 | 21 | 1,260 |
| Shared clock, coarse snapshot | 0 | 0 | 1 | 0 | 1 | 1 | 2 |

The middle row is the fix most people reach for, and it is worse in one way: every caller of a `useState` plus `setInterval` hook gets its own timer and its own render pass. Containment and rate are separate problems. Server rendering needs the third argument to `useSyncExternalStore`.

The same shape applies to scroll, pointer, resize, sockets and upload progress. Scroll, measured over 100 events that cross a threshold once (S06):

```tsx
// Don't: 100 renders
const [scrollY, setScrollY] = useState(0)
// ... onScroll: setScrollY(window.scrollY)
const isRaised = scrollY > 8

// Do: 1 render
const isRaised = useSyncExternalStore(subscribeToScroll, () => window.scrollY > 8)
```

Storing the boolean in state (`setIsRaised(window.scrollY > 8)`) also works, at 2 runs instead of 1, because of the after-a-change case in section 1.

#### R2. State that is never drawn

A value read only in handlers or effects doesn't belong in state. Setting it renders the component for no visible change.

Don't:

```tsx
const [lastPointer, setLastPointer] = useState({ x: 0, y: 0 })

// onMouseMove: setLastPointer({ x: event.clientX, y: event.clientY })
// onClick:     setDistance(Math.abs(event.clientX - lastPointer.x))
```

Do:

```tsx
const lastPointerRef = useRef({ x: 0, y: 0 })

// onMouseMove: lastPointerRef.current = { x: event.clientX, y: event.clientY }
// onClick:     setDistance(Math.abs(event.clientX - lastPointerRef.current.x))
```

S22, 50 mouse moves: 50 renders in state, 0 in a ref. The same applies to timer ids, "already tracked" flags, previous values and handles to imperative objects.

#### R3. Visual effects that don't need React

Hover styles, scroll-linked shadows, drag-follow and progress animation can skip rendering entirely: CSS where it can express the effect, otherwise a ref and a direct DOM write. S06's ref variant did 0 renders for 100 scroll events. On React Native the equivalent is an animated or shared value driven off the JS thread.

### 4.2 Width

#### W1. State held above its only reader

Don't:

```tsx
export const Chat: FC = () => {
	const [draft, setDraft] = useState('')

	return (
		<>
			<MessageList messages={messages} />
			<Composer draft={draft} onDraftChange={setDraft} onSend={() => send(draft)} />
		</>
	)
}
```

Do:

```tsx
export const Chat: FC = () => (
	<>
		<MessageList messages={messages} />
		<Composer onSend={send} />
	</>
)

export const Composer: FC<ComposerProps> = ({ onSend }) => {
	const [draft, setDraft] = useState('')
	// ...
}
```

S02, 10 keystrokes, 30 messages: lifted, `Chat` ran 10 times. With no memoization so did `MessageList`, and the 30 messages ran 300 times between them. Owned by the composer, `Chat` ran 0 times. If the text is only needed on submit, an uncontrolled input read through a form action renders nothing while typing: 0 runs.

#### W2. A hook that bundles values with different change rates

Every component that calls a hook subscribes to every piece of state inside it, including state it never reads from the result.

Don't:

```ts
export const useSession = (): UseSessionResult => {
	const [user] = useState(loadUser)
	const now = useNow()

	return { user, now, isExpired: now >= user.expiresAt }
}

// UserName only reads `user`, and still renders every second
const { user } = useSession()
```

Do:

```ts
export const useUser = (): User => { /* ... */ }
export const useIsSessionExpired = (): boolean => useIsPast(useUser().expiresAt)
```

S04, 60 ticks: bundled, `UserName` ran 60 times and `ExpiryBanner` 60 times, on two timers. Split, both ran 0 times.

#### W3. One context for values that change separately

Don't:

```tsx
const value = useMemo(() => ({ items, isOpen, addItem, toggle }), [items, isOpen])

return <CartContext value={value}>{children}</CartContext>
```

Do:

```tsx
const actions = useMemo(() => ({ addItem, toggle }), [])

return (
	<CartActionsContext value={actions}>
		<CartItemsContext value={items}>
			<CartOpenContext value={isOpen}>{children}</CartOpenContext>
		</CartItemsContext>
	</CartActionsContext>
)
```

S05, 50 product cards each with an add button, add one item then toggle the drawer:

| | AddButton | CartBadge | CartDrawer |
|---|---|---|---|
| One context | 100 | 2 | 2 |
| Split | 0 | 1 | 1 |

The 100 is every add button running twice. They only call `addItem`, which never changes. Actions are the clearest split because they are stable for the life of the provider. A value that changes many times a second doesn't belong in a context at all, because context has no selector. Use a store (R1).

#### W4. Subscribing to a whole store

Don't:

```ts
const state = useSyncExternalStore(store.subscribe, store.getState)
const filter = state.filter
```

Do:

```ts
const filter = useSyncExternalStore(store.subscribe, () => store.getState().filter)
const isOverLimit = useSyncExternalStore(store.subscribe, () => store.getState().count >= 5)
```

S07, 10 increments of an unrelated field: whole state, 10 renders of each subscriber. Selected, 0 for the filter label and 1 for the derived boolean (when it flipped).

#### W5. A collection-level value given to every item

Don't:

```tsx
{items.map((item) => (
	<Row key={item.id} item={item} selectedId={selectedId} onSelect={setSelectedId} />
))}
```

Do, when the list owns the selection:

```tsx
// Row is memo(); each row gets its own answer
{items.map((item) => (
	<Row key={item.id} item={item} isSelected={item.id === selectedId} onSelect={setSelectedId} />
))}
```

Do, when it doesn't have to:

```tsx
export const Row: FC<RowProps> = ({ item }) => {
	const isSelected = useIsSelected(item.id) // store snapshot: selectedId === id
	// ...
}
```

S08, 100 rows, select a different row:

| | List | Row |
|---|---|---|
| `selectedId` to every row | 1 | 100 |
| `selectedId` to `memo(Row)` | 1 | 100 |
| `isSelected`, plain `Row` | 1 | 100 |
| `isSelected`, `memo(Row)` | 1 | 2 |
| Row subscribes | 0 | 2 |

Row three is the compiler gap from section 2. The same pattern covers `hoveredId`, `activeIndex`, `now`, and passing the whole `items` array to each row.

#### W6. Reading context before an early return

`use()` may be called after a return. A component that returns first is not subscribed.

Don't:

```tsx
const theme = useContext(ThemeContext)

if (!isOpen) {
	return null
}
```

Do:

```tsx
if (!isOpen) {
	return null
}

const theme = use(ThemeContext)
```

S30, 50 tooltips with one open, theme toggled once: 50 runs against 1.

#### W7. Pending flags held in a container

Don't:

```tsx
export const Tabs: FC = () => {
	const [tab, setTab] = useState<TabId>('a')
	const [isPending, startTransition] = useTransition()
	// Tabs and everything that receives isPending run twice per switch
}
```

Do:

```tsx
export const TabButton: FC<TabButtonProps> = ({ onSelect }) => {
	const [isPending, startTransition] = useTransition()

	return (
		<button aria-busy={isPending} onClick={() => startTransition(onSelect)}>
			{/* ... */}
		</button>
	)
}
```

S20, one tab switch: in the container, `Tabs` ran 2 times and `Sidebar` 2. In the button, `Tabs` ran 1 time and `Sidebar` 0. The same goes for `useFormStatus`: React implements it as a context read (`ReactFiberHooks.js:3473-3475`) whose provider is the form (`ReactFiberNewContext.js:454-476`), so every component that calls it runs when the form's status changes. Call it in the submit button.

### 4.3 Path

#### P1. Prop drilling, and P2. children built by the state owner

Both re-run every component between the state and the leaf. The second surprises people: when the innermost element changes, each element that contains it is recreated, so every wrapper receives new `children`.

Don't:

```tsx
// P1
<Layout count={count} /> // -> <Panel count> -> <Toolbar count> -> <Badge count>

// P2: same cost
<Layout>
	<Panel>
		<Toolbar>
			<Badge count={count} />
		</Toolbar>
	</Panel>
</Layout>
```

Do:

```tsx
export const Badge: FC = () => {
	const count = useCount() // context or store, read by the component that draws it

	return <b>{count}</b>
}
```

S03, 10 increments:

| | App | Layout | Panel | Toolbar | Badge |
|---|---|---|---|---|---|
| Drilled | 10 | 10 | 10 | 10 | 10 |
| Children built by `App` | 10 | 10 | 10 | 10 | 10 |
| Leaf subscribes | 0 | 0 | 0 | 0 | 10 |

In the last row the provider component that holds the count also ran 10 times. Its children did not.

Composition does help in the other direction: a stateful wrapper that takes `children` doesn't re-run them, because the elements were created by a component that didn't render. The rule is about where the state lives relative to the elements, not about using `children`.

#### P3. A prop wider than what the child draws

Don't:

```tsx
<Avatar user={user} /> // user.lastSeenAt updates every few seconds
```

Do:

```tsx
<Avatar avatarUrl={user.avatarUrl} />
```

S32, 10 presence updates: 10 runs of `Avatar` against 0.

#### P4. Rest and spread

Don't:

```tsx
export const Field: FC<FieldProps> = ({ label, ...rest }) => (
	<label>
		{label}
		<Input {...rest} />
	</label>
)
```

Do: name the props you forward, or wrap the receiving component in `memo()`.

S19, 10 label changes: `Input` ran 10 times with `...rest`, 0 with either fix.

### 4.4 Identity

#### I1. Equal data, new reference

Don't:

```ts
setStatus(await fetchStatus()) // deep-equal to what's on screen, new object every poll
```

Do:

```ts
const next = await fetchStatus()
setStatus((prev) => (isSameStatus(prev, next) ? prev : next))
```

S16, 10 polls with unchanged data: 10 renders of the owner and every child, against 0. Returning `prev` from the updater takes the eager path in section 1, so nothing is scheduled. Data libraries call this structural sharing. Where a library offers it, keep it on.

#### I2. An update that replaces more than it changes

Don't:

```ts
setItems((prev) => prev.map((item) => ({ ...item, done: item.id === id ? !item.done : item.done })))
```

Do:

```ts
setItems((prev) => prev.map((item) => (item.id === id ? { ...item, done: !item.done } : item)))
```

S10, one of 100 toggled, rows are `memo()`: 100 row runs against 1.

#### I3. Closures and objects created per item

Don't:

```tsx
{items.map((item) => (
	<Row key={item.id} item={item} onToggle={() => toggle(item.id)} />
))}
```

Do:

```tsx
{items.map((item) => (
	<Row key={item.id} item={item} onToggle={toggle} /> // Row calls onToggle(item.id)
))}
```

S09: 100 row runs against 1, with the compiler and with a hand-written `useCallback`. The same goes for `style={{ ... }}` and any other object or array literal built inside the callback.

#### I4. A handler that closes over the state it updates

Don't:

```ts
const handleToggle = (id: string) => {
	setItems(toggleIn(items, id)) // a new function whenever items changes
}
```

Do:

```ts
const handleToggle = (id: string) => {
	setItems((prev) => toggleIn(prev, id)) // never changes
}
```

S13: 100 row runs against 1. `useCallback(fn, [items])` is the same bug written by hand. For handlers that must read state they don't set, the options are a reducer (dispatch is stable), a form action that reads `FormData`, or moving the state into the component that handles the event.

#### I5. A hook result with no stable identity

Don't:

```tsx
const params = useSearchParams() // a new object on every call, in some routers
return <Filters params={params} />
```

Do:

```tsx
const query = useSearchParams().get('q') ?? ''
return <Filters query={query} />
```

S23, 10 unrelated parent renders: `Filters` ran 10 times against 0. Take primitives out at the boundary with code you don't control.

#### I6. A selector that builds an object

```ts
// Don't: never equal to itself. React throws "Maximum update depth exceeded" (S33)
const name = useSyncExternalStore(subscribe, () => ({ first: getState().first, last: getState().last }))

// Do
const first = useSyncExternalStore(subscribe, () => getState().first)
const last = useSyncExternalStore(subscribe, () => getState().last)
```

### 4.5 Sequence

#### Q1. State set from an effect

Don't:

```tsx
const [fullName, setFullName] = useState('')

useEffect(() => {
	setFullName(`${first} ${last}`)
}, [first, last])
```

Do:

```tsx
const fullName = `${first} ${last}`
```

S11, 5 keystrokes:

| | Commits | Form | NameTag |
|---|---|---|---|
| One effect sets derived state | 10 | 10 | 5 |
| Two chained effects | 15 | 15 | 6 |
| Layout effect sets state | 10 | 10 | 10 |
| Computed during render | 5 | 5 | 5 |

Each link in an effect chain adds a full pass. The layout-effect row is the measure-then-position case. It can't be avoided when the DOM has to be measured, so keep it in the smallest component that needs the measurement.

#### Q2. Updates separated by awaits

Don't:

```ts
setStatus('loading')
for (const id of ids) {
	const row = await fetchRow(id)
	setRows((prev) => [...prev, row])
}
setStatus('done')
```

Do, unless showing rows as they arrive is the point:

```ts
setResult({ status: 'loading', rows: [] })
const rows = await Promise.all(ids.map(fetchRow))
setResult({ status: 'done', rows })
```

S12, 10 requests: 11 commits against 2.

#### Q3. A "has mounted" flag flipped in an effect

Don't:

```tsx
const [isClient, setIsClient] = useState(false)

useEffect(() => {
	setIsClient(true)
}, [])

return <ClientContext value={isClient}>{children}</ClientContext>
```

Do:

```ts
export const useIsClient = (): boolean =>
	useSyncExternalStore(subscribeToNothing, () => true, () => false)
```

S28, 50 leaves on first load: every consumer ran twice (100) against once (50).

#### Q4. A reducer dispatched with nothing to do

`useReducer` runs the owner on every dispatch, even when the reducer returns the same state (section 1). S18: 5 no-op dispatches ran the owner 5 times. Guard at the call site when a source dispatches often, such as a scroll or socket handler.

#### Q5. A suspending update outside a transition, behind a wide boundary

Don't:

```tsx
<button onClick={() => setFeedId(next)} />
<Suspense fallback={<Spinner />}>
	<Sidebar />
	<Feed id={feedId} />
</Suspense>
```

Do:

```tsx
<NextButton onNext={() => setFeedId(next)} /> {/* wraps the update in a transition */}
<Sidebar />
<Suspense fallback={<Spinner />}>
	<Feed id={feedId} />
</Suspense>
```

S26, switch feed after the first load:

| | Commits | Fallback shown | Sidebar layout effects torn down |
|---|---|---|---|
| Wide boundary, no transition | 3 | Yes | Yes, then re-run |
| Tight boundary, no transition | 3 | Yes | No |
| Update in a transition | 2 | No | No |

Memoization keeps `Sidebar`'s function from running, but React still hides everything inside a boundary that falls back, and hiding runs layout-effect cleanup.

### 4.6 Lifetime

A remount throws away state, re-runs every effect and rebuilds the DOM. It costs more than any re-render.

#### L1. Keys

```tsx
// Don't: every row remounts when version changes
<Row key={`${item.id}-${version}`} />

// Don't: prepending shifts every index, so every row gets another row's props
<Row key={index} />

// Do
<Row key={item.id} />
```

S17a, 20 rows, 5 updates: a key with changing data mounted 100 rows. Index keys with a prepend ran 105 rows where id keys ran 5.

#### L2. Components declared during render

```tsx
// Don't: Inner is a new type each render, so it remounts and loses its state
export const Parent: FC = () => {
	const Inner: FC = () => { /* ... */ }

	return <Inner />
}

// Do: declare Inner once, at module scope
const Inner: FC = () => { /* ... */ }

export const Parent: FC = () => {
	return <Inner />
}
```

S17b: 5 parent updates, 5 mounts. The compiler also refuses to compile `Parent` when `Inner` calls a hook.

#### L3. A wrapper whose type changes around the same child

```tsx
// Don't: Content remounts on every flip
{isCompact ? <Content /> : <section><Content /></section>}

// Do: same tree, different props
<section className={isCompact ? 'compact' : undefined}>
	<Content />
</section>
```

S17c: 5 toggles, 5 mounts against 0.

#### L4. Siblings inside a Suspense boundary on first load

On first load, a component inside a boundary that falls back is rendered, discarded and rendered again. S26m: a `Sidebar` inside the boundary ran 3 times, and 1 time outside it. The compiler does not change this.

## 5. Patterns that came out fine

Worth recording so the skill doesn't ban them:

- **State beside an unrelated subtree** (S14). Under the compiler the subtree is skipped either way.
- **A provider component that takes `children`** (S03, S05). The provider runs. The children don't, unless they consume the context.
- **`setState` with the same primitive** (S18). Free on an idle component.
- **Unrelated state in a component that renders a list** (S17a, stable keys). The compiler caches the whole `map` result when nothing it reads has changed: 0 row runs.

## 6. When the compiler opts out

I compiled 18 probe components with `babel-plugin-react-compiler` 1.0.0 and `panicThreshold: 'none'`. A skipped component still works. It just runs unmemoized, and so does everything it would have kept stable.

| Pattern | Result | Diagnostic |
|---|---|---|
| Plain component | Compiled | |
| `memo(() => ...)` written inline | Compiled | |
| Reads `ref.current` during render | Skipped | "Cannot access refs during render" |
| Writes `ref.current` during render (the "latest value" ref) | Skipped | Same |
| Mutates a value after it was used in JSX | Skipped | "This value cannot be modified" |
| Calls `setState` unconditionally during render | Skipped | "Calling setState during render may trigger an infinite loop" |
| Declares a component that calls hooks inside another component | Skipped | "Hooks must be called at the top level" |
| Calls a hook conditionally | Skipped | "Hooks must always be called in a consistent order" |
| Contains `eslint-disable` for a `react-hooks` rule | Skipped | "skipped optimizing this component because one or more React ESLint rules were disabled" |
| `try` with `finally` and no `catch` | Skipped | Unsupported syntax |
| Increments a module variable during render | Skipped | Unsupported syntax |
| `'use no memo'` | Skipped | By request |
| Mutates a prop or a state value in place (`items.sort()`, `list.push(1)`) | **Compiled, no diagnostic** | None |
| Component returned from a factory, `const make = () => () => { ... }` | **Not compiled, no diagnostic** | None |
| Component with a lowercase name | **Not compiled, no diagnostic** | None |

Three findings beyond the table:

- **Suppressing a hooks lint rule turns off the compiler for that component.** One `eslint-disable-next-line react-hooks/exhaustive-deps` costs the whole component its memoization.
- **In-place mutation of a prop or state value was compiled without complaint.** The output caches on the array's identity, which a mutation doesn't change, so the screen can go stale. The compiler does not catch every rule it depends on.
- **The compiler caches impure reads.** A component that wrote `const now = Date.now()` in its body compiled to code that reads the clock once and returns the same element forever. This is a correctness bug, not a render-count one, and it is another reason time must come from a subscription (R1). `Math.random()` as a key was compiled without complaint too.

Because two of the skips are silent, compiler coverage has to be checked by lint (`eslint-plugin-react-hooks` with its compiler rules) and by naming convention. It can't be assumed.

## 7. React Native and Fabric

Everything above applies unchanged. Fabric uses the same reconciler, so the same components run for the same reasons. What differs is the cost of each wasted render.

- **Fabric is a persistent renderer** (`react-native-renderer/src/ReactFiberConfigFabric.js:481`). Native views are never edited in place. A change produces a new copy of the node.
- **Every host component returned by a component that ran is diffed during render**, in JavaScript, against its view config (`ReactFiberConfigFabric.js:492`, called from `ReactFiberCompleteWork.js:511`). If the diff is empty the old node is reused (`ReactFiberConfigFabric.js:507-510`). So a wasted render on Fabric costs one attribute diff per `View` and `Text` it returns, including style resolution.
- **A real change clones every ancestor up to the root.** A cloned node marks its parent as needing a clone (`ReactFiberCompleteWork.js:209-243`), the parent re-appends all of its children, and this repeats to the root, which hands the new tree to native (`ReactFiberConfigFabric.js:588-593`). One changed `Text` deep in a screen costs work proportional to its depth, on every commit.

For rule-writing that means: rate (4.1) matters more on React Native than on the web, and R3 (keep visual effects off the render path) matters most. Scroll offset, gesture position, keyboard height and animation progress should stay in animated or shared values. I have not measured any of this on a device.

## 8. Draft rules for the skill

### 8.1 Proposed rules

Written in the style of `core-rules-react.md`. Each cites its evidence.

**State**

1. State holds only what is drawn, at the resolution it is drawn. A value read only in handlers or effects is a ref. A value shown as a boolean or a bucket is stored as that boolean or bucket. (R1, R2)
2. A value that changes on its own (time, scroll, pointer, resize, a socket, progress) is read with `useSyncExternalStore`, through one shared subscription, with a snapshot that returns exactly what the caller draws. Never `useState` plus a timer or listener in a hook that more than one component calls. (R1)
3. Never read `Date.now()`, `new Date()` or `Math.random()` during render. (Section 6)
4. Never set state in an effect to mirror props or other state. Compute it during render. (Q1)
5. A state updater takes the previous value (`setX((prev) => ...)`), returns `prev` when nothing changed, and keeps the reference of every item it didn't change. (I1, I2, I4)
6. One user action is one render pass. Gather awaited results and set state once, unless showing partial results is the feature. (Q2)

**Subscriptions**

7. The component that draws a changing value is the one that subscribes to it. Don't hold it in an ancestor, don't pass it through components that don't draw it, and don't build `children` containing it from above. (W1, P1, P2)
8. A hook returns values that change together. A value on a different schedule is a different hook. (W2)
9. A context holds values that change together. Actions go in their own context, separate from the state they change. A value that changes many times a second doesn't go in a context. (W3)
10. A store selector returns a primitive or an existing reference, never a new object or array. (W4, I6)
11. Read a context after any early return, with `use()`. (W6)
12. `useTransition` and `useFormStatus` are called in the control that shows the pending state. (W7)

**Props and lists**

13. Pass a child the fields it draws, not the object that holds them. Name forwarded props, or wrap the receiver in `memo()` when forwarding `...rest`. (P3, P4)
14. A list row is a `memo()` component, with or without the compiler. (W5)
15. A list never gives every row a collection-level value such as `selectedId`. It gives each row its own answer (`isSelected`), or the row subscribes. (W5)
16. Don't create functions or objects per item inside `.map()`. Pass the id and one shared handler. (I3)
17. Take primitives out of any library hook result before passing it down. (I5)

**Tree shape**

18. Keys are stable ids. Never the index for a list that can reorder, and never built from data that changes. (L1)
19. Declare components at the top of a module, as PascalCase names. Not inside another component, and not returned from a factory. (L2, section 6)
20. Keep the element tree the same shape across states. Change props, not wrappers. (L3)
21. An update that can suspend goes in a transition. A Suspense boundary wraps only what waits. (Q5, L4)

**Tooling**

22. Never disable a `react-hooks` lint rule. It disables the compiler for that component. (Section 6)
23. Visual effects that track a continuous input (hover, scroll, drag, animation) don't go through React state. Use CSS, a ref with a direct write, or on React Native an animated value. (R3, section 7)

### 8.2 Where these collided with the skill, and what was decided

Each item is the collision as found, then how the guide settled it.

1. **The `RecorderProvider` example** in `references/react-state-and-hooks.md` builds one context value from `isRecording`, `start` and `stop`. By rule 9, every component that only calls `start` re-runs when `isRecording` flips. Either the example becomes two contexts, or the rule gets a threshold ("split when any consumer uses only the actions"). **Settled:** the threshold. The example keeps one context, because every component shown using it draws `isRecording`, and the guide says to split as soon as one component uses only the actions.
2. **"Never keep mutable state in module scope for UI."** Rule 2 needs a module-level listener set and timer handle. That is subscription bookkeeping for an outside source, not UI state, and the value itself is never stored. The guide already makes one exception for a data cache. This would be a second. The `no-module-state` lint rule is scoped to component and hook files, so a `clock.ts` module already passes. **Settled:** the guide adds the second exception, on three conditions.
3. **"A hook returns `Use<Domain>Result`."** Rules 2 and 8 push toward hooks that return one primitive (`useIsPast(): boolean`). That is fine if `type UseIsPastResult = boolean` satisfies the naming rule. If the rule expects an object, the two pull against each other, because a result object is what makes W2 easy to write. **Settled:** a hook that returns one primitive returns it directly, with no named type. The `hook-naming` lint rule allows that by default.
4. **"Memoization and the React Compiler"** says `useMemo` and `useCallback` can be left out under the compiler. True, and it should add that `memo()` cannot: rows and `...rest` receivers still need it (rule 14). **Settled:** the paragraph says so.
5. **The `ItemList` example** in `references/react-components.md` takes a `renderItem` function and calls it for every item on every list render. It is fine as a presentational helper, but it can't satisfy rules 14 to 16 on its own. Worth a note beside the example, or a `memo()` row in it. **Settled:** a note under the example.

One drafted rule changed on the way into the guide. Rule 11 said to read a context after an early return, with `use()`. The skill reads contexts through a `use<Thing>` hook, and a hook can't be called after a return. The guide says instead to move the read into a child that is only rendered when there is something to show.

### 8.3 What I'd leave out

- "Move state down so siblings don't re-render." Under the compiler the siblings are already skipped (S14). Rule 7 covers the part that still matters.
- "Wrap everything in `useMemo`." Already settled by the existing compiler paragraph.
- Any rule about StrictMode's double render. It is development-only and intended.

## Appendix A: full measurements

Each cell lists commits, then the number of times each component function ran. `X:mount` counts mounts. Components that don't appear ran 0 times.


**S01: useNow blast radius (20 task rows, clock shows HH:MM).** Action: 60 one-second ticks.

| Variant | No memoization | React Compiler |
|---|---|---|
| bad: hook at top, drilled | commits 60; Page 60, Header 60, Logo 60, Nav 60, Clock 60, TaskList 60, TaskRow 1200, Footer 60 | commits 60; Page 60, Header 60, Clock 60, TaskList 60, TaskRow 1200 |
| contained: state hook in leaf | commits 1260; Clock 60, TaskRow 1200; timers 21 | commits 1260; Clock 60, TaskRow 1200; timers 21 |
| good: store + coarse snapshot | commits 2; TaskRow 1, Clock 1 | commits 2; TaskRow 1, Clock 1 |

**S02: draft text held above the composer (30 messages).** Action: 10 keystrokes.

| Variant | No memoization | React Compiler |
|---|---|---|
| bad: draft lifted to Chat | commits 10; Chat 10, MessageList 10, Message 300, Composer 10 | commits 10; Chat 10, Composer 10 |
| good: composer owns draft | commits 10; Composer 10 | commits 10; Composer 10 |
| good: uncontrolled + form | commits 0 | commits 0 |

**S03: changing value routed through 3 intermediate components.** Action: 10 increments.

| Variant | No memoization | React Compiler |
|---|---|---|
| bad: prop drilling | commits 10; App 10, Layout 10, Panel 10, Toolbar 10, Heavy 10, Badge 10 | commits 10; App 10, Layout 10, Panel 10, Toolbar 10, Badge 10 |
| bad: children built by owner | commits 10; App 10, Layout 10, Panel 10, Toolbar 10, Heavy 10, Badge 10 | commits 10; App 10, Layout 10, Panel 10, Toolbar 10, Badge 10 |
| good: leaf subscribes | commits 10; CountProvider 10, Badge 10 | commits 10; CountProvider 10, Badge 10 |

**S04: hook bundling a per-second value with static ones.** Action: 60 one-second ticks.

| Variant | No memoization | React Compiler |
|---|---|---|
| bad: useSession returns all | commits 120; UserName 60, ExpiryBanner 60; timers 2 | commits 120; UserName 60, ExpiryBanner 60; timers 2 |
| good: one hook per rate | commits 0 | commits 0 |

**S05: cart context (50 product cards, each with an add button).** Action: add one item, then toggle the drawer.

| Variant | No memoization | React Compiler |
|---|---|---|
| bad: one context object | commits 2; CartProvider 2, CartBadge 2, CartDrawer 2, AddButton 100 | commits 2; CartProvider 2, CartBadge 2, CartDrawer 2, AddButton 100 |
| good: split by change rate | commits 2; CartProvider 2, CartBadge 1, CartDrawer 1 | commits 2; CartProvider 2, CartBadge 1, CartDrawer 1 |

**S06: scroll position vs. the boolean that is drawn.** Action: 100 scroll events crossing the threshold once.

| Variant | No memoization | React Compiler |
|---|---|---|
| bad: scrollY in state | commits 100; Header 100, Logo 100 | commits 100; Header 100 |
| ok: quantize before setState | commits 2; Header 2, Logo 1 | commits 2; Header 2 |
| good: store boolean snapshot | commits 1; Header 1, Logo 1 | commits 1; Header 1 |
| good: ref + DOM, no state | commits 0 | commits 0 |

**S07: external store subscription width.** Action: 10 increments of an unrelated field.

| Variant | No memoization | React Compiler |
|---|---|---|
| bad: subscribe to whole state | commits 10; FilterLabel 10, Counter 10 | commits 10; FilterLabel 10, Counter 10 |
| good: select slice / derived | commits 1; LimitBadge 1 | commits 1; LimitBadge 1 |

**S08: selection in a 100-row list.** Action: select a different row.

| Variant | No memoization | React Compiler |
|---|---|---|
| bad: selectedId to every row | commits 1; List 1, Row 100 | commits 1; List 1, Row 100 |
| bad: selectedId + memo(Row) | commits 1; List 1, Row 100 | commits 1; List 1, Row 100 |
| isSelected, plain Row | commits 1; List 1, Row 100 | commits 1; List 1, Row 100 |
| good: isSelected + memo(Row) | commits 1; List 1, Row 2 | commits 1; List 1, Row 2 |
| good: row subscribes | commits 1; Row 2 | commits 1; Row 2 |

**S09: per-row closure created inside map (memo rows).** Action: toggle one of 100 items.

| Variant | No memoization | React Compiler |
|---|---|---|
| `bad: onToggle={() => ...(id)}` | commits 1; List 1, Row 100 | commits 1; List 1, Row 100 |
| good: stable handler + id | commits 1; List 1, Row 100 | commits 1; List 1, Row 1 |
| good: same, manual useCallback | commits 1; List 1, Row 1 | commits 1; List 1, Row 1 |

**S10: immutable update of one item (memo rows).** Action: toggle one of 100 items.

| Variant | No memoization | React Compiler |
|---|---|---|
| bad: clone every item | commits 1; List 1, Row 100 | commits 1; List 1, Row 100 |
| good: replace only the changed | commits 1; List 1, Row 100 | commits 1; List 1, Row 1 |

**S11: state derived from state.** Action: 5 keystrokes.

| Variant | No memoization | React Compiler |
|---|---|---|
| bad: effect sets derived state | commits 10; Form 10, NameTag 10 | commits 10; Form 10, NameTag 5 |
| bad: chain of two effects | commits 15; Form 15, NameTag 11 | commits 15; Form 15, NameTag 6 |
| layout effect sets state | commits 10; Form 10, NameTag 10 | commits 10; Form 10, NameTag 10 |
| good: computed during render | commits 5; Form 5, NameTag 5 | commits 5; Form 5, NameTag 5 |

**S12: updates separated by awaits (10 requests).** Action: one load.

| Variant | No memoization | React Compiler |
|---|---|---|
| bad: setState after each await | commits 11; Loader 11, Results 11 | commits 11; Loader 11, Results 11 |
| good: one update per phase | commits 2; Loader 2, Results 2 | commits 2; Loader 2, Results 2 |

**S13: handler closes over the state it updates (memo rows).** Action: toggle one of 100 items.

| Variant | No memoization | React Compiler |
|---|---|---|
| bad: setItems(f(items)) | commits 1; List 1, Row 100 | commits 1; List 1, Row 100 |
| bad: same, useCallback([items]) | commits 1; List 1, Row 100 | commits 1; List 1, Row 100 |
| good: setItems(prev => f(prev)) | commits 1; List 1, Row 100 | commits 1; List 1, Row 1 |
| good: same, manual useCallback | commits 1; List 1, Row 1 | commits 1; List 1, Row 1 |

**S14: control: toggle beside an unrelated subtree.** Action: 10 toggles.

| Variant | No memoization | React Compiler |
|---|---|---|
| inline sibling | commits 10; Page 10, ExpensiveTree 10 | commits 10; Page 10 |
| stateful wrapper + children | commits 10; Disclosure 10 | commits 10; Disclosure 10 |

**S16: polling returns equal data with a new identity.** Action: 10 polls, data never changes.

| Variant | No memoization | React Compiler |
|---|---|---|
| bad: setState(fresh object) | commits 10; Poller 10, StatusView 10, NodeRow 20 | commits 10; Poller 10, StatusView 10, NodeRow 20 |
| good: keep previous if equal | commits 0 | commits 0 |

**S17a: keys (20 rows).** Action: 5 parent updates.

| Variant | No memoization | React Compiler |
|---|---|---|
| bad: key includes changing data | commits 5; List 5, Row 100, Row:mount 100 | commits 5; List 5, Row 100, Row:mount 100 |
| good: key is the item id | commits 5; List 5, Row 100 | commits 5; List 5 |
| bad: index key, prepend | commits 5; List 5, Row 105, Row:mount 5 | commits 5; List 5, Row 105, Row:mount 5 |
| good: id key, prepend | commits 5; List 5, Row 5, Row:mount 5 | commits 5; List 5, Row 5, Row:mount 5 |

**S17b: component declared during render.** Action: 5 parent updates.

| Variant | No memoization | React Compiler |
|---|---|---|
| bad: declared inside parent | commits 5; Parent 5, Inner 5, Inner:mount 5 | commits 5; Parent 5, Inner 5, Inner:mount 5 |
| good: declared at module top | commits 5; Parent 5, Inner 5 | commits 5; Parent 5, Inner 5 |

**S17c: wrapper element type flips around the same child.** Action: 5 layout toggles.

| Variant | No memoization | React Compiler |
|---|---|---|
| bad: conditional wrapper | commits 5; Page 5, Content 5, Content:mount 5 | commits 5; Page 5, Content 5, Content:mount 5 |
| good: same tree, class changes | commits 5; Page 5, Content 5 | commits 5; Page 5 |

**S18: no-op updates.** Action: 5 updates that do not change the value.

| Variant | No memoization | React Compiler |
|---|---|---|
| useState same primitive | commits 0 | commits 0 |
| useState same, after a change | commits 2; Owner 2, PlainChild 1 | commits 2; Owner 2, PlainChild 1 |
| useReducer returns same state | commits 5; Owner 5 | commits 5; Owner 5 |
| bad: equal but new object | commits 5; Owner 5, Child 5 | commits 5; Owner 5, Child 5 |
| good: updater returns prev | commits 0 | commits 0 |

**S19: rest/spread props (label changes, input props do not).** Action: 10 label changes.

| Variant | No memoization | React Compiler |
|---|---|---|
| `bad: {...rest} to plain child` | commits 10; Form 10, Field 10, Input 10 | commits 10; Form 10, Field 10, Input 10 |
| `good: {...rest} to memo child` | commits 10; Form 10, Field 10 | commits 10; Form 10, Field 10 |
| good: explicit props | commits 10; Form 10, Field 10, Input 10 | commits 10; Form 10, Field 10 |

**S20: transition pending flag placement.** Action: 1 tab switch inside a transition.

| Variant | No memoization | React Compiler |
|---|---|---|
| bad: useTransition in container | commits 2; Tabs 2, Sidebar 2, TabBody 2 | commits 2; Tabs 2, Sidebar 2, TabBody 1 |
| good: useTransition in leaf | commits 2; TabButton 2, Tabs 1, Sidebar 1, TabBody 1 | commits 2; TabButton 2, Tabs 1, TabBody 1 |

**S22: value only read in a handler.** Action: 50 mousemove events.

| Variant | No memoization | React Compiler |
|---|---|---|
| bad: kept in state | commits 50; Canvas 50, PlainChild 50 | commits 50; Canvas 50 |
| good: kept in a ref | commits 0 | commits 0 |

**S23: library hook returns a new object every call.** Action: 10 unrelated parent renders.

| Variant | No memoization | React Compiler |
|---|---|---|
| bad: pass the object down | commits 10; SearchPage 10, Filters 10 | commits 10; SearchPage 10, Filters 10 |
| good: pass the primitive | commits 10; SearchPage 10 | commits 10; SearchPage 10 |

**S26: an update that suspends (counts after the first load).** Action: switch feed, then data arrives.

| Variant | No memoization | React Compiler |
|---|---|---|
| bad: wide boundary, no transition | commits 3; Page 1, Sidebar 3, Feed 3, Fallback 1, Sidebar:layout-off 1, Fallback:shown 1, Sidebar:layout-on 1 | commits 3; Page 1, Feed 3, Fallback 1, Sidebar:layout-off 1, Fallback:shown 1, Sidebar:layout-on 1 |
| ok: tight boundary | commits 3; Page 1, Sidebar 1, Feed 3, Fallback 1, Fallback:shown 1 | commits 3; Page 1, Feed 3, Fallback 1, Fallback:shown 1 |
| good: update in a transition | commits 2; NextButton 3, Page 2, Sidebar 2, Feed 2, Fallback 1 | commits 2; NextButton 3, Page 2, Feed 2, Fallback 1 |

**S26m: initial mount under a Suspense boundary (mount counts).** Action: mount, then data arrives.

| Variant | No memoization | React Compiler |
|---|---|---|
| wide boundary | commits 3; Page 1, Sidebar 3, Feed 3, Fallback 1, Fallback:shown 1, Sidebar:layout-on 1 | commits 3; Page 1, Sidebar 3, Feed 3, Fallback 1, Fallback:shown 1, Sidebar:layout-on 1 |
| tight boundary | commits 3; Page 1, Sidebar 1, Feed 3, Fallback 1, Sidebar:layout-on 1, Fallback:shown 1 | commits 3; Page 1, Sidebar 1, Feed 3, Fallback 1, Sidebar:layout-on 1, Fallback:shown 1 |

**S28: "is client" flag flipped in an effect (50 leaves; mount counts).** Action: initial mount.

| Variant | No memoization | React Compiler |
|---|---|---|
| bad: effect + context | commits 2; App 2, Leaf 100 | commits 2; App 2, Leaf 100 |
| good: client snapshot | commits 1; App 1, Leaf 50 | commits 1; App 1, Leaf 50 |

**S30: context read before an early return (50 tooltips, 1 open).** Action: toggle theme once.

| Variant | No memoization | React Compiler |
|---|---|---|
| bad: useContext then return null | commits 1; ThemeProvider 1, Tooltip 50 | commits 1; ThemeProvider 1, Tooltip 50 |
| good: return null then use() | commits 1; ThemeProvider 1, Tooltip 1 | commits 1; ThemeProvider 1, Tooltip 1 |

**S32: prop wider than what the child draws.** Action: 10 presence updates (lastSeenAt only).

| Variant | No memoization | React Compiler |
|---|---|---|
| `bad: <Avatar user={user}>` | commits 10; Profile 10, Avatar 10 | commits 10; Profile 10, Avatar 10 |
| `good: <Avatar avatarUrl>` | commits 10; Profile 10, Avatar 10 | commits 10; Profile 10 |
| good: narrow + memo() | commits 10; Profile 10 | commits 10; Profile 10 |

**S33: store selector result identity.** Action: mount, then 5 unrelated store updates.

| Variant | No memoization | React Compiler |
|---|---|---|
| bad: selector builds an object | throws "Maximum update depth exceeded" | throws "Maximum update depth exceeded" |
| good: one primitive per hook | commits 0 | commits 0 |

In S26's transition row the fallback function ran once in a render React discarded. It was never shown.

Scenario numbers S15, S21, S24, S25, S27, S29 and S31 were folded into others while designing the set and are not missing data.

## Appendix B: source index

All paths under `packages/` in React 19.3.1.

| Claim | Location |
|---|---|
| Props reference check; early bailout | `react-reconciler/src/ReactFiberBeginWork.js:4250-4297` |
| Scheduled update or context change | `ReactFiberBeginWork.js:3939-3956` |
| Skipping a subtree; lazy context propagation on the way out | `ReactFiberBeginWork.js:3826-3865` |
| `memo()` shallow comparison | `ReactFiberBeginWork.js:479-545`, `:547-618`; `shared/shallowEqual.js` |
| Function ran but children skipped | `ReactFiberBeginWork.js:1549-1552`; `ReactFiberHooks.js:908-927` |
| Provider does no eager propagation | `ReactFiberBeginWork.js:3719-3744` |
| Context: find changed providers, mark consumers | `ReactFiberNewContext.js:411-513`, `:214-377` |
| Context: `Object.is` per dependency | `ReactFiberNewContext.js:515-537` |
| Context: dependency list rebuilt each render | `ReactFiberNewContext.js:539-551`, `:580-626` |
| Form status is a context | `ReactFiberNewContext.js:454-476` |
| `setState` eager bailout and its condition | `ReactFiberHooks.js:3656-3726` |
| `useReducer` dispatch has no eager bailout | `ReactFiberHooks.js:3583-3624` |
| State hook marks an update only if the value changed | `ReactFiberHooks.js:1554-1555` |
| Context re-check after hooks run | `ReactFiberHooks.js:714-731` |
| Store: snapshot comparison, sync re-render | `ReactFiberHooks.js:1739-1833`, `:1884-1918` |
| Deferred value: reuse old, schedule follow-up | `ReactFiberHooks.js:3056-3109` |
| Transition: pending on, then off | `ReactFiberHooks.js:3117-3262` |
| Render-phase update loop, limit 25 | `ReactFiberHooks.js:295`, `:791-857` |
| Fiber reuse needs same key and type | `ReactChildFiber.js:502-509`, `:580-650`, `:1703-1800` |
| Update lanes bubble to the root | `ReactFiberConcurrentUpdates.js` (`markUpdateLaneFromFiberToRoot`) |
| Batching per task | `ReactFiberRootScheduler.js:259` |
| Layout-effect updates flushed before paint | `ReactFiberWorkLoop.js:4400-4401` |
| Nested update limit 50 | `ReactFiberWorkLoop.js:751` |
| DOM: new props object marks a commit-time update | `ReactFiberCompleteWork.js:471-481` |
| Fabric: persistent; diff during render; reuse if empty | `react-native-renderer/src/ReactFiberConfigFabric.js:481-536` |
| Fabric: a clone forces ancestor clones | `ReactFiberCompleteWork.js:209-243`, `:483-546` |
| Fabric: new root child set handed to native | `ReactFiberConfigFabric.js:588-593` |

## Appendix C: the harness

The harness that produced the measurements was not kept. It was a scratch folder holding:

- `scenarios/*.jsx`: the bad and good variants, one file per group (`a-frequency`, `b-breadth`, `c-path`, `d-lists`, `e-sequencing`), plus `z-probes.jsx` for section 6.
- `build.mjs`: compiles each file twice, plain and through the React Compiler, and writes what the compiler skipped to `out/compile-report.json`.
- `run.mjs`: mounts each variant in jsdom, drives one interaction, writes `out/results.json`.

It needed `react` and `react-dom` 19.3.1, `babel-plugin-react-compiler` 1.0.0, `@babel/core`, `@babel/preset-react` and `jsdom`. Running `build.mjs` and then `run.mjs` produced the tables in Appendix A.
