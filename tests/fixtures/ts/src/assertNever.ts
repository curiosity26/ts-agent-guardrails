/**
 * Fails when a `switch` reaches a case its union type doesn't know about.
 *
 * Call it in the `default` case of every `switch` on a union. If a member is added to the union
 * later, the call stops compiling until the `switch` handles the new member.
 *
 * @param value - The value the `switch` didn't handle.
 * @throws {@link TypeError} always, with the unhandled value in the message.
 */
export const assertNever = (value: never): never => {
	throw new TypeError(`Unhandled value: ${JSON.stringify(value)}`)
}
