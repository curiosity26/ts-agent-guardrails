import { assertNever } from './assertNever'
import type { SaveState } from './SaveState'

/**
 * Describes a save state in words, for the status line under the editor.
 *
 * @returns The message to show. Empty when there's nothing to report.
 */
export const getSaveMessage = (state: SaveState): string => {
	switch (state.status) {
		case 'idle':
			return ''
		case 'saving':
			return 'Saving…'
		case 'saved':
			return `Saved at ${state.savedAt.toISOString()}`
		case 'failed':
			return `Couldn't save: ${state.error.message}`
		default:
			return assertNever(state)
	}
}
