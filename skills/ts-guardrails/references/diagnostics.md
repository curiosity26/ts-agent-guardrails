# Responding to TypeScript and ESLint errors

Read this before changing code to make an error go away. Each entry gives what the error usually means and the fix that keeps the type system working for you. The fix is never a cast, `any`, `!`, or a suppression comment.

## Start with the right error

- Run the type-check on the whole project and read every error, including the ones in files you didn't edit. Those files depend on what you changed.
- When one change causes many errors, look for what they share. They usually point at one type or signature. Fix that, then type-check again.
- Read to the end of a long error. TypeScript nests its explanation, and the last line names the property or union member that doesn't fit.
- Hover text and docblocks say what a type or function expects. Read the docblock of the declaration the error points at before deciding which side is wrong.

## Type errors

**TS2322 / TS2345: Type 'X' is not assignable to type 'Y'.**
Either the value is wrong or the declared type is. Decide which one, then change that side. If `X` includes `undefined` or `null`, handle the missing case before the assignment. If `X` is `string` and `Y` is a union of string literals, the value lost its literal type: declare the source with `as const`, or type it as the union.

**TS2345: Argument of type '...' is not assignable to parameter of type 'never'.**
This comes from `assertNever` in a `default` case. A member was added to the union, and this `switch` doesn't handle it. Add the `case`. Don't remove the `assertNever` call.

**TS18047 / TS18048 / TS2532: 'x' is possibly 'null' or 'undefined'.**
With `noUncheckedIndexedAccess`, `items[0]` and `record[key]` can be `undefined`. Check for it and decide what the code does when the value is missing: return early, use a default with `??`, or throw an error with a clear message when a missing value is a bug.

**TS18046: 'x' is of type 'unknown'.**
The value hasn't been checked. Pass it through a type guard, or narrow it with `typeof`, `instanceof`, or `Array.isArray`. For a caught error, check `error instanceof Error` first.

**TS2339: Property 'p' does not exist on type 'X'.**
If `X` is a union, narrow to the member that has the property, usually by checking the discriminant (`state.status === 'saved'`). If `X` is a generated type, the data's owner doesn't provide that field: don't add it to a hand-written copy.

**TS2741 / TS2739: Property 'p' is missing in type 'X' but required in type 'Y'.**
A field was added to a type, and this object doesn't supply it. Supply it. When the error is on an object checked with `satisfies`, such as a guard's field list or a lookup table, that's the design working: the table has to cover the new field or member.

**TS2554: Expected N arguments, but got M.**
A function's signature changed. Update every call the compiler lists. Don't make the new parameter optional to quiet the callers unless it's truly optional.

**TS7006 / TS7031: Parameter 'x' implicitly has an 'any' type.**
Give it a type. For a callback, the type usually comes from the function it's passed to, so check that the outer call is typed correctly first.

**TS2578: Unused '@ts-expect-error' directive.**
The error it covered is gone. Delete the comment.

**TS1484 / TS1485: 'X' is a type and must be imported using a type-only import.**
Change the import to `import type { X }`, or mark it inline: `import { type X, y }`.

**TS1294: This syntax is not allowed when 'erasableSyntaxOnly' is enabled.**
The code uses an `enum`, a `namespace`, or a constructor parameter property. Use an `as const` object with a derived union instead of an enum.

## ESLint errors

**`@typescript-eslint/no-unsafe-assignment`, `no-unsafe-member-access`, `no-unsafe-call`, `no-unsafe-argument`, `no-unsafe-return`**
An `any` is leaking in, often from `JSON.parse`, `response.json()`, or an untyped library. Type the value as `unknown` where it enters, then pass it through a guard.

**`@typescript-eslint/consistent-type-assertions`, `no-non-null-assertion`**
Replace the assertion with a check. See "Type Guards and Narrowing" in `references/type-safety.md`.

**`@typescript-eslint/switch-exhaustiveness-check`**
Add the missing `case`. Keep `default: return assertNever(value)`.

**`@typescript-eslint/no-deprecated`**
Read the `@deprecated` docblock on the declaration. It names the replacement.

**`jsdoc/require-jsdoc`, `jsdoc/require-throws`, `jsdoc/informative-docs`**
Write the docblock the way `references/documentation.md` describes. A docblock that only restates the name doesn't satisfy the rule or the reader.

**`no-restricted-imports` (`../`), `import/order`, `import/no-default-export`**
See `references/modules.md`.

## When the fix isn't in your code

- A library's types are wrong: wrap the call in one small typed function with a guard, or correct the types in a declaration file. Tell the user.
- The rule itself seems wrong for this case: stop and ask the user. An exception belongs in the lint config, where it's visible, not in a disable comment.
