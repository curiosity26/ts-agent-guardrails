# Core rules

These rules apply to every change, in any language. Paths are relative to the `ts-guardrails` skill folder.

## Checks are information, not obstacles

A failing compiler, linter, or test means the code is wrong or the design doesn't fit. Fix the cause. Do none of these without asking the user first and explaining why:

- Silence, skip, or loosen a check, a lint rule, or a test.
- Delete a failing test, or change its assertion to match behavior you haven't confirmed is correct.
- Re-run a flaky test until it passes.
- Add a dependency, or use a newer language or runtime version than the project already uses.

## Tests describe behavior

- Structure each test as given, when, then. Name it after the behavior, never after a function, class, or variable.
- Drive tests through user interactions: act the way a user or caller would, and assert on what they can observe. Don't assert on internal state or on which internal functions were called.
- Test each piece of code through its edge: a feature's entry point, a shared module's public API, a client or validator at a data boundary, an API endpoint. Don't test private helpers directly.
- Never export a function, widen a module's surface, or add a test-only parameter, flag, or branch so that a test can reach something.
- Replace only what's outside the project's control: the network, the file system, the clock, randomness. Never mock a module the project owns. Fake the network itself, not the project's API client.
- Each test sets up its own state. Wait for a condition, never a fixed delay.
- New behavior gets a test. If you can't write one, say so.

Read `references/practices.md` before writing or changing tests.

## Done means verified

Before saying a change is done, run the check from the project root and read its summary:

    scripts/check.sh

- Every step must say PASS. Report SKIP and WARN steps to the user exactly as printed: they mean something was not verified.
- Lint findings on lines you didn't change are pre-existing. Don't fix unrelated code without asking; mention them.
- If you can't make a step pass, stop and explain why. Don't weaken the check.
