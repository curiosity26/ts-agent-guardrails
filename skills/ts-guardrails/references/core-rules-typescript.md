# TypeScript core rules

These rules apply to every TypeScript change. Paths are relative to the `ts-guardrails` skill folder.

## Let the compiler guide the work

A type error is the compiler telling you what the change still needs. After every change, type-check the whole project, not only the files you touched. An error in a file you didn't edit is the rest of your change.

Never make a type error go away with any of these. If you believe one is truly needed, ask the user first and explain why:

- `any`, in any position.
- A type assertion: `value as T`, `<T>value`, or `value as unknown as T`. `as const` is fine.
- A non-null assertion (`value!`) or a definite assignment assertion (`let value!: T`).
- `// @ts-ignore`, `// @ts-nocheck`, or an `eslint-disable` comment. `// @ts-expect-error` is allowed only with a reason on the same line.
- Making a property optional, widening a type to `string` or `unknown`, or adding a `default` case that swallows unhandled union members.

Fix the cause instead:

- A value might be `null` or `undefined`: narrow it, and decide what happens when it's missing.
- A type is truly unknown (parsed JSON, a caught error): use `unknown` and narrow it with a type guard that checks every field.
- Data comes from another system: use the generated type for it and pass the value through a guard. Never hand-write a copy of a type another system owns.
- A value can be one of several shapes: model it as a discriminated union, and end every `switch` on it with `default: return assertNever(value)`.

Read `references/diagnostics.md` when an error's cause isn't obvious, and `references/type-safety.md` for the full rules.

## Write types that produce useful errors

- Give every exported function explicit parameter and return types.
- Name object types that are exported or used in more than one place.
- Use `type`, not `interface`. Use an `as const` object with a derived union, not `enum`.
- Mark properties `readonly` and arrays `readonly T[]`. Use `const`. Return new objects and arrays instead of changing the ones passed in.
- Use `??` for defaults. Use `||` only for strings, when an empty string should get the default too.
- Check lookup tables and guards against their type with `satisfies`, so adding a union member or a field is a compile error until they handle it.

## Keep what a function gives apart from what a function needs

- A type that says what a function or context **returns** (`Use<Domain>Result`, `<Thing>ContextValue`) belongs to that function. Never use it, or a piece of it (`UseX['y']`, `ReturnType<typeof useX>`, `Pick<UseX, ...>`), to type another function's parameter or a component's props.
- Write a parameter or props type next to the code that needs it, even when it matches a return type today. Where the two meet, TypeScript checks that what is given satisfies what is needed, so a change on either side fails at that boundary and not deep inside the receiver. When it fails, fix what the caller passes before reworking the receiver.
- Never borrow another component's props either: no `ChildProps['x']`, `Pick<ChildProps, ...>`, `Omit<ChildProps, ...>`, `ComponentProps<typeof Child>`. A component that forwards a value to a child declares the value's type itself, or uses a concept type for it. Props of a library's component are its own concept, and may be used.
- A type that names a thing in the domain (`PressEvent`, `CACertificate`) is neither. Share it freely.
- Keep a shared type in its own file, never in the hook's or component's file it came from.

Details are in `references/type-safety.md`.

## Document what the types can't say

- Every exported function and type has a `/** */` docblock in TSDoc syntax.
- A function's docblock says what it does, what it's for, and when to use something else. Add `@throws` for every error it throws on purpose, and `@param` or `@returns` when the name and type don't tell the whole story.
- A type's docblock says what it represents, where its values come from, and where not to use it. Document a property when its name and type leave something out: units, ranges, what `null` means.
- Say what a reader can't see, however little the code around you says. Read what your type comes from and what uses it to find the facts (where a value comes from, when it changes, what `null` means, what a caller must do), then write them down. Don't take neighbouring docblocks as the bar: they may be thin. A docblock is deep enough when someone who has never seen the code could use the thing correctly from it alone. A property that holds an object, a function or another type always gets one, as does a state (which values occur when) and a type you declare to stand apart from another (what it's for, and why it's separate).
- Don't restate names or repeat types. Update the docblock in the same change as the code.
- Read the docblock of a function or type before you use it.

Details are in `references/documentation.md`.

## Modules

- One exported function, component, or class per file, plus the types that belong to it. Named exports only. The file is named after its export.
- Group imports: packages, then project-alias imports, then relative imports. Import siblings with `./`. Never import with `../`.
- Use `import type` for types.
- No import cycles, type-only imports included. A hook imports its context, never the reverse; the context owns its value type.

Details are in `references/modules.md`.

## Use only what the project uses

Before writing code, find the project's TypeScript version, `tsconfig.json` settings, package manager, test runner, and lint config. Match them. Don't change `tsconfig.json`, the lint config, or `package.json` dependencies to make your change pass.

The package manager is the one named in `packageManager` in `package.json`, or else the one whose lockfile is in the project. Run only that one, and never add a second lockfile. In a workspace, run a package's scripts from that package's folder, and add a dependency to the package that uses it, not to the root.

The project's own lint config decides which lint rules apply. The lint rules in `references/typescript-lint.md` are suggestions for the team, not something to add on your own.
