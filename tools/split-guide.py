#!/usr/bin/env python3
"""Splits guide/code-style-guide.md into the skill's reference files.

The guide is the single source for everything under
skills/ts-guardrails/references/ that this script lists in FILES. Edit the
guide, then run this script. Hand-written references (the core rules and
diagnostics.md) are left alone.

Usage: tools/split-guide.py           write the reference files
       tools/split-guide.py --check   exit 1 if any reference file is out of date
"""
import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
GUIDE = ROOT / "guide" / "code-style-guide.md"
OUT = ROOT / "skills" / "ts-guardrails" / "references"

# file name -> (title, the guide's "###" sections it holds, in order)
FILES = {
    "practices.md": ("Practices for any project", [
        "Automate Every Rule You Can", "Project Layout", "Testing"]),
    "type-safety.md": ("TypeScript: type safety", [
        "Let the Compiler Guide the Work", "Compiler Settings", "No `any`",
        "Type Guards and Narrowing", "Immutability", "Enums", "Discriminated Unions",
        "Exhaustive Switch Statements", "Types over Interfaces",
        "Giver, Receiver and Concept Types", "Functions"]),
    "data-boundaries.md": ("TypeScript: data boundaries", ["Data Boundaries"]),
    "documentation.md": ("TypeScript: documentation", ["Documentation"]),
    "modules.md": ("TypeScript: layout and modules", ["Suggested Layout", "Modules"]),
    "typescript-testing.md": ("TypeScript: testing tools", ["Testing in TypeScript"]),
    "typescript-lint.md": ("TypeScript: suggested lint rules", ["Suggested Lint Rules for TypeScript"]),
    "react-components.md": ("React: components", [
        "Layout Additions for React", "Component Files", "Function Components", "Decomposition",
        "Composition"]),
    "react-state-and-hooks.md": ("React: state and hooks", ["State Placement", "Hooks"]),
    "react-rendering.md": ("React: rendering", ["Rendering"]),
    "react-testing.md": ("React: testing components", ["Testing React Components"]),
    "react-lint.md": ("React: suggested lint rules", ["Suggested Lint Rules for React"]),
    "react-native.md": ("React Native notes", ["Platform Notes: React Native"]),
}


def slug(heading):
    text = re.sub(r"[^\w\- ]", "", heading.lower())
    return text.replace(" ", "-")


def sections(text):
    """Returns {"### heading": [lines]} for every level-3 section, with its subsections."""
    found, current, fence = {}, None, False
    for line in text.split("\n"):
        if line.lstrip().startswith("```"):
            fence = not fence
        if not fence and re.match(r"#{1,2} ", line):
            current = None
        elif not fence and line.startswith("### "):
            current = line[4:]
            if current in found:
                raise SystemExit(f"split-guide: duplicate section {current!r}")
            found[current] = []
            continue
        if current is not None:
            found[current].append(line)
    return found


def build():
    found = sections(GUIDE.read_text())
    wanted = [name for _, names in FILES.values() for name in names]
    missing = [n for n in wanted if n not in found]
    extra = [n for n in found if n not in wanted]
    if missing or extra:
        raise SystemExit(f"split-guide: update FILES. Missing from the guide: {missing}. Not assigned to a file: {extra}.")

    # Which file each anchor ends up in, so links between files can be rewritten.
    home = {}
    for file, (_, names) in FILES.items():
        for name in names:
            home[slug(name)] = file
            fence = False
            for line in found[name]:
                if line.lstrip().startswith("```"):
                    fence = not fence
                if not fence and re.match(r"#{4,} ", line):
                    home[slug(re.sub(r"^#+ ", "", line))] = file

    built = {}
    for file, (title, names) in FILES.items():
        out = [f"# {title}", "",
               "Generated from `guide/code-style-guide.md` by `tools/split-guide.py`. Edit the guide, not this file.", ""]
        for name in names:
            out.append(f"## {name}")
            fence = False
            for line in found[name]:
                if line.lstrip().startswith("```"):
                    fence = not fence
                if not fence and re.match(r"#{4,} ", line):
                    line = line[1:]  # one level up, like the section itself
                out.append(line)
        text = "\n".join(out).rstrip("\n") + "\n"

        def relink(match):
            anchor = match.group(1)
            if anchor not in home:
                raise SystemExit(f"split-guide: {file} links to #{anchor}, which no reference file holds")
            return f"(#{anchor})" if home[anchor] == file else f"({home[anchor]}#{anchor})"

        built[file] = re.sub(r"\(#([^)]+)\)", relink, text)
    return built


def main():
    built = build()
    if "--check" in sys.argv[1:]:
        stale = [f for f, text in built.items() if not (OUT / f).is_file() or (OUT / f).read_text() != text]
        if stale:
            print("Out of date (run tools/split-guide.py):", ", ".join(stale))
            return 1
        print(f"{len(built)} reference files match the guide")
        return 0
    OUT.mkdir(parents=True, exist_ok=True)
    for file, text in built.items():
        (OUT / file).write_text(text)
        print(f"wrote references/{file} ({len(text.splitlines())} lines)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
