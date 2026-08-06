#!/usr/bin/env bash
# restore.sh — Restore working source code from a git repository archive.
#
# Handles archives that contain only a .git directory, a bare repo, or a full
# working tree. Produces a clean checkout and (optionally) a source zip.
#
# Usage:
#   restore.sh <archive|directory> [options]
#
# Options:
#   -o, --outdir DIR     Output directory (default: ./<name>-restored)
#   -r, --ref REF        Branch/tag/commit to check out (default: repo HEAD)
#       --all-branches   Export every local branch to its own subdirectory
#       --keep-git       Keep the .git directory in the checkout
#       --no-zip         Skip creating the source zip
#       --list           Only inspect the archive and print refs, then exit
#   -h, --help           Show this help
#
# Exit codes: 0 ok, 1 usage error, 2 no git repo found in input.

set -euo pipefail

die() { printf 'error: %s\n' "$*" >&2; exit "${2:-1}"; }
info() { printf '==> %s\n' "$*"; }

usage() { sed -n '2,20p' "$0" | sed 's/^# \{0,1\}//'; }

INPUT=""; OUTDIR=""; REF=""; ALL_BRANCHES=0; KEEP_GIT=0; MAKE_ZIP=1; LIST_ONLY=0
while [ $# -gt 0 ]; do
  case "$1" in
    -o|--outdir) OUTDIR="${2:-}"; shift 2 ;;
    -r|--ref) REF="${2:-}"; shift 2 ;;
    --all-branches) ALL_BRANCHES=1; shift ;;
    --keep-git) KEEP_GIT=1; shift ;;
    --no-zip) MAKE_ZIP=0; shift ;;
    --list) LIST_ONLY=1; shift ;;
    -h|--help) usage; exit 0 ;;
    -*) die "unknown option: $1" ;;
    *) [ -z "$INPUT" ] || die "unexpected argument: $1"; INPUT="$1"; shift ;;
  esac
done

[ -n "$INPUT" ] || { usage; exit 1; }
[ -e "$INPUT" ] || die "no such file or directory: $INPUT"
command -v git >/dev/null || die "git is not installed"

INPUT="$(cd "$(dirname "$INPUT")" && pwd)/$(basename "$INPUT")"

# ---- 1. Unpack -------------------------------------------------------------
WORK="$(mktemp -d)"
# shellcheck disable=SC2064
trap "rm -rf '$WORK'" EXIT
SRC="$WORK/unpacked"
mkdir -p "$SRC"

BASE="$(basename "$INPUT")"
if [ -d "$INPUT" ]; then
  info "Input is a directory; copying"
  cp -a "$INPUT/." "$SRC/"
  NAME="$BASE"
else
  info "Unpacking $BASE"
  case "$BASE" in
    *.tar.gz|*.tgz)   tar xzf "$INPUT" -C "$SRC" ;;
    *.tar.bz2|*.tbz2) tar xjf "$INPUT" -C "$SRC" ;;
    *.tar.xz|*.txz)   tar xJf "$INPUT" -C "$SRC" ;;
    *.tar)            tar xf  "$INPUT" -C "$SRC" ;;
    *.zip)            command -v unzip >/dev/null || die "unzip is not installed"
                      unzip -q "$INPUT" -d "$SRC" ;;
    *) die "unsupported archive type: $BASE (expected .tar.gz/.tgz/.tar/.tar.bz2/.tar.xz/.zip)" ;;
  esac
  NAME="$(printf '%s' "$BASE" | sed -E 's/\.(tar\.(gz|bz2|xz)|tgz|tbz2|txz|tar|zip)$//; s/[-_.]?git$//')"
fi
[ -n "$NAME" ] || NAME="repo"

# ---- 2. Locate the repository ---------------------------------------------
# A .git directory near the top, or a bare repo (HEAD + objects + refs).
GITDIR="$(find "$SRC" -maxdepth 3 -type d -name .git -print -quit || true)"
if [ -z "$GITDIR" ]; then
  while IFS= read -r d; do
    if [ -f "$d/HEAD" ] && [ -d "$d/objects" ] && [ -d "$d/refs" ]; then GITDIR="$d"; break; fi
  done < <(find "$SRC" -maxdepth 3 -type d | sort)
fi
[ -n "$GITDIR" ] || die "no git repository found inside $BASE" 2

IS_BARE="$(git --git-dir="$GITDIR" rev-parse --is-bare-repository 2>/dev/null || echo unknown)"
info "Found git dir: ${GITDIR#$SRC/}  (bare=$IS_BARE)"

