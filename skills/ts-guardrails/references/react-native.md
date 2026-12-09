# React Native notes

Generated from `guide/code-style-guide.md` by `tools/split-guide.py`. Edit the guide, not this file.

## Platform Notes: React Native

Parts 1 to 3 apply to React Native as written, with these differences:

- **`lib` and built-ins.** React Native has no DOM, so drop `DOM` and `DOM.Iterable` from `lib`. Hermes may also be missing newer built-ins, such as the ES2023 array methods, depending on its version. Either set `lib` to what the engine supports, or add a polyfill (for example from `core-js`) and import it first in the app's entry file. Unit tests that run on Node can't catch a missing built-in, because Node has it, so test on a device or emulator.
- **Codegen specs** for native modules and components must use `interface` and `export default`, because the codegen tool requires them. They're an exception to [Exports](modules.md#exports) and [Types over Interfaces](type-safety.md#types-over-interfaces). Exclude them from those lint rules in the lint config.
- **Each native window is its own React root.** Context doesn't cross roots, so state shared between windows belongs in the native layer, with each window mirroring it through events (see [State Placement](react-state-and-hooks.md#state-placement)).
- **Error boundaries in development builds.** The red error screen still appears when an error boundary catches an error. This is expected. Check the boundary's fallback in a release build.
- **An extra render costs more than on the web.** React Native's renderer never changes a native view in place. For every native component that a re-rendered component returns, it compares the old props with the new ones in JavaScript, and one real change makes a new copy of every view above it, up to the root. Follow [Rendering](react-rendering.md#rendering) closely, and keep anything that follows a continuous input, like a scroll offset, a gesture, the keyboard's height or an animation's progress, in an animated value rather than in state (see [State Holds What Is Drawn](react-rendering.md#state-holds-what-is-drawn)).
