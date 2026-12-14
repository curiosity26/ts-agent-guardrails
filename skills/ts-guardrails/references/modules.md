# TypeScript: layout and modules

Generated from `guide/code-style-guide.md` by `tools/split-guide.py`. Edit the guide, not this file.

## Suggested Layout

For projects where the framework doesn't decide the [project layout](practices.md#project-layout), organizing by feature works well. Everything one feature needs (its data access, logic and user interface) lives together, so a change to the feature stays in one folder. The examples in this guide use this layout, with the `@/` import alias pointing at `src`.

```
src/
  app/          entry points: routes, screens, windows, commands
  features/
    editor/
    lists/
      ListStatus.ts
  shared/       code no single feature owns
  api/          code that talks to the server: client, generated types, guards
```

- **`app/`** holds entry points such as routes, screens, windows and commands, and wires features together. It has no feature logic of its own.
- **`features/<feature>/`** holds everything one feature owns.
- **`shared/`** holds code that no single feature owns, like `assertNever` and `formatDate`. When a second feature needs something from a feature folder, move it here instead of importing across features.
- **`api/`** holds the code that talks to the server (see [Data Boundaries](data-boundaries.md#data-boundaries)). Name this folder after the system it talks to, for example `bridge/` for a native module or `db/` for a database, and add one for each system.

Imports point one way: `app` → `features` → `shared` → `api`. Features don't import from each other.

In an Expo Router or Next.js app, `app/` holds the framework's route files instead, and the rest of the layout can stay the same. React projects add two more folders (see [Layout Additions for React](react-components.md#layout-additions-for-react)).

## Modules

### Exports

Only one exported function, component or class per file, along with the types that belong to it. NEVER use default exports. ALWAYS use named exports.

Helpers that are only used by that export stay in the file, unexported. A helper used by several files goes in its own file, named after the function (e.g. `formatName.ts`). Never export a helper just so a test can reach it (see [Don't Expose Code Just for Tests](practices.md#dont-expose-code-just-for-tests)).

Exceptions:

- **Barrel `index.ts` files** re-export, which is their whole job.
- **Generated files** follow whatever their generator produces. Don't edit them by hand.
- **Files whose format a tool dictates**, such as framework config files that need `export default`, or React Native codegen specs (see [Platform Notes: React Native](react-native.md#platform-notes-react-native)).

Exclude generated and tool-dictated files from the matching lint rules in the lint config, so the exceptions are explicit in one place rather than scattered as disable comments.

Don't:

```ts
// ❌ Don't
// shared/formatTrackLength.ts (anti-pattern)

/** Pads a number to two digits with a leading zero. */
// ❌ a second export; a helper other files need gets its own file
export const padTwoDigits = (value: number): string => {
	return String(value).padStart(2, '0')
}

/**
 * Formats a track's length as minutes and seconds, like `3:07`.
 *
 * @param totalSeconds - Length in whole seconds. Must not be negative.
 */
const formatTrackLength = (totalSeconds: number): string => {
	const minutes = Math.floor(totalSeconds / 60)
	const seconds = totalSeconds % 60

	return `${minutes}:${padTwoDigits(seconds)}`
}

export default formatTrackLength // ❌ default export; use a named export
```

Problems with this version:

- Exports a helper alongside the function. If other files need `padTwoDigits`, it belongs in its own file.
- Uses a default export, so every importing file can give the function a different name, and renaming it doesn't update them.

Do:

```ts
// ✅ Do
// shared/formatTrackLength.ts

const padTwoDigits = (value: number): string => {
	return String(value).padStart(2, '0')
}

/**
 * Formats a track's length as minutes and seconds, like `3:07`.
 *
 * @param totalSeconds - Length in whole seconds. Must not be negative.
 */
export const formatTrackLength = (totalSeconds: number): string => {
	const minutes = Math.floor(totalSeconds / 60)
	const seconds = totalSeconds % 60

	return `${minutes}:${padTwoDigits(seconds)}`
}
```

### Imports

- Group imports in this order, with a blank line between groups: packages, then `@/` project imports, then relative imports from the same folder.
- Files in the same folder import each other, and files in folders inside it, with relative `./` paths. Anything outside the folder uses an `@/` absolute import. Never reach out of a folder with `../`. Since no import climbs out of its folder, moving a folder never breaks its internal imports, and the outside imports that point to it can be rewritten mechanically.
- `@/` imports also have to follow the import direction of the project's layout (see [Suggested Layout](#suggested-layout)).
- Leave off file extensions: `'./toCsvRow'`, not `'./toCsvRow.ts'`. The exception is a project that runs its TypeScript files directly through Node's type stripping, where relative imports need the `.ts` extension. Then use the extension everywhere.
- Import types with `import type`, or mark them inline with `type` when mixed with values.
- Don't create import cycles, type-only imports included. `import type` is erased at runtime, so lint rules such as `import/no-cycle` skip it, but the two files are still tied together: neither can change without the other. A common cycle is a context file that imports its value type from the hook that imports the context. The context owns its value type and the hook imports it. When two files need one type, give it its own file, so neither imports the other for it. Check for cycles with a script that follows type imports too.

Don't:

```ts
// ❌ Don't
// features/lists/exportList.ts (anti-pattern)

// ❌ packages, project and relative imports aren't grouped
import { toCsvRow } from '@/features/lists/toCsvRow' // ❌ same folder: use './toCsvRow'
import { PathLike, writeFileSync } from 'node:fs' // ❌ `PathLike` is a type: import it with `type`
import { formatDate } from '../../shared/formatDate' // ❌ outside the folder: use '@/shared/formatDate'
import type { ListItem } from '@/api/generated/ListItem.ts' // ❌ no file extension
```

Problems with this version:

- Packages, project imports, and relative imports are mixed together with no grouping.
- A file in the same folder is imported with `@/`, while a file outside the folder is reached with `../`.
- An import includes the file extension.
- `PathLike` is a type, but it's imported as a value, which fails when `verbatimModuleSyntax` is enabled.

Do:

```ts
// ✅ Do
// features/lists/exportList.ts

import { type PathLike, writeFileSync } from 'node:fs'

import type { ListItem } from '@/api/generated/ListItem'
import { formatDate } from '@/shared/formatDate'

import { toCsvRow } from './toCsvRow'
```

### File Names

A file is named after the thing it exports, with the same spelling and casing: `formatTrackLength.ts` exports `formatTrackLength`, and `MyComponent.tsx` exports `MyComponent`. Anyone looking for a function can then find it by file name.

Types that are shared within a folder go in that folder's `types.ts`. Name a file after a type, like `SaveState.ts` or `ListStatus.ts`, only when that type and its related values are the file's whole subject.
