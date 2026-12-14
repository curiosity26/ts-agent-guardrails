# TypeScript: testing tools

Generated from `guide/code-style-guide.md` by `tools/split-guide.py`. Edit the guide, not this file.

## Testing in TypeScript

These are the TypeScript tools and conventions for the practices in [Testing](practices.md#testing).

- Put a test next to the file it tests, named after it with `.test` added: `fetchListItems.test.ts` for `fetchListItems.ts`.
- Keep end-to-end tests in their own folder, since they test the whole app rather than one file. Playwright is a good default for web apps.
- Test code follows the rest of this guide, apart from what testing tools require.
- Never mock a module the project owns, such as `vi.mock('./getListItems')`.
- Use `// @ts-expect-error` with a reason to check that code rejects input its types don't allow (see [Type Guards and Narrowing](type-safety.md#type-guards-and-narrowing)).
- Control time with the test runner's fake timers, for example `vi.useFakeTimers()`.

To fake the network, there are two good options:

- **Mock Service Worker (MSW)** intercepts requests and answers them with route handlers. It works with any test runner, in Node and in the browser, and the same handlers can serve fake data during development. The example in [Testing React Components](react-testing.md#testing-react-components) uses it.
- **[`vitest-fetch-mock`](https://www.npmjs.com/package/vitest-fetch-mock)** replaces the global `fetch` in Vitest projects, which makes it a good fit for Vite apps. Setup is lighter than MSW's. Reset it after each test so one test's responses can't leak into the next. `mockResponse` answers every request, while `mockIf` fakes only matching requests and lets the rest through to the real network, so prefer `mockResponse` unless you're deliberately letting some requests through.

Don't:

```ts
// ❌ Don't
// api/fetchListItems.test.ts (anti-pattern)

import { describe, expect, it, vi } from 'vitest'

import { fetchListItems } from './fetchListItems'
import { isListItem } from './isListItem'

// ❌ mocks a module the project owns, so the real guard never runs
vi.mock('./isListItem', () => ({
	isListItem: vi.fn(() => true),
}))

describe('fetchListItems', () => {
	it('works', async () => { // ❌ the name describes nothing
		// ❌ replaces `fetch` by hand and never restores it
		globalThis.fetch = vi.fn(() => Promise.resolve(new Response('[{}]')))

		await fetchListItems('fruit')

		expect(isListItem).toHaveBeenCalled() // ❌ checks a call, not the result
	})
})
```

Problems with this version:

- It mocks `isListItem`, a module the project owns, so the real guard never runs. The test passes with data that should be rejected.
- It checks that a function was called, not what the caller gets back.
- It replaces the global `fetch` by hand and never restores it, so the fake leaks into every test that runs after it.
- The test name "works" describes nothing.

Do:

```ts
// ✅ Do
// vitest.setup.ts

import { vi } from 'vitest'
import createFetchMock from 'vitest-fetch-mock'

const fetchMocker = createFetchMock(vi)

fetchMocker.enableMocks()
```

```ts
// ✅ Do
// api/fetchListItems.test.ts

import { afterEach, describe, expect, it } from 'vitest'

import { fetchListItems } from './fetchListItems'

afterEach(() => {
	fetchMock.resetMocks()
})

describe('fetchListItems', () => {
	describe('given the server returns list items', () => {
		it('returns the items', async () => {
			const items = [{ id: '1', label: 'Banana', pinned: false }]
			fetchMock.mockResponse(JSON.stringify(items))

			await expect(fetchListItems('fruit')).resolves.toEqual(items)
		})
	})

	describe('given the server returns an item that is missing a field', () => {
		it('rejects instead of returning unchecked data', async () => {
			fetchMock.mockResponse(JSON.stringify([{ id: '1', label: 'Banana' }]))

			await expect(fetchListItems('fruit')).rejects.toThrow('Unexpected response for list fruit')
		})
	})

	describe('given the server fails', () => {
		it('rejects with the status', async () => {
			fetchMock.mockResponse('', { status: 500 })

			await expect(fetchListItems('fruit')).rejects.toThrow("Couldn't load list fruit: 500")
		})
	})
})
```
