# React: suggested lint rules

Generated from `guide/code-style-guide.md` by `tools/split-guide.py`. Edit the guide, not this file.

## Suggested Lint Rules for React

Like the [lint rules for TypeScript](typescript-lint.md#suggested-lint-rules-for-typescript), these are suggestions, and the same cautions about versions apply. They cover the React parts of this guide:

- `react/function-component-definition`, configured for arrow functions: the component style (see [Function Components](react-components.md#function-components)).
- `react-refresh/only-export-components`: flags extra non-component exports in component files.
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
