#!/usr/bin/env bash
# =============================================================================
#  Lonter OS - one-command GitHub Actions builder
#
#  Creates a GitHub repo, pushes the source, waits for the x86_64 build,
#  downloads the finished ISO to /sdcard/Download and verifies its SHA-256.
#
#  Usage:
#      bash github-build.sh
#  or:
#      GH_TOKEN=ghp_xxx bash github-build.sh
#
#  Token needed (classic): scopes "repo" and "workflow".
#  Create one at: https://github.com/settings/tokens/new?scopes=repo,workflow
# =============================================================================
set -Eeuo pipefail

SRC_DIR="${SRC_DIR:-/root/lonter-os}"
REPO_NAME="${REPO_NAME:-lonter-os}"
VISIBILITY="${VISIBILITY:-public}"      # public = resumable ISO downloads
OUT_DIR="${OUT_DIR:-/sdcard/Download}"
LOG="${LOG:-$OUT_DIR/lonter-build.log}"
API="https://api.github.com"

mkdir -p "$OUT_DIR"
say() { printf '\033[1;34m[lonter]\033[0m %s\n' "$*" | tee -a "$LOG"; }
die() { printf '\033[1;31m[lonter]\033[0m %s\n' "$*" | tee -a "$LOG" >&2; exit 1; }

if [ "${1:-}" = "--help" ]; then
  sed -n '2,18p' "$0"; exit 0
fi

for t in curl git python3 sha256sum base64 tar; do
  command -v "$t" >/dev/null 2>&1 || die "missing tool: $t"
done
[ -f "$SRC_DIR/build.sh" ] || die "source not found: $SRC_DIR"

if [ "${1:-}" = "--dry-run" ]; then
  say "dry run OK"
  say "source: $SRC_DIR"
  say "target: github.com/<you>/$REPO_NAME ($VISIBILITY)"
  say "output: $OUT_DIR"
  exit 0
fi

TOKEN="${GH_TOKEN:-${GITHUB_TOKEN:-}}"
if [ -z "$TOKEN" ]; then
  printf 'Paste a GitHub token (classic; scopes repo + workflow): '
  read -rs TOKEN
  echo
fi
[ -n "$TOKEN" ] || die "no token given"

AUTH=(-H "Authorization: Bearer $TOKEN" \
      -H "Accept: application/vnd.github+json" \
      -H "X-GitHub-Api-Version: 2022-11-28")
api() { curl -fsS --retry 5 --retry-all-errors --retry-delay 3 \
             --connect-timeout 20 --max-time 90 "${AUTH[@]}" "$@"; }
jget() { python3 -c 'import json,sys
d=json.load(sys.stdin)
for k in sys.argv[1].split("."):
    d = d[int(k)] if k.isdigit() else d[k]
print(d)' "$1"; }

say "checking token"
USER="$(api "$API/user" | jget login)" || die "token rejected"
say "user: $USER"

PRIVATE=false
[ "$VISIBILITY" = "private" ] && PRIVATE=true
code="$(curl -sS -o /tmp/lonter-repo.json -w '%{http_code}' "${AUTH[@]}" \
  -X POST "$API/user/repos" \
  -d "{\"name\":\"$REPO_NAME\",\"private\":$PRIVATE,\"auto_init\":false}")"
case "$code" in
  201) say "created repository $USER/$REPO_NAME" ;;
  422) if [ "${FORCE:-0}" = "1" ]; then
         say "repository exists, FORCE=1 so overwriting its main branch"
       else
         die "repository $USER/$REPO_NAME already exists. Re-run with FORCE=1 to overwrite, or set REPO_NAME=something-else"
       fi ;;
  *) cat /tmp/lonter-repo.json; die "repository creation failed (HTTP $code)" ;;
esac

WORK="$(mktemp -d /tmp/lonter-push.XXXXXX)"
say "staging source"
tar -C "$SRC_DIR" --exclude=.build --exclude=dist --exclude=.git -cf - . | tar -C "$WORK" -xf -
cd "$WORK"
git init -q -b main
git add -A
git -c user.name="Lonter Builder" -c user.email="lonter@localhost" \
    commit -qm "Lonter OS 1.0 Aurora source"
