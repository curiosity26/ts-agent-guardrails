# TypeScript: documentation

Generated from `guide/code-style-guide.md` by `tools/split-guide.py`. Edit the guide, not this file.

## Documentation

Types say what shape a value has. They can't say what it's for, when to use it, or what goes wrong. Docblocks carry that context. Editors and AI agents show a docblock wherever the function or type is used, so the context is there at the moment someone is about to use it wrongly.

Write docblocks as `/** ... */` comments in [TSDoc](https://tsdoc.org) syntax, directly above the declaration.

**What needs a docblock:**

- Every exported function, including hooks and components.
- Every exported type, and every property on it whose name and type don't tell the whole story.
- Every exported constant that isn't self-explanatory.
- Unexported functions and types when their purpose or their limits aren't obvious from the code.

**A function's docblock says:**

- What the function does, in one sentence, from the caller's point of view.
- What it's meant to be used for, and when to use something else instead.
- `@param` for a parameter that needs more than its name and type: units, allowed ranges, what `null` means, whether the function keeps or changes the value.
- `@returns` when the return value needs explaining, for example whether it's a new object or the one that was passed in.
- `@throws` for every error the function can throw on purpose, and the condition that causes it. Callers can't see thrown errors in the type, so this is the only place they learn about them.
- `@example` when the call isn't obvious.
- `@deprecated` with the replacement, when the function shouldn't be used in new code. Editors strike through deprecated names, and a lint rule can report every use (see [Suggested Lint Rules for TypeScript](typescript-lint.md#suggested-lint-rules-for-typescript)).

**A type's docblock says:**

- What the type represents.
- Where its values come from, and how to get one.
- Where to use it, and where not to. If a similar type exists, say which one to use when.

**A property's docblock says** what the type can't: units, ranges, formats, what an empty or `null` value means, and which other properties it depends on. For a [discriminated union](type-safety.md#discriminated-unions), document each member with when that state occurs.

**Keep docblocks worth reading:**

- Don't restate the name. `/** Gets the user. */` above `getUser` adds nothing. If there's truly nothing to add for a property, leave it without one.
- Don't repeat types. TypeScript already has them, and a copy in a comment goes stale. Write `@param fromIndex - Current position`, never `@param {number} fromIndex`.
- Explain why and when, not how. The code already says how.
- Update the docblock in the same change as the code. A wrong docblock is worse than none, because people and agents trust it.

Don't:

```ts
// ❌ Don't
// features/playlists/moveTrack.ts (anti-pattern)

import type { Playlist } from './Playlist'

// ❌ restates the names, repeats the types, and leaves out the `RangeError`
/**
 * Move track.
 *
 * @param {Playlist} playlist - the playlist
 * @param {number} fromIndex - the from index
 * @param {number} toIndex - the to index
 * @returns {Playlist} the playlist
 */
export const moveTrack = (playlist: Playlist, fromIndex: number, toIndex: number): Playlist => {
	// ...
}
```

Problems with this version:

- The description and the `@param` lines only restate the names, so they tell the reader nothing new.
- The types are repeated in braces, where they can drift from the real signature.
- It doesn't say what the function is for, that it returns a new playlist, or that it throws a `RangeError`. A caller finds out about the error at runtime.

Do:

```ts
// ✅ Do
// features/playlists/Playlist.ts

import type { Track } from './Track'

/**
 * A user's playlist as the editor works with it.
 *
 * Build one from an API response with `toPlaylist`. Don't send this type back to the server: use
 * `PlaylistUpdate`, which leaves out the fields the server owns.
 */
export type Playlist = {
	/** Assigned by the server. Never changes for the life of the playlist. */
	readonly id: string
	/** Name shown to the user. May be empty, in which case the UI shows "Untitled". */
	readonly name: string
	/** Tracks in play order. */
	readonly tracks: readonly Track[]
	/** Total length of all tracks, in whole seconds. */
	readonly durationSeconds: number
	/** When the playlist was last burned to a disc, or `null` if it never has been. */
	readonly lastBurnedAt: Date | null
}
```

```ts
// ✅ Do
// features/playlists/moveTrack.ts

import type { Playlist } from './Playlist'

/**
 * Moves one track to a new position in a playlist.
 *
 * Use this for drag-and-drop reordering in the editor. It doesn't save anything: pass the result
 * to `savePlaylist` when the user is done.
 *
 * @param fromIndex - Current position of the track, counting from 0.
 * @param toIndex - Position the track should end up in, counting from 0.
 * @returns A new playlist. The one passed in isn't changed.
 * @throws {@link RangeError} if either index is outside the playlist's tracks.
 *
 * @example
 * const reordered = moveTrack(playlist, 0, 2)
 */
export const moveTrack = (playlist: Playlist, fromIndex: number, toIndex: number): Playlist => {
	const track = playlist.tracks[fromIndex]

	if (track === undefined) {
		throw new RangeError(`No track at position ${fromIndex}`)
	}

	if (toIndex < 0 || toIndex >= playlist.tracks.length) {
		throw new RangeError(`Can't move a track to position ${toIndex}`)
	}

	return {
		...playlist,
		tracks: playlist.tracks.toSpliced(fromIndex, 1).toSpliced(toIndex, 0, track),
	}
}
```
