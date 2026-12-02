#!/bin/bash
# SYSA-001: run the full test suite and write docs/TEST-REPORT.md, one row per requirement in
# docs/ACCEPTANCE-CRITERIA.md. A row is PASS only when every listed test class ran and every test passed.
# usage: scripts/test-report.sh [destination]   (default: an iPhone 17 Pro simulator)
set -u
cd "$(dirname "$0")/.." || exit 1
DEST="${1:-platform=iOS Simulator,name=iPhone 17 Pro}"
BUNDLE="$(mktemp -d)/report.xcresult"
xcodebuild test -project Astroship-Apple-Apps.xcodeproj -scheme Astroship-Apple-Apps \
  -destination "$DEST" -resultBundlePath "$BUNDLE" > "${TMPDIR:-/tmp}/astroship-test-report.log" 2>&1
RC=$?
xcrun xcresulttool get test-results tests --path "$BUNDLE" > "$BUNDLE.json" 2>/dev/null
python3 - "$BUNDLE.json" "$RC" <<'PY'
import json, re, sys, datetime, collections
path, rc = sys.argv[1], int(sys.argv[2])
try:
    data = json.load(open(path))
except Exception as e:
    print(f"no test results could be read ({e}); xcodebuild exit {rc}"); sys.exit(2)
classes = collections.defaultdict(lambda: collections.Counter())
def walk(node, cls=None):
    kind = node.get("nodeType")
    if kind == "Test Suite": cls = node.get("name")
    if kind == "Test Case":
        result = node.get("result", "Unknown")
        classes[cls][result] += 1
    for child in node.get("children", []): walk(child, cls)
for n in data.get("testNodes", []): walk(n)
rows = []
for line in open("docs/ACCEPTANCE-CRITERIA.md"):
    m = re.match(r"\|\s*([A-Z]{4}-\d{3})\s*\|(.+)\|\s*([A-Za-z, ]+?)\s*\|\s*$", line)
    if m: rows.append((m.group(1), m.group(2).strip(), [c.strip() for c in m.group(3).split(",")]))
total = sum(sum(c.values()) for c in classes.values())
passed = sum(c["Passed"] for c in classes.values())
out = [f"# Test report (SYSA-001)\n",
       f"Generated {datetime.datetime.now().astimezone().isoformat(timespec='seconds')} by scripts/test-report.sh.",
       f"Suite: {total} tests, {passed} passed, xcodebuild exit {rc}.\n",
       "| ID | verdict | classes (passed/ran) | criterion |", "|---|---|---|---|"]
bad = 0
for rid, crit, cls in rows:
    parts, ok = [], True
    for c in cls:
        counts = classes.get(c)
        if not counts: parts.append(f"{c} NOT RUN"); ok = False; continue
        n, p = sum(counts.values()), counts["Passed"]
        parts.append(f"{c} {p}/{n}")
        if p != n: ok = False
    bad += not ok
    out.append(f"| {rid} | {'PASS' if ok else 'FAIL'} | {'; '.join(parts)} | {crit} |")
out.append(f"\n{len(rows) - bad} of {len(rows)} acceptance rows PASS.")
open("docs/TEST-REPORT.md", "w").write("\n".join(out) + "\n")
print("\n".join(out[2:3]), f"\n{len(rows)-bad}/{len(rows)} rows PASS")
sys.exit(1 if bad or rc else 0)
PY
