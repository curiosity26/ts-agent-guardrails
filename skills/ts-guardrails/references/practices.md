# Practices for any project

Generated from `guide/code-style-guide.md` by `tools/split-guide.py`. Edit the guide, not this file.

## Automate Every Rule You Can

Every rule that can be a check should be one. People and coding agents both follow a failing check far more reliably than a paragraph of prose.

- Prefer the strictest tool that can express the rule: the compiler first, then a linter, then a CI script. Use prose only for what none of them can check.
- Share the configuration between projects, for example as a shared lint config package, so new projects get all of it from day one.
- Treat a failing check as information about the code. Fix the cause. Don't silence the check, loosen it, or skip it to get a change through.
- When a rule has exceptions, put them in the tool's configuration, where they're visible in one place. Don't scatter disable comments through the code.
- Requirements and suggestions are different things. In this guide, compiler settings and tests are requirements. Lint rules are suggestions, because linting is more a matter of team preference and tooling. Automate what the team has agreed to, and don't tighten a project's checks as a side effect of another change.

## Project Layout

The right folder structure depends on the project. Frameworks often decide part of it for you: Expo Router and the Next.js App Router, for example, turn the `app/` folder into routes. So this guide doesn't require one layout. It does require that every project **has** a layout, written down where contributors will find it, such as the README or a `docs/` page. The layout should say where each kind of code goes, so new code has an obvious home.

Whatever the layout, these principles apply:

- **Follow your framework's conventions first.** Where a framework dictates structure, use it, and organize the rest of the code around it.
- **Pick one organizing principle at each level and stick to it.** Mixing technical layers (`hooks/`, `utils/`) with domain areas (`recorder/`) in the same folder makes it unclear where new code belongs.
- **Keep code that talks to another system in one place.** API clients, native bridges and database access belong together with the types and checks for the data they exchange.
- **Make dependencies point one way.** Decide which areas may depend on which, and enforce it with a check. Code that's shared shouldn't depend on code that's specific.
- **Don't let catch-all folders grow.** A folder like `utils/` or `helpers/` that accepts anything soon holds unrelated code. Give shared code a home named after what it does.
- **Don't name a folder after a platform** (`windows`, `native`, `web`, `ios`) unless it holds that platform's code.

Part 2 has a [suggested layout](modules.md#suggested-layout) for TypeScript projects.

## Testing

Tests exist so we can change code with confidence. A good test fails when behavior breaks and keeps passing when only the implementation changes. A test that breaks during a refactor that changed no behavior is a cost, not a safety net: it slows the change down and teaches people to update tests without reading them.

For the tools that apply these practices, see [Testing in TypeScript](typescript-testing.md#testing-in-typescript) and [Testing React Components](react-testing.md#testing-react-components).

### Describe Behavior

Write tests in a behavior-driven (BDD) style, especially for user interfaces. Each test describes one behavior in the terms a user or caller would use, structured as [Given–When–Then](https://martinfowler.com/bliki/GivenWhenThen.html):

- **Given** the starting state: what data exists, what's been set up.
- **When** the action happens: what the user or caller does.
- **Then** the outcome: what they can now see or get back.

Group tests by the given and when parts, for example with nested `describe` blocks, so the test names read as sentences: "DataList, given a list with items, when the user searches, shows only matching items". Name tests after behavior, never after functions, classes or variables. Each test checks one behavior.

### Drive Tests Through User Interactions

Users drive the software, so user interactions drive the tests. Act the way a user would, and assert on what the user would see.

- **For a user interface**, render it, interact with it the way a user does, and assert on what's on the screen. Find elements the way users and assistive technology do, by their role and visible name, not by internal IDs or class names.
- **For a backend**, name tests after the user action they serve ("when a user saves a playlist, it appears in their library") and exercise the endpoint that action calls, not the internals behind it.
- **For a library or command-line tool**, the user is the caller. Call the public API or run the command, and assert on what comes back.
- **In a full-stack application**, the same rule holds on every layer. A few end-to-end tests cover the critical journeys through the real user interface and backend together.
- Assert on outcomes the user or caller can observe. Don't assert on internal state, private fields, or which internal functions were called.
- Wait for asynchronous results by waiting for the outcome, never with a fixed delay.

### Test at the Edges of a Domain

Test each piece of code through its edge: the public surface that the rest of the project, or the user, actually uses. Typical edges are:

- a feature's entry point, such as a screen or a command, tested through user interactions,
- a shared module that other areas of the project use, tested through its public API,
- a client or validator at a data boundary, tested with good and bad input,
- an API endpoint.

Everything behind an edge, such as helpers, internal classes and child components, is covered through that edge. Fowler calls these [sociable tests](https://martinfowler.com/bliki/UnitTest.html): the unit under test uses its real collaborators, and only the outside world is replaced.

Tests can miss the edge in two directions:

- **Too low.** Testing a private helper, an internal class or a state transition directly ties the test to how the code is built today. Refactor it and the test breaks even though nothing the user sees has changed.
- **Too high.** Testing every case end to end is slow and flaky, and a failure doesn't say where the problem is. Follow [The Practical Test Pyramid](https://martinfowler.com/articles/practical-test-pyramid.html): push each test down to the lowest edge that still exercises the behavior, keep broad end-to-end tests for the critical journeys, and don't repeat the same check at several levels.

### Don't Expose Code Just for Tests

Never export a function, make a method public, or widen a module's surface just so a test can reach it. If a test seems to need direct access to something private, test it through its edge instead. If that's truly awkward, it's a design signal: the private piece is probably a separate responsibility. Move it out as a real unit with its own public role.

The same goes for other test-only hooks into production code. Don't add parameters, flags, or "if running under test" branches that exist only for tests.

### Test Doubles

Replace only what's outside your code's control: the network, the file system, native modules, the clock, randomness. Never mock modules you own. A test that mocks your own modules is tied to how the code is wired together, not to what it does.

Fowler's [test double](https://martinfowler.com/bliki/TestDouble.html) terms make it easier to say what you need:

- **Fake:** a working but simplified implementation, like a fake server or an in-memory store. Prefer fakes at boundaries.
- **Stub:** returns canned answers, like a fixed clock time.
- **Spy:** a stub that also records how it was called. Use it for a callback whose call *is* the behavior, like an `onSelect` handler.
- **Mock:** checks that specific calls happened. Avoid mocks for anything else, because they test interactions instead of outcomes (see [Mocks Aren't Stubs](https://martinfowler.com/articles/mocksArentStubs.html)).

For network calls, fake the network itself, never your own API client or data-access code. That way, the project's real data access, validation and error handling all run in the test.

### Keep Tests Deterministic

A test that fails at random teaches everyone to ignore failures. Fowler's [Eradicating Non-Determinism in Tests](https://martinfowler.com/articles/nonDeterminism.html) covers the usual causes:

- **Isolation.** Each test sets up its own state and doesn't depend on test order. Watch for state that outlives a test, like module-level caches, global variables and shared databases.
- **Asynchrony.** Wait for a condition, never a fixed delay.
- **Time.** Control the clock with a fake instead of reading the real time.
- **Remote services.** Never call real services from unit or component tests. Use fakes, and check them against the real service with [contract tests](https://martinfowler.com/bliki/ContractTest.html).

Fix a flaky test right away, or quarantine it with a tracked issue. Never retry until it passes.

### Coverage

Use coverage to find code that has no tests, not as a target. A coverage number is easy to raise with tests that assert nothing useful. Fowler's [Test Coverage](https://martinfowler.com/bliki/TestCoverage.html) puts it plainly: what matters is that few bugs reach production and that people can change code without fear.
