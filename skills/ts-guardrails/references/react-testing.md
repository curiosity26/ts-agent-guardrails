# React: testing components

Generated from `guide/code-style-guide.md` by `tools/split-guide.py`. Edit the guide, not this file.

## Testing React Components

These are the React tools and conventions for the practices in [Testing](practices.md#testing) and [Testing in TypeScript](typescript-testing.md#testing-in-typescript).

- Use Testing Library (React Testing Library on the web, React Native Testing Library on native) with `user-event` for interactions.
- Find elements by role and accessible name first (`getByRole('button', { name: 'Sort A–Z' })`), then by label or text. `data-testid` is a last resort for elements with no accessible name. A component that's hard to query by role is usually hard to use with a screen reader too.
- Assert on output the user can observe: text, roles, what's enabled or selected. Don't assert on component state, hook return values, props passed to children, or class names.
- Wait for async results with `findBy*` queries or `waitFor`, never with fixed delays.
- Test a feature through its entry component. The hooks it uses internally, its children and its helpers are covered through it. Use `renderHook` only for a general-purpose hook that other areas of the app use.
- Use a spy for a callback prop whose call *is* the behavior, like `onSelect`.
- Register `@testing-library/jest-dom` in the test setup file, for readable matchers like `toHaveTextContent` and `toBeDisabled`.
- Watch for state that outlives a test. In the example below, each test uses its own `listId` so the `getListItems` cache can't leak between them.

Don't:

```tsx
// ❌ Don't
// features/lists/DataList/useDataList.test.tsx (anti-pattern)

import { render, renderHook } from '@testing-library/react'
import { describe, expect, it, vi } from 'vitest'

import { DataList } from './DataList'
import { getListItems } from './getListItems'
import { sortItems, useDataList } from './useDataList' // ❌ `sortItems` is exported only for this test

// ❌ mocks a module the project owns
vi.mock('./getListItems', () => ({
	getListItems: vi.fn(() => Promise.resolve([])),
}))

describe('sortItems', () => {
	it('works', () => { // ❌ the name describes nothing
		const items = [
			{ id: '1', label: 'b', pinned: false },
			{ id: '2', label: 'a', pinned: false },
		]

		expect(sortItems(items, 'asc')[0]?.label).toBe('a')
	})
})

describe('useDataList', () => { // ❌ tests an internal of `DataList`
	it('calls getListItems with the list id', () => {
		renderHook(() => useDataList('fruit'))

		expect(getListItems).toHaveBeenCalledWith('fruit') // ❌ checks a call, not what the user sees
	})
})

describe('DataList', () => {
	it('matches the snapshot', () => {
		const { container } = render(<DataList listId="fruit" />)

		expect(container).toMatchSnapshot() // ❌ says nothing about what should be true
	})
})
```

Problems with this version:

- `sortItems` was exported from `useDataList.ts` only so the test could import it.
- It tests too low. `useDataList` and `getListItems` are internals of `DataList`, so inlining or renaming them breaks the tests even though users see no difference.
- It mocks a module the project owns, so the real fetching, guarding and error handling never run.
- It checks that a function was called, not what the user sees.
- Test names like "works" and "calls getListItems" describe code, not behavior.
- The snapshot fails on any markup change, so it gets updated without anyone reading it, and it doesn't say what was supposed to be true. Here it only captures the Suspense fallback anyway.

Do:

```tsx
// ✅ Do
// features/lists/DataList/DataList.test.tsx

import { render, screen } from '@testing-library/react'
import userEvent from '@testing-library/user-event'
import { http, HttpResponse } from 'msw'
import { setupServer } from 'msw/node'
import { afterAll, afterEach, beforeAll, describe, expect, it } from 'vitest'

import { DataList } from './DataList'

const server = setupServer(
	http.get('/api/lists/:listId/items', () => {
		return HttpResponse.json([
			{ id: '1', label: 'Banana', pinned: false },
			{ id: '2', label: 'Apple', pinned: false },
			{ id: '3', label: 'Cherry', pinned: true },
		])
	}),
)

beforeAll(() => server.listen())
afterEach(() => server.resetHandlers())
afterAll(() => server.close())

const getItemLabels = (): readonly (string | null)[] => {
	return screen.getAllByRole('listitem').map((item) => item.textContent)
}

describe('DataList', () => {
	describe('given a list with items', () => {
		it('shows the items sorted A to Z', async () => {
			render(<DataList listId="fruit" />)

			await screen.findByRole('list')

			expect(getItemLabels()).toEqual(['Apple', 'Banana', 'Cherry'])
		})

		describe('when the user searches', () => {
			it('shows only the matching items', async () => {
				const user = userEvent.setup()
				render(<DataList listId="fruit-search" />)

				await user.type(await screen.findByRole('searchbox', { name: 'Search items' }), 'an')

				expect(getItemLabels()).toEqual(['Banana'])
			})
		})

		describe('when the user changes the sort order', () => {
			it('shows the items sorted Z to A', async () => {
				const user = userEvent.setup()
				render(<DataList listId="fruit-sort" />)

				await user.click(await screen.findByRole('button', { name: 'Sort A–Z' }))

				expect(getItemLabels()).toEqual(['Cherry', 'Banana', 'Apple'])
			})
		})
	})

	describe('given the server fails', () => {
		it('shows an error message', async () => {
			server.use(
				http.get('/api/lists/:listId/items', () => {
					return new HttpResponse(null, { status: 500 })
				}),
			)

			render(<DataList listId="broken" />)

			expect(await screen.findByRole('alert')).toHaveTextContent("Couldn't load the list")
		})
	})
})
```
