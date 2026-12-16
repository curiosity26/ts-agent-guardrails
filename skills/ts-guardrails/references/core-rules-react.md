# React core rules

These rules apply to every React or React Native change. Paths are relative to the `ts-guardrails` skill folder.

## Components

- Write components as arrow functions typed with `FC<Props>`. Export the props type from the same file, named `<Component>Props`, with every prop `readonly`.
- A child component used by one parent lives in that parent's folder.
- A named region of JSX (a title bar, a toolbar, a footer) becomes a named component.
- Each component calls the hooks whose results it uses. A parent doesn't call a hook only to pass its result down as props.
- A slot a root repeats (a column, a card, a panel) is a child component. The root draws it inside a context that holds the current item, and the child reads the item through a hook that takes a type guard. Hand a part its state through the root's context, not a prop it forwards.
- Read a context only through its `use<Thing>` hook, never `useContext` in a component. The hook owns the context and the error for a missing provider.
- Never pass a function that returns elements for a component to call (`renderTrigger`, `renderHeader`). Pass the element. When the content needs data the receiver owns, pass a component and render it as JSX. When it needs state the root holds, the root provides it in a context, and the part reads it with a hook, so any part can be swapped. A library's render callback (`FlatList`'s `renderItem`) is the one exception.
- A shared component takes its content as `children` or element props, not as flags and data. Past two props that show, hide or fill in a region, split it into parts the caller puts together: one file and one named export for each part, never `Root.Part`.
- Build a family of components in layers, each using only the one below: plumbing (a root, its parts, one settings component), then opinionated parts (a `Menu` is the dropdown root with menu settings, not a second root), then roll-ups. Configure with one settings component that nests, where a part's prop beats a setting and a setting beats a default.
- A state a caller may own crosses a boundary as `open`, `defaultOpen` and `onOpenChange`, supported in both modes. Never pass a handle object as a prop; a part reads it through a hook from the root.
- A trigger is a part that is the button, reading its handle through a hook. Don't spread a bundle of props on a button, and don't nest a pressable inside a pressable.
- A part's `style` merges over its default look, so a caller names only what differs.

Details are in `references/react-components.md`.

## State and hooks

- A component may hold up to two state hooks and one simple effect. Past that, move the logic into a `use<Domain>` hook that returns a `Use<Domain>Result` object.
- Never fetch inside a component's `useEffect`. For data that's only displayed, read it with `use()` under `<Suspense>` and an error boundary. Promises passed to `use()` must be stable across renders.
- State used by one component stays in it. State shared within one tree goes in a provider with a `use<Thing>` hook. Never keep mutable UI state in module scope.
- Error boundaries only catch render errors. Event handlers, timers, and native callbacks need `try`/`catch`.

Read `references/react-state-and-hooks.md` before writing a hook, a provider, or data fetching.

## Rendering

- State holds only what's drawn, at the resolution it's drawn. A value read only in handlers or effects goes in a ref. Never read `Date.now()`, `new Date()` or `Math.random()` while rendering.
- A value that changes on its own (the time, scroll, the pointer, a socket) is read with `useSyncExternalStore` through one shared subscription, with a snapshot that returns exactly what the component draws. Never pair `useState` with a timer or listener in a hook that several components call.
- The component that draws a changing value is the one that subscribes to it. Don't hold it in an ancestor, pass it through components that don't draw it, or build `children` that contain it from above.
- A hook or a context holds values that change together. Give a provider's actions their own context as soon as one component uses only the actions.
- A list row is a `memo()` component, even with the React Compiler. Give each row its own answer (`isSelected`), never a list-level value (`selectedId`) and never a function or object created inside `map`. Keys are stable IDs.
- Never set state in an effect to mirror props or other state. Update with `setX((previous) => ...)`, return `previous` when nothing changed, and keep the references of items that didn't change.
- Declare components at the top level of a module, keep the tree the same shape in every state, and never disable a `react-hooks` lint rule.

Read `references/react-rendering.md` before adding a context, a subscription, a timer, a list, or state that more than one component reads, and when something re-renders more than it should.

## Component tests

- Test a feature through its entry component with Testing Library and `user-event`. Don't test its internal hooks or children directly.
- Find elements by role and accessible name. `data-testid` is a last resort.
- Assert on what the user sees. No snapshot tests of whole components.

Details are in `references/react-testing.md`. For React Native, also read `references/react-native.md`.
