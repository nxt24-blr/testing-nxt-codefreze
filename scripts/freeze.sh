#!/usr/bin/env bash
# NXT24 code freeze: snapshot the last commit on main at or before the cutoff.
# Env: FREEZE_CUTOFF (required, ISO-8601 with offset), ACTOR, EVENT, RUN_URL.
# Optional: FREEZE_BRANCH (default main).
# Portable: bash 3.2 (macOS) and ubuntu.
set -euo pipefail

FOLDER="nxt24-final-submission-version-0"
BRANCH="${FREEZE_BRANCH:-main}"
CUTOFF="${FREEZE_CUTOFF:-}"
ACTOR="${ACTOR:-unknown}"
EVENT="${EVENT:-local}"
RUN_URL="${RUN_URL:-n/a (local run)}"

die() { echo "ERROR: $*" >&2; exit 1; }

[ -n "$CUTOFF" ] || die "FREEZE_CUTOFF is not set (e.g. 2026-12-11T10:00:00+05:30)"

ROOT="$(git rev-parse --show-toplevel)"
cd "$ROOT"

# Cutoff -> epoch using git's own date parser (no GNU/BSD date differences).
CUT_ARG="$(git rev-parse --before="$CUTOFF" 2>/dev/null || true)"
case "$CUT_ARG" in
  --min-age=*) CUTOFF_EPOCH="${CUT_ARG#--min-age=}" ;;
  *) die "could not parse FREEZE_CUTOFF: $CUTOFF" ;;
esac

git rev-parse --verify --quiet "$BRANCH^{commit}" >/dev/null || die "branch '$BRANCH' not found"

# First commit (newest first) whose committer time is <= cutoff.
FROZEN=""
while read -r sha ct; do
  if [ "$ct" -le "$CUTOFF_EPOCH" ]; then FROZEN="$sha"; break; fi
done <<EOF
$(git log "$BRANCH" --format='%H %ct')
EOF
[ -n "$FROZEN" ] || die "no commit on '$BRANCH' at or before cutoff $CUTOFF"

SHORT="$(git rev-parse --short=7 "$FROZEN")"
ZIP_NAME="${FOLDER}_${SHORT}.zip"

# Idempotent: replace folder contents.
rm -rf "$FOLDER"
mkdir -p "$FOLDER"

git archive --format=zip -o "$FOLDER/$ZIP_NAME" "$FROZEN" -- . ":(exclude)$FOLDER"

if command -v sha256sum >/dev/null 2>&1; then
  ZIP_SHA="$(sha256sum "$FOLDER/$ZIP_NAME" | awk '{print $1}')"
else
  ZIP_SHA="$(shasum -a 256 "$FOLDER/$ZIP_NAME" | awk '{print $1}')"
fi

{
  echo "# NXT24 Code Freeze Manifest"
  echo
  echo "- Cutoff: $CUTOFF"
  echo "- Frozen branch: $BRANCH"
  echo "- Frozen commit: $FROZEN"
  echo "- Last commit author: $(git log -1 --format='%an' "$FROZEN")"
  echo "- Last commit email: $(git log -1 --format='%ae' "$FROZEN")"
  echo "- Last commit date: $(git log -1 --format='%cI' "$FROZEN")"
  echo "- Last commit message: $(git log -1 --format='%s' "$FROZEN")"
  echo "- Triggered by: $ACTOR"
  echo "- Event: $EVENT"
  echo "- Run URL: $RUN_URL"
  echo "- Zip: $ZIP_NAME"
  echo "- Zip SHA256: $ZIP_SHA"
  echo
  echo "## Contributors (git shortlog -sne)"
  echo
  echo '```'
  git shortlog -sne "$FROZEN"
  echo '```'
  echo
  echo "## Commit log (hash | author <email> | date | subject)"
  echo
  echo '```'
  git log "$FROZEN" --format='%H | %an <%ae> | %cI | %s'
  echo '```'
} > "$FOLDER/FREEZE-MANIFEST.md"

echo "Frozen commit: $FROZEN"
echo "Zip:           $FOLDER/$ZIP_NAME"
echo "SHA256:        $ZIP_SHA"
echo "Manifest:      $FOLDER/FREEZE-MANIFEST.md"
