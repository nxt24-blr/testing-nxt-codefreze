#!/usr/bin/env bash
# Verify a freeze output. Usage: scripts/verify-freeze.sh <cutoff-iso>
# (or set FREEZE_CUTOFF). Optional: FREEZE_BRANCH (default main).
set -euo pipefail

FOLDER="nxt24-final-submission-version-0"
BRANCH="${FREEZE_BRANCH:-main}"
CUTOFF="${1:-${FREEZE_CUTOFF:-}}"
FAILS=0

pass() { echo "PASS: $*"; }
fail() { echo "FAIL: $*" >&2; FAILS=$((FAILS + 1)); }

[ -n "$CUTOFF" ] || { echo "usage: $0 <cutoff-iso>" >&2; exit 2; }
cd "$(git rev-parse --show-toplevel)"

if [ -d "$FOLDER" ]; then pass "folder $FOLDER exists"; else echo "FAIL: folder $FOLDER missing" >&2; exit 1; fi

MANIFEST="$FOLDER/FREEZE-MANIFEST.md"
[ -f "$MANIFEST" ] || { echo "FAIL: manifest missing" >&2; exit 1; }
ZIP_NAME="$(sed -n 's/^- Zip: //p' "$MANIFEST")"
WANT_SHA="$(sed -n 's/^- Zip SHA256: //p' "$MANIFEST")"
COMMIT="$(sed -n 's/^- Frozen commit: //p' "$MANIFEST")"
ZIP="$FOLDER/$ZIP_NAME"
[ -n "$ZIP_NAME" ] && [ -f "$ZIP" ] || { echo "FAIL: zip '$ZIP' not found" >&2; exit 1; }

# 1. zip integrity
if unzip -tq "$ZIP" >/dev/null 2>&1; then pass "unzip -t"; else fail "unzip -t reports corruption"; fi

# 2. SHA256 matches manifest
if command -v sha256sum >/dev/null 2>&1; then
  GOT_SHA="$(sha256sum "$ZIP" | awk '{print $1}')"
else
  GOT_SHA="$(shasum -a 256 "$ZIP" | awk '{print $1}')"
fi
if [ "$GOT_SHA" = "$WANT_SHA" ]; then pass "SHA256 matches manifest"; else fail "SHA256 mismatch (manifest $WANT_SHA, actual $GOT_SHA)"; fi

# 3. zip must not contain the freeze folder
if unzip -Z1 "$ZIP" 2>/dev/null | grep -q "^$FOLDER"; then
  fail "zip contains $FOLDER"
else
  pass "zip does not contain $FOLDER"
fi

# 4. no post-cutoff changes: frozen commit is not after the cutoff, and the
#    zip contents equal a fresh archive of the frozen commit.
CUT_ARG="$(git rev-parse --before="$CUTOFF" 2>/dev/null || true)"
EPOCH="${CUT_ARG#--min-age=}"
CT="$(git log -1 --format=%ct "$COMMIT" 2>/dev/null || echo 0)"
if [ -n "$EPOCH" ] && [ "$CT" -le "$EPOCH" ] 2>/dev/null; then
  pass "frozen commit is at or before cutoff"
else
  fail "frozen commit is after cutoff (or cutoff unparseable)"
fi
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
if git archive --format=zip -o "$TMP/ref.zip" "$COMMIT" -- . ":(exclude)$FOLDER" 2>/dev/null \
   && cmp -s "$TMP/ref.zip" "$ZIP"; then
  pass "zip is byte-identical to git archive of frozen commit (no later changes)"
else
  fail "zip differs from git archive of frozen commit"
fi
# Every file in the zip must be unchanged by any commit after the cutoff
# being absent: no commit newer than cutoff may be an ancestor of the frozen commit.
LATE="$(git rev-list "$COMMIT" --since="@$((EPOCH + 1))" 2>/dev/null | wc -l | tr -d ' ')"
if [ "$LATE" = "0" ]; then pass "no post-cutoff commits in frozen history"; else fail "$LATE post-cutoff commit(s) in frozen history"; fi

# 5. manifest commit is an ancestor of main
if git merge-base --is-ancestor "$COMMIT" "$BRANCH" 2>/dev/null; then
  pass "manifest commit is an ancestor of $BRANCH"
else
  fail "manifest commit is not an ancestor of $BRANCH"
fi

if [ "$FAILS" -eq 0 ]; then echo "ALL CHECKS PASSED"; else echo "$FAILS CHECK(S) FAILED" >&2; exit 1; fi
