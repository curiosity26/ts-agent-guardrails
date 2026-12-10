#!/usr/bin/env node
// Helper for check.sh. It keeps only the findings that are on changed lines.
//
//   changed-lines.mjs lint <eslint.json> <changed|all> [base]
//       Reads ESLint's JSON output. In "changed" mode, an error counts only when it is
//       on a line that differs from the base (or the file is new).
//   changed-lines.mjs suppressions <file-list.txt> [base]
//       Scans the changed lines of the listed files for comments that switch a check off.
//
// Both print their findings, then a NOTE= line and a STATUS= line (pass, warn, or fail).

import { execFileSync } from 'node:child_process'
import { readFileSync } from 'node:fs'
import { relative } from 'node:path'

const [mode, input, ...rest] = process.argv.slice(2)

/**
 * Line numbers of `file` that differ from `base`.
 * Returns null when every line counts: there is no base, or git doesn't track the file there.
 */
const changedLines = (file, base) => {
	if (!base) {
		return null
	}

	try {
		// "./" makes git read the path from the current folder, not from the top of the repository.
		execFileSync('git', ['cat-file', '-e', `${base}:./${file}`], { stdio: 'ignore' })
	} catch {
		return null
	}

	const diff = execFileSync('git', ['diff', '-U0', base, '--', file], {
		encoding: 'utf8',
		maxBuffer: 256 * 1024 * 1024,
	})
	const lines = new Set()

	for (const match of diff.matchAll(/^@@ -\d+(?:,\d+)? \+(\d+)(?:,(\d+))? @@/gm)) {
		const start = Number(match[1])
		const count = match[2] === undefined ? 1 : Number(match[2])

		for (let line = start; line < start + count; line += 1) {
			lines.add(line)
		}
	}

	return lines
}

const finish = (status, note) => {
	console.log(`NOTE=${note}`)
	console.log(`STATUS=${status}`)
}

const lint = () => {
	const [scope, base] = rest
	const results = JSON.parse(readFileSync(input, 'utf8'))
	let fresh = 0
	let existing = 0

	for (const result of results) {
		const file = relative(process.cwd(), result.filePath)
		const errors = result.messages.filter((message) => message.severity === 2)

		if (errors.length === 0) {
			continue
		}

		const lines = scope === 'all' ? null : changedLines(file, base)

		for (const error of errors) {
			// A fatal error (a parse error, for example) has no rule and always counts.
			if (lines === null || error.fatal || lines.has(error.line)) {
				fresh += 1
				console.log(`${file}:${error.line}:${error.column}  ${error.ruleId ?? 'error'}  ${error.message}`)
			} else {
				existing += 1
			}
		}
	}

	const where = scope === 'all' ? 'in the project' : 'on changed lines'
	const older = existing > 0 ? `; ${existing} pre-existing finding(s) on other lines not counted` : ''

	if (fresh > 0) {
		finish('fail', `${fresh} ESLint error(s) ${where}${older}`)
	} else {
		finish('pass', `no ESLint errors ${where}${older}`)
	}
}

const banned = [
	{ pattern: /@ts-ignore\b/, name: '@ts-ignore' },
	{ pattern: /@ts-nocheck\b/, name: '@ts-nocheck' },
]
const reported = [{ pattern: /\beslint-disable(?:-next-line|-line)?\b/, name: 'eslint-disable' }]

const suppressions = () => {
	const [base] = rest
	const files = readFileSync(input, 'utf8').split('\n').filter(Boolean)
	let failed = 0
	let warned = 0

	for (const file of files) {
		let text

		try {
			text = readFileSync(file, 'utf8')
		} catch {
			continue
		}

		const lines = changedLines(file, base)

		text.split('\n').forEach((content, index) => {
			const line = index + 1

			if (lines !== null && !lines.has(line)) {
				return
			}

			for (const { pattern, name } of banned) {
				if (pattern.test(content)) {
					failed += 1
					console.log(`${file}:${line}  new ${name}: fix the type error instead`)
				}
			}

			for (const { pattern, name } of reported) {
				if (pattern.test(content)) {
					warned += 1
					console.log(`${file}:${line}  new ${name} comment`)
				}
			}
		})
	}

	if (failed > 0) {
		finish('fail', `${failed} new @ts-ignore or @ts-nocheck comment(s)`)
	} else if (warned > 0) {
		finish('warn', `${warned} new eslint-disable comment(s): tell the user where and why`)
	} else {
		finish('pass', 'no new suppression comments')
	}
}

if (mode === 'lint') {
	lint()
} else if (mode === 'suppressions') {
	suppressions()
} else {
	console.error('usage: changed-lines.mjs lint <eslint.json> <changed|all> [base] | suppressions <file-list.txt> [base]')
	process.exit(2)
}
