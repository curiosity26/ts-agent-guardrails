/**
 * Where a document is in the process of being saved.
 *
 * Read it with a `switch` on `status`. Don't keep separate "is saving" flags next to it.
 */
export type SaveState =
	| { readonly status: 'idle' }
	| { readonly status: 'saving' }
	| { readonly status: 'saved'; readonly savedAt: Date }
	| { readonly status: 'failed'; readonly error: Error }
