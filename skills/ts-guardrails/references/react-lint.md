# React: suggested lint rules

Generated from `guide/code-style-guide.md` by `tools/split-guide.py`. Edit the guide, not this file.

## Suggested Lint Rules for React

Like the [lint rules for TypeScript](typescript-lint.md#suggested-lint-rules-for-typescript), these are suggestions, and the same cautions about versions apply. They cover the React parts of this guide:

- `react/function-component-definition`, configured for arrow functions: the component style (see [Function Components](react-components.md#function-components)).
- `react-refresh/only-export-components`: flags extra non-component exports in component files.
- `no-restricted-syntax` on top-level `let` declarations and top-level `new Map()` and `new Set()`, applied to `.tsx` and `use*.ts` files: no module-level mutable state in UI code (see [State Placement](react-state-and-hooks.md#state-placement)).
- `eslint-plugin-testing-library` and `eslint-plugin-jest-dom`: Testing Library queries and matchers used the recommended way (see [Testing React Components](react-testing.md#testing-react-components)).

These rules have no off-the-shelf lint rule. A team that wants them enforced can write custom rules or CI scripts:

| Rule | How to enforce it |
| --- | --- |
| At most two state hooks and one effect per component (see [Hooks](react-state-and-hooks.md#hooks)) | Custom lint rule that counts hook calls in component bodies |
| No fetching inside a component's `useEffect` (see [Hooks](react-state-and-hooks.md#hooks)) | Custom lint rule |
| Hooks are named `use<Domain>` and return `Use<Domain>Result` (see [Hooks](react-state-and-hooks.md#hooks)) | Custom lint rule on exported `use*` functions |
| A child used by one parent nests in that parent's folder (see [Decomposition](react-components.md#decomposition)) | CI script over the import graph, since lint sees one file at a time |