DEFAULT_REF="$(git --git-dir="$GITDIR" symbolic-ref --short HEAD 2>/dev/null || echo HEAD)"
BRANCHES="$(git --git-dir="$GITDIR" for-each-ref --format='%(refname:short)' refs/heads 2>/dev/null || true)"
TAGS="$(git --git-dir="$GITDIR" for-each-ref --format='%(refname:short)' refs/tags 2>/dev/null || true)"

echo "    HEAD     : $DEFAULT_REF"
echo "    branches : $(echo "$BRANCHES" | tr '\n' ' ')"
[ -n "$TAGS" ] && echo "    tags     : $(echo "$TAGS" | tr '\n' ' ')"
git --git-dir="$GITDIR" log --oneline -5 2>/dev/null | sed 's/^/    /' || true

if [ "$LIST_ONLY" = 1 ]; then exit 0; fi

# ---- 3. Check out a working tree ------------------------------------------
[ -n "$OUTDIR" ] || OUTDIR="$PWD/${NAME}-restored"
mkdir -p "$OUTDIR"
OUTDIR="$(cd "$OUTDIR" && pwd)"

CHECKOUT="$OUTDIR/$NAME"
rm -rf "$CHECKOUT"
info "Checking out ${REF:-$DEFAULT_REF} -> $CHECKOUT"
git clone --quiet --no-hardlinks "$GITDIR" "$CHECKOUT" 2>/dev/null \
  || die "git clone failed; the repository may be corrupt (try: git --git-dir=$GITDIR fsck)"
git -C "$CHECKOUT" config core.fileMode false
# Recreate every branch locally so nothing is lost.
while IFS= read -r b; do
  [ -n "$b" ] || continue
  git -C "$CHECKOUT" show-ref --verify --quiet "refs/heads/$b" \
    || git -C "$CHECKOUT" branch --quiet --track "$b" "origin/$b" 2>/dev/null || true
done <<< "$BRANCHES"
if [ -n "$REF" ]; then
  git -C "$CHECKOUT" checkout --quiet "$REF" || die "cannot check out ref: $REF"
fi
git -C "$CHECKOUT" remote remove origin 2>/dev/null || true
CUR_REF="$(git -C "$CHECKOUT" rev-parse --abbrev-ref HEAD)"
CUR_SHA="$(git -C "$CHECKOUT" rev-parse --short HEAD)"

# ---- 4. Optional: one directory per branch --------------------------------
if [ "$ALL_BRANCHES" = 1 ]; then
  while IFS= read -r b; do
    [ -n "$b" ] || continue
    safe="$(printf '%s' "$b" | tr '/' '-')"
    dest="$OUTDIR/branches/$safe"; rm -rf "$dest"; mkdir -p "$dest"
    git -C "$CHECKOUT" archive --format=tar "$b" | tar x -C "$dest"
    info "Exported branch $b -> branches/$safe ($(find "$dest" -type f | wc -l | tr -d ' ') files)"
  done <<< "$BRANCHES"
fi

# ---- 5. Clean source zip ---------------------------------------------------
ZIP=""
if [ "$MAKE_ZIP" = 1 ]; then
  ZIP="$OUTDIR/${NAME}-src.zip"
  rm -f "$ZIP"
  git -C "$CHECKOUT" archive --format=zip --prefix="$NAME/" -o "$ZIP" HEAD
  info "Wrote $(basename "$ZIP") ($(du -h "$ZIP" | cut -f1))"
fi

# ---- 6. Manifest -----------------------------------------------------------
{
  echo "# $NAME — restored source"
  echo
  echo "| | |"
  echo "|---|---|"
  echo "| Source archive | \`$BASE\` |"
  echo "| Restored ref | \`$CUR_REF\` @ \`$CUR_SHA\` |"
  echo "| Files | $(git -C "$CHECKOUT" ls-files | wc -l | tr -d ' ') |"
  echo "| Branches | $(echo "$BRANCHES" | tr '\n' ' ') |"
  echo "| Restored on | $(date -u '+%Y-%m-%d %H:%MZ') |"
  echo
  echo '## Recent history'
  echo
  echo '```'
  git -C "$CHECKOUT" log --oneline -10
  echo '```'
  echo
  echo '## Top-level layout'
  echo
  echo '```'
  git -C "$CHECKOUT" ls-files | awk -F/ '{print (NF>1 ? $1"/" : $1)}' | sort -u
  echo '```'
} > "$OUTDIR/RESTORE-MANIFEST.md"

if [ "$KEEP_GIT" = 0 ]; then
  rm -rf "$CHECKOUT/.git"
  info "Removed .git from the checkout (use --keep-git to preserve history)"
fi

info "Done. Output in: $OUTDIR"
[ -n "$ZIP" ] && echo "    zip      : $ZIP"
echo "    checkout : $CHECKOUT"
echo "    manifest : $OUTDIR/RESTORE-MANIFEST.md"
