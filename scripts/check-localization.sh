#!/usr/bin/env bash
set -euo pipefail

# KeyTick — verifies that every user-facing string has a translation.
# The compiler itself reports the keys, so nothing is missed or guessed.
# Usage: ./scripts/check-localization.sh

cd "$(dirname "$0")/.."
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

swift build --scratch-path "$WORK/build" \
    -Xswiftc -emit-localized-strings \
    -Xswiftc -emit-localized-strings-path -Xswiftc "$WORK/build" > "$WORK/log" 2>&1 \
    || { cat "$WORK/log"; exit 1; }

python3 - "$WORK/build" Resources/*.lproj/Localizable.strings <<'PY'
import glob, json, plistlib, re, subprocess, sys

keys = set()
for path in glob.glob(sys.argv[1] + "/**/*.stringsdata", recursive=True):
    if "DemoMode" in path:
        continue
    for table in json.load(open(path)).get("tables", {}).values():
        keys.update(entry["key"] for entry in table)
# Pure placeholders and symbols need no translation.
keys = {k for k in keys if re.search(r"[^\W\d_]{2}", re.sub(r"%(\d+\$)?(lld|@|d)", "", k))}
if not keys:
    sys.exit("No strings were extracted; the compiler flags may have changed.")

def specifiers(text):
    found = re.findall(r"%(?:(\d+)\$)?(lld|@|d)", text)
    return sorted((int(n) if n else i + 1, kind) for i, (n, kind) in enumerate(found))

failed = False
for path in sys.argv[2:]:
    data = subprocess.check_output(["plutil", "-convert", "xml1", "-o", "-", path])
    table = plistlib.loads(data)
    if "/en.lproj/" in path:
        continue  # English is the source language.
    problems = [f"missing: {k}" for k in sorted(keys - table.keys())]
    problems += [f"unused: {k}" for k in sorted(table.keys() - keys)]
    problems += [f"placeholders differ: {k}" for k in sorted(keys & table.keys()) if specifiers(k) != specifiers(table[k])]
    print(f"{path}: {len(table)} strings, {len(problems)} problems")
    for problem in problems:
        print("  " + problem)
    failed |= bool(problems)
sys.exit(failed)
PY
