# React: suggested lint rules

Generated from `guide/code-style-guide.md` by `tools/split-guide.py`. Edit the guide, not this file.

## Suggested Lint Rules for React

Like the [lint rules for TypeScript](typescript-lint.md#suggested-lint-rules-for-typescript), these are suggestions, and the same cautions about versions apply. They cover the React parts of this guide:

- `react/function-component-definition`, configured for arrow functions: the component style (see [Function Components](react-components.md#function-components)).
- `react-refresh/only-export-components`: flags extra non-component exports in component files.
- `eslint-plugin-react-hooks`, with its recommended config: the Rules of Hooks, and the checks the React Compiler relies on. Those include `react-hooks/purity` (reading the clock or a random number while rendering), `react-hooks/refs`, `react-hooks/set-state-in-effect`, `react-hooks/set-state-in-render`, `react-hooks/static-components` (a component declared inside another), `react-hooks/immutability` and `react-hooks/unsupported-syntax`. Never turn one off with a comment: the compiler then skips that whole component (see [What the Compiler Doesn't Do](react-rendering.md#what-the-compiler-doesnt-do)).
- `react/no-array-index-key`, `react/no-unstable-nested-components` and `react/display-name`: keys, components declared during render, and the name of a `memo()` component (see [List Rows](react-rendering.md#list-rows) and [Tree Shape](react-rendering.md#tree-shape)).
- `no-restricted-syntax` with two selectors: `TSPropertySignature > TSTypeAnnotation > TSFunctionType > TSTypeAnnotation > TSTypeReference[typeName.name=/^(?:ReactNode|ReactElement)$/]`, a property that is a function returning elements, and `TSPropertySignature[key.name=/^render[A-Z]/][typeAnnotation.typeAnnotation.type='TSFunctionType']`, a function property named `render...`: no function that returns elements for a component to call (see [Composition](react-components.md#composition)). Allow the callbacks of a library that requires them, such as `FlatList`'s `renderItem`.
- `no-restricted-syntax` with the selector `CallExpression[callee.name='useContext']`, turned off for the `use*` hook files: a component reads a context through its hook.
- `eslint-plugin-testing-library` and `eslint-plugin-jest-dom`: Testing Library queries and matchers used the recommended way (see [Testing React Components](react-testing.md#testing-react-components)).

The React rules with no off-the-shelf lint rule are also published from [eslint-guardrails](https://github.com/curiosity26/eslint-guardrails), one plugin for each:

| Rule in this guide | Package |
| --- | --- |
| At most two state hooks and one effect per component (see [Hooks](react-state-and-hooks.md#hooks)) | [`@curiosity26/eslint-plugin-max-component-hooks`](https://www.npmjs.com/package/@curiosity26/eslint-plugin-max-component-hooks) |
| No fetching inside a component's `useEffect` (see [Hooks](react-state-and-hooks.md#hooks)) | [`@curiosity26/eslint-plugin-no-effect-fetch`](https://www.npmjs.com/package/@curiosity26/eslint-plugin-no-effect-fetch) |
| Hooks are named `use<Domain>` and return `Use<Domain>Result` (see [Hooks](react-state-and-hooks.md#hooks)) | [`@curiosity26/eslint-plugin-hook-naming`](https://www.npmjs.com/package/@curiosity26/eslint-plugin-hook-naming) |
| A props type is named `<Component>Props` and exported with its component (see [Function Components](react-components.md#function-components)) | [`@curiosity26/eslint-plugin-props-type-naming`](https://www.npmjs.com/package/@curiosity26/eslint-plugin-props-type-naming) |
| No module-level mutable state in UI code (see [State Placement](react-state-and-hooks.md#state-placement)) | [`@curiosity26/eslint-plugin-no-module-state`](https://www.npmjs.com/package/@curiosity26/eslint-plugin-no-module-state). Turn it on for component and hook files only |

One rule needs the whole project at once, so it's a CI check: a child used by one parent nests in that parent's folder (see [Decomposition](react-components.md#decomposition)). A script over the import graph can check it.

Most of [Rendering](react-rendering.md#rendering) has no lint rule: where state lives, what a hook or a context bundles, and what a list passes to its rows. Neither does [Composition](react-components.md#composition). Check those in review.
