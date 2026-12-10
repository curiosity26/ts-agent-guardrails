#!/usr/bin/env node
// Lists the workspace packages of the project in the current folder, one per line:
//   <folder><TAB><flags><TAB><package name>
// The flags say what the package has, one letter each, or "-" for none:
//   s  a tsconfig.json          c  a "typecheck" script
//   t  a real "test" script     l  a "lint" script        e  an ESLint config
// It reads "workspaces" in package.json (npm, yarn and bun), or the "packages" list in
// pnpm-workspace.yaml (pnpm). It prints nothing when the project isn't a workspace.
//
// check.sh and setup.sh use it. You don't run it yourself.
//
// Globs: a "*" matches within one folder name, and a "**" segment matches any depth.
// A pattern that starts with "!" removes the folders it matches. node_modules and
// folders that start with a dot are never searched.

import { existsSync, readFileSync, readdirSync } from 'node:fs'
import { join } from 'node:path'

const maxDepth = 6

const readJson = (file) => {
	try {
		return JSON.parse(readFileSync(file, 'utf8'))
	} catch {
		return null
	}
}

const unquote = (text) => text.trim().replace(/^(['"])(.*)\1$/, '$2')

/** The workspace globs from pnpm-workspace.yaml. Only its "packages" list is read. */
const pnpmPatterns = () => {
	const found = []
	let inPackages = false

	for (const raw of readFileSync('pnpm-workspace.yaml', 'utf8').split(/\r?\n/)) {
		const line = raw.replace(/\s+#.*$/, '')
		const inline = line.match(/^packages:\s*\[(.*)\]\s*$/)

		if (inline) {
			found.push(...inline[1].split(',').map(unquote).filter(Boolean))
		} else if (/^packages:\s*$/.test(line)) {
			inPackages = true
		} else if (/^\S/.test(line)) {
			inPackages = false
		} else if (inPackages) {
			const item = line.match(/^\s*-\s*(.+?)\s*$/)

			if (item) {
				found.push(unquote(item[1]))
			}
		}
	}

	return found
}

const workspacePatterns = () => {
	const workspaces = readJson('package.json')?.workspaces
	const fromPackageJson = Array.isArray(workspaces) ? workspaces : workspaces?.packages

	if (Array.isArray(fromPackageJson)) {
		return fromPackageJson.filter((pattern) => typeof pattern === 'string')
	}

	return existsSync('pnpm-workspace.yaml') ? pnpmPatterns() : []
}

const subfolders = (folder) => {
	try {
		return readdirSync(folder, { withFileTypes: true })
			.filter((entry) => entry.isDirectory() && entry.name !== 'node_modules' && !entry.name.startsWith('.'))
			.map((entry) => entry.name)
	} catch {
		return []
	}
}

/** A folder and every folder under it, down to the depth limit. */
const withDescendants = (folder, depth = 0) => {
	if (depth >= maxDepth) {
		return [folder]
	}

	return [folder, ...subfolders(folder).flatMap((name) => withDescendants(join(folder, name), depth + 1))]
}

const segmentMatcher = (segment) => {
	const escaped = segment
		.split('*')
		.map((part) => part.replace(/[.+?^${}()|[\]\\]/g, '\\$&'))
		.join('[^/]*')

	return new RegExp(`^${escaped}$`)
}

/** The folders a workspace glob matches, relative to the current folder. */
const expand = (pattern) => {
	const segments = pattern
		.replace(/^\.\//, '')
		.replace(/\/+$/, '')
		.split('/')
		.filter(Boolean)
	let folders = ['.']

	for (const segment of segments) {
		if (segment === '**') {
			folders = folders.flatMap((folder) => withDescendants(folder))
		} else if (segment.includes('*')) {
			const matches = segmentMatcher(segment)

			folders = folders.flatMap((folder) =>
				subfolders(folder)
					.filter((name) => matches.test(name))
					.map((name) => join(folder, name)),
			)
		} else {
			folders = folders.map((folder) => join(folder, segment)).filter((folder) => existsSync(folder))
		}
	}

	return folders
}

const eslintConfigs = [
	'eslint.config.js',
	'eslint.config.mjs',
	'eslint.config.cjs',
	'eslint.config.ts',
	'eslint.config.mts',
	'eslint.config.cts',
	'.eslintrc',
	'.eslintrc.js',
	'.eslintrc.cjs',
	'.eslintrc.json',
	'.eslintrc.yml',
	'.eslintrc.yaml',
]

/** One letter for each thing a package has that a check step can use. */
const flagsFor = (folder, packageJson) => {
	const scripts = packageJson?.scripts ?? {}
	const hasScript = (name) => typeof scripts[name] === 'string' && scripts[name] !== ''
	const flags = [
		existsSync(join(folder, 'tsconfig.json')) ? 's' : '',
		hasScript('typecheck') ? 'c' : '',
		hasScript('test') && !scripts.test.includes('no test specified') ? 't' : '',
		hasScript('lint') ? 'l' : '',
		packageJson?.eslintConfig || eslintConfigs.some((file) => existsSync(join(folder, file))) ? 'e' : '',
	].join('')

	return flags === '' ? '-' : flags
}

const patterns = workspacePatterns()
const excluded = new Set(patterns.filter((pattern) => pattern.startsWith('!')).flatMap((pattern) => expand(pattern.slice(1))))
const folders = new Set(
	patterns
		.filter((pattern) => !pattern.startsWith('!'))
		.flatMap(expand)
		.filter((folder) => folder !== '.' && !excluded.has(folder) && existsSync(join(folder, 'package.json'))),
)

for (const folder of [...folders].sort()) {
	const packageJson = readJson(join(folder, 'package.json'))
	const name = packageJson?.name
	const shown = folder.split('\\').join('/')

	console.log(`${shown}\t${flagsFor(folder, packageJson)}\t${typeof name === 'string' && name !== '' ? name : shown}`)
}