git remote add origin "https://x-access-token:$TOKEN@github.com/$USER/$REPO_NAME.git"
for attempt in 1 2 3 4; do
  say "pushing source (~250 KB), attempt $attempt"
  if git push -q --force -u origin main; then PUSHED=1; break; fi
  sleep 5
done
[ "${PUSHED:-0}" = "1" ] || die "git push failed (token needs repo + workflow scopes)"
SHA="$(git rev-parse HEAD)"
say "pushed commit ${SHA:0:10}"

say "waiting for GitHub Actions (build usually 30-60 min)"
RUN_ID=""; RUN_NUM=""; STATUS=""
for _ in $(seq 1 260); do
  J="$(api "$API/repos/$USER/$REPO_NAME/actions/runs?head_sha=$SHA&per_page=1" 2>/dev/null || true)"
  if [ -n "$J" ]; then
    RUN_ID="$(printf '%s' "$J" | jget 'workflow_runs.0.id' 2>/dev/null || true)"
    if [ -n "$RUN_ID" ]; then
      RUN_NUM="$(printf '%s' "$J" | jget 'workflow_runs.0.run_number')"
      STATUS="$(printf '%s' "$J" | jget 'workflow_runs.0.status')"
      CONCL="$(printf '%s' "$J" | jget 'workflow_runs.0.conclusion' 2>/dev/null || true)"
      say "run #$RUN_NUM: $STATUS${CONCL:+ / $CONCL}"
      [ "$STATUS" = "completed" ] && break
    fi
  else
    say "waiting for the run to appear ..."
  fi
  sleep 30
done
[ "$STATUS" = "completed" ] || die "timed out after ~2h; check https://github.com/$USER/$REPO_NAME/actions"
[ "${CONCL:-}" = "success" ] || die "build failed: https://github.com/$USER/$REPO_NAME/actions/runs/$RUN_ID"

TAG="build-$RUN_NUM"
say "build succeeded; reading release $TAG"
REL="$(api "$API/repos/$USER/$REPO_NAME/releases/tags/$TAG")"
ISO_NAME="$(printf '%s' "$REL" | python3 -c 'import json,sys
d=json.load(sys.stdin); print(next(a["name"] for a in d["assets"] if a["name"].endswith(".iso")))')"
ISO_URL="$(printf '%s' "$REL" | python3 -c 'import json,sys
d=json.load(sys.stdin); print(next(a["browser_download_url"] for a in d["assets"] if a["name"].endswith(".iso")))')"
SHA_URL="$(printf '%s' "$REL" | python3 -c 'import json,sys
d=json.load(sys.stdin); print(next(a["browser_download_url"] for a in d["assets"] if a["name"].endswith(".sha256")))')"
SIZE="$(printf '%s' "$REL" | python3 -c 'import json,sys
d=json.load(sys.stdin); a=next(a for a in d["assets"] if a["name"].endswith(".iso")); print(a["size"])')"

OUT="$OUT_DIR/$ISO_NAME"
say "downloading $ISO_NAME ($(( SIZE / 1024 / 1024 )) MB, resumable)"
if [ "$PRIVATE" = "true" ]; then
  say "NOTE: private repo -> using the authenticated API asset URL (no resume)"
  ASSET_ID="$(printf '%s' "$REL" | python3 -c 'import json,sys
d=json.load(sys.stdin); print(next(a["id"] for a in d["assets"] if a["name"].endswith(".iso")))')"
  curl -fL --retry 5 --retry-delay 5 -H "Authorization: Bearer $TOKEN" \
    -H "Accept: application/octet-stream" \
    -o "$OUT" "$API/repos/$USER/$REPO_NAME/releases/assets/$ASSET_ID"
else
  curl -fL -C - --retry 5 --retry-delay 5 -o "$OUT" "$ISO_URL"
fi

say "verifying SHA-256"
curl -fsSL -o /tmp/lonter.sha256 "$SHA_URL"
( cd "$OUT_DIR" && grep "  $ISO_NAME\$" /tmp/lonter.sha256 | sha256sum -c - ) \
  || die "checksum mismatch"

say "DONE: $OUT"
say "In Limbo: x86_64, pc, legacy BIOS, CD-ROM = this ISO, RAM 2-3 GB."
say "Login: lonter / lonter (autologin)."
