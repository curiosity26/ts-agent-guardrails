#!/usr/bin/env node
// A stand-in for ESLint, so the tests can run without installing packages.
// It reports one error for every line that contains LINT-ERROR(rule-id), in ESLint's JSON format.
import { readdirSync, readFileSync, statSync } from 'node:fs'
import { join, resolve } from 'node:path'

const walk = (path) => {
	if (path.includes('node_modules') || path.includes('.git') || path.includes('.agents')) {
		return []
	}

	if (statSync(path).isDirectory()) {
		return readdirSync(path).flatMap((entry) => walk(join(path, entry)))
	}

	return /\.(ts|tsx)$/.test(path) ? [path] : []
}

const files = process.argv.slice(2).filter((arg) => !arg.startsWith('-') && arg !== 'json').flatMap(walk)
let failed = false

const results = files.map((file) => {
	const messages = []

	readFileSync(file, 'utf8').split('\n').forEach((text, index) => {
		const match = /LINT-ERROR\(([^)]+)\)/.exec(text)

		if (match) {
			failed = true
			messages.push({ ruleId: match[1], severity: 2, message: `stub finding for ${match[1]}`, line: index + 1, column: 1 })
		}
	})

	return { filePath: resolve(file), messages }
})

console.log(JSON.stringify(results))
process.exit(failed ? 1 : 0)
