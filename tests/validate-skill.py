#!/usr/bin/env python3
"""Checks each skill in skills/ against the Agent Skills specification
(https://agentskills.io/specification) and this repo's conventions:

- frontmatter fields and their limits; the name matches the folder
- SKILL.md stays under 500 lines
- every path SKILL.md and the references mention exists, and every bundled
  file is mentioned in SKILL.md (otherwise agents can't find it)
- metadata.version matches VERSION
- scripts are executable
- the reference files generated from guide/code-style-guide.md are up to date
- the guide's examples: a section's last example is a Do, and every example
  carries its mark inside the code fence (see check_examples)

Exits 1 and lists the problems if any check fails. Needs only the standard library.
"""
import os
import pathlib
import re
import subprocess
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
ALLOWED_KEYS = {"name", "description", "license", "compatibility", "metadata", "allowed-tools"}
NAME_RE = re.compile(r"^[a-z0-9]+(-[a-z0-9]+)*$")
SKILL_PATH_RE = re.compile(r"(?<![\w./-])((?:references|scripts|assets)/[A-Za-z0-9_./-]+)")
BARE_MD_RE = re.compile(r"`([a-z0-9-]+\.md)`")

problems = []


def problem(path, message):
    problems.append(f"{path.relative_to(ROOT)}: {message}")


def parse_frontmatter(text):
    """Parses the flat YAML used in SKILL.md: top-level scalars and one level of mapping."""
    match = re.match(r"---\n(.*?)\n---\n", text, re.S)
    if not match:
        return None, text
    data, current = {}, None
    for line in match.group(1).splitlines():
        if not line.strip() or line.lstrip().startswith("#"):
            continue
        indented = line.startswith((" ", "\t"))
        key, sep, value = line.strip().partition(":")
        if not sep:
            raise ValueError(f"can't parse frontmatter line: {line!r}")
        value = value.strip()
        if len(value) >= 2 and value[0] == value[-1] and value[0] in "'\"":
            value = value[1:-1]
        if indented:
            if current is None:
                raise ValueError(f"indented line outside a mapping: {line!r}")
            data[current][key] = value
        elif value:
            data[key], current = value, None
        else:
            data[key], current = {}, key
    return data, text[match.end():]


def check_skill(folder):
    skill_md = folder / "SKILL.md"
    if not skill_md.is_file():
        problem(folder, "no SKILL.md")
        return
    text = skill_md.read_text()
    try:
        front, body = parse_frontmatter(text)
    except ValueError as err:
        problem(skill_md, str(err))
        return
    if front is None:
        problem(skill_md, "no YAML frontmatter between --- lines")
        return

    for key in sorted(set(front) - ALLOWED_KEYS):
        problem(skill_md, f"unknown frontmatter field {key!r}")

    name = front.get("name", "")
    if not (1 <= len(name) <= 64) or not NAME_RE.match(name):
        problem(skill_md, f"name {name!r} must be 1-64 lowercase letters, digits, and single hyphens")
    if name != folder.name:
        problem(skill_md, f"name {name!r} must match the folder name {folder.name!r}")

    description = front.get("description", "")
    if not (1 <= len(description) <= 1024):
        problem(skill_md, f"description must be 1-1024 characters (it is {len(description)})")
    if len(front.get("compatibility", "")) > 500:
        problem(skill_md, "compatibility must be at most 500 characters")
    metadata = front.get("metadata", {})
    if not isinstance(metadata, dict):
        problem(skill_md, "metadata must be a mapping")
        metadata = {}

    version = (ROOT / "VERSION").read_text().strip()
    if metadata.get("version") != version:
        problem(skill_md, f"metadata.version {metadata.get('version')!r} must match VERSION {version!r}")

    if len(text.splitlines()) >= 500:
        problem(skill_md, "SKILL.md must stay under 500 lines; move detail into references/")

    # Paths mentioned in SKILL.md and the references must exist.
    mentioned = set()
    for doc in [skill_md, *sorted((folder / "references").glob("*.md"))]:
        doc_text = doc.read_text()
        for raw in SKILL_PATH_RE.findall(doc_text):
            rel = raw.rstrip(".")
            if doc == skill_md:
                mentioned.add(rel.rstrip("/"))
            if not (folder / rel).exists():
                problem(doc, f"mentions {rel}, which does not exist")
        if doc != skill_md:
            for bare in BARE_MD_RE.findall(doc_text):
                if not (doc.parent / bare).exists():
                    problem(doc, f"mentions {bare}, which does not exist in {doc.parent.name}/")

    # Every bundled file must be discoverable from SKILL.md.
    for path in sorted(folder.rglob("*")):
        if path.is_file() and path != skill_md and path.name != ".DS_Store":
            rel = path.relative_to(folder).as_posix()
            if rel not in mentioned:
                problem(path, "is not mentioned in SKILL.md, so agents won't find it")

    for script in sorted((folder / "scripts").glob("*")):
        if script.is_file() and not os.access(script, os.X_OK):
            problem(script, "is not executable")


