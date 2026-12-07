import assert from 'node:assert/strict'
import { describe, it } from 'node:test'

describe('the fixture', () => {
	describe('given nothing is broken', () => {
		it('passes', () => {
			assert.equal(1 + 1, 2)
		})
	})
})
