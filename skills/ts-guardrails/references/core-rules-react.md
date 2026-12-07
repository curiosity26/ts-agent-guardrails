# React core rules

These rules apply to every React or React Native change. Paths are relative to the `ts-guardrails` skill folder.

## Components

- Write components as arrow functions typed with `FC<Props>`. Export the props type from the same file, named `<Component>Props`, with every prop `readonly`.
- A child component used by one parent lives in that parent's folder.
- A named region of JSX (a title bar, a toolbar, a footer) becomes a named component.
- Each component calls the hooks whose results it uses. A parent doesn't call a hook only to pass its result down as props.

Details are in `references/react-components.md`.

## State and hooks

- A component may hold up to two state hooks and one simple effect. Past that, move the logic into a `use<Domain>` hook that returns a `Use<Domain>Result` object.
- Never fetch inside a component's `useEffect`. For data that's only displayed, read it with `use()` under `<Suspense>` and an error boundary. Promises passed to `use()` must be stable across renders.
- State used by one component stays in it. State shared within one tree goes in a provider with a `use<Thing>` hook. Never keep mutable UI state in module scope.
- Error boundaries only catch render errors. Event handlers, timers, and native callbacks need `try`/`catch`.

Read `references/react-state-and-hooks.md` before writing a hook, a provider, or data fetching.

## Component tests

- Test a feature through its entry component with Testing Library and `user-event`. Don't test its internal hooks or children directly.
- Find elements by role and accessible name. `data-testid` is a last resort.
- Assert on what the user sees. No snapshot tests of whole components.

Details are in `references/react-testing.md`. For React Native, also read `references/react-native.md`.