DO_LABEL_RE = re.compile(r"^Do\b.*:$")
DONT_LABEL_RE = re.compile(r"^Don't\b.*:$")
PATH_LINE_RE = re.compile(r"^// [\w@./-]+\.(?:tsx?|mjs)\b")


def check_examples(guide):
    """Agents tend to copy the last code block they read, and often read a block
    without the label above it. So in every section the Don't examples come
    before the Do, and each example says inside its fence which one it is."""
    section, mode, fence, labels = None, None, None, []

    def end_section():
        if labels and "dont" in labels and labels[-1] != "do":
            problem(guide, f"section '{section}' ends on a Don't example; put the Do after it")

    for number, line in enumerate(guide.read_text().split("\n"), 1):
        if line.startswith("```"):
            if fence is None:
                fence = []
                continue
            body = [l for l in fence if l.strip()]
            first = body[0] if body else ""
            if mode == "dont":
                if first != "// ❌ Don't" and not first.startswith("// ❌ Don't:"):
                    problem(guide, f"line {number}: a Don't example must start with `// ❌ Don't`")
                if len(body) > 1 and PATH_LINE_RE.match(body[1]) and not body[1].endswith(" (anti-pattern)"):
                    problem(guide, f"line {number}: a Don't example's file path must end with ` (anti-pattern)`")
            elif mode == "do":
                if first != "// ✅ Do":
                    problem(guide, f"line {number}: a Do example must start with `// ✅ Do`")
                if any("❌" in l for l in fence):
                    problem(guide, f"line {number}: a Do example has a ❌ mark")
            if mode:
                labels.append(mode)
            fence = None
            continue
        if fence is not None:
            fence.append(line)
            continue
        if line.startswith("#"):
            end_section()
            section, mode, labels = line.lstrip("# "), None, []
        elif DONT_LABEL_RE.match(line.strip()):
            mode = "dont"
        elif DO_LABEL_RE.match(line.strip()):
            mode = "do"
    end_section()


def main():
    folders = sorted(p for p in (ROOT / "skills").iterdir() if p.is_dir())
    if not folders:
        problems.append("skills/: no skills found")
    for folder in folders:
        check_skill(folder)
    if not os.access(ROOT / "install.sh", os.X_OK):
        problems.append("install.sh: is not executable")

    check_examples(ROOT / "guide" / "code-style-guide.md")

    split = subprocess.run([sys.executable, str(ROOT / "tools" / "split-guide.py"), "--check"],
                           capture_output=True, text=True)
    if split.returncode != 0:
        problems.append("references: " + (split.stdout + split.stderr).strip())

    if problems:
        print("Skill validation failed:")
        for p in problems:
            print(f"  {p}")
        return 1
    print(f"Validated {len(folders)} skill(s): " + ", ".join(f.name for f in folders))
    return 0


if __name__ == "__main__":
    sys.exit(main())
