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

**Say what a reader can't see, however little the code around you says.** Before you write a docblock, read the docblocks and code of what your type comes from and what uses it. That is where the facts are: where a value comes from, when it changes, what `null` means, what a caller must do. Then write those facts down. Never take the neighbours' docblocks as the standard to meet. They may be thin, and a thin docblock beside yours is a reason to say more, not a license to match it. A docblock is deep enough when someone who has never seen the code could use the thing correctly from it alone.

**Document these, always, even when the name seems clear:**

- A property whose type is an object, a function or another type. The name says what it is called, and the docblock says what it holds, who sets it, when it changes, and what the caller does with it.
- A type you declare so it stands apart from another (a receiver's narrower view of a giver's result): say what it is for, which type it is built from, and why it is separate.
- A property that carries a state, such as a phase, a status or an error: say which values occur when, and what clears them.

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

Don't:

```ts
// ❌ Don't
// features/inventory/PanelConnect.ts (anti-pattern)

import type { ConnectPhase } from './ConnectPhase'

// ❌ states the obvious about a type, and says nothing of where it comes from or where to use it
/** The overlay. */
export type PanelConnectOverlay = {
	/** The phase. */
	readonly phase: ConnectPhase
	readonly error: string | null
	readonly reasonCode: string | null
}

export type PanelConnect = {
	overlay: PanelConnectOverlay // ❌ a property holding another type, with nothing to say what it holds or when
}
```

Problems with this version:

- Nothing says how `PanelConnectOverlay` relates to the hook's own result, so the next reader can't tell whether to use one or the other.
- `phase` is a state, and the docblock doesn't say which values occur, when, or what clears them.
- `error` and `reasonCode` are `null` for most phases, and nothing explains what `null` means or what a caller does with a reason code.
- `overlay` holds another type, and its docblock is missing. The type's own docblock is not read at the point where the property is used.

Do:

```ts
// ✅ Do
// features/inventory/PanelConnect.ts

import type { ConnectPhase } from './ConnectPhase'

/**
 * What the detail panel reads of the connection after the hand-off: the status the connect modal
 * draws, and nothing it could act on. `useConnectAttempt` builds it from `useConnectingOverlay`'s
 * result and keeps that hook's `begin` and `dismiss` to itself.
 *
 * Declared here, by the code that needs it, and not borrowed from `UseConnectingOverlayResult`, so a
 * change to the hook's result fails where `useConnectAttempt` builds this. Don't use it to type the
 * hook's own return.
 */
export type PanelConnectOverlay = {
	/**
	 * Where the connection is. `idle` means show nothing: it is the state before an attempt starts
	 * and after it is dismissed. `connected` clears itself to `idle` after 1.5 seconds. `failed` and
	 * `timeout` stay until the next attempt or a close.
	 */
	readonly phase: ConnectPhase
	/** Message from the `failed` event, or `null` when it carried none and for every other phase. */
	readonly error: string | null
	/**
	 * Machine code for a `failed` phase reached from a rule hold, such as `'ruleTimeout'`. `null`
	 * for every other failure and phase. Map it to copy; never render it, since it isn't display text.
	 */
	readonly reasonCode: string | null
}

export type PanelConnect = {
	/**
	 * The connection's status after the hand-off, for the connect modal to draw. Read-only: it can't
	 * start or clear the connection, which only the actions on this object do. Stays `idle` until a
	 * hand-off succeeds, so a launch that never started shows through `launchFailed`, not here.
	 */
	overlay: PanelConnectOverlay
}
```
