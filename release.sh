#!/usr/bin/env bash
# Release one grade's pictures from main (ADR-66 in noodle/doc/plan/decisions.md).
#
#   ./release.sh [--dry-run] [--tag-main X.Y.Z] <gradeId> <X.Y.Z>
#
# On a clean main: copies exercises/<gradeId>/ and README.md from main to the branch <gradeId>
# (an orphan branch when it does not exist yet), commits "Release <gradeId> v<X.Y.Z> from main
# <sha>" and creates the annotated tag <gradeId>-v<X.Y.Z>. With --tag-main it also tags main
# v<X.Y.Z of --tag-main>. It never pushes and never edits another repository: it prints the push
# command and the line to change in noodle-service/config/assets.json.
set -euo pipefail

usage() {
  cat <<'EOF'
Usage: ./release.sh [--dry-run] [--tag-main X.Y.Z] <gradeId> <X.Y.Z>

  <gradeId>         kg-1, kg-2 or gr-<n>; main must hold exercises/<gradeId>/
  <X.Y.Z>           the new version; the tag <gradeId>-v<X.Y.Z> must be new and above the
                    grade's latest tag
  --tag-main X.Y.Z  also tag main v<X.Y.Z> (above the latest v* tag)
  --dry-run         check everything and print what would be done; change nothing

Run on a clean main. Nothing is pushed: the script prints the push command.
EOF
}

die() {
  echo "release.sh: $*" >&2
  exit 1
}

say() {
  echo "$*"
}

readonly SEMVER='^(0|[1-9][0-9]{0,8})\.(0|[1-9][0-9]{0,8})\.(0|[1-9][0-9]{0,8})$'
readonly GRADE='^(kg-1|kg-2|gr-(0|[1-9][0-9]{0,8}))$'

# 0 when version $1 is greater than version $2 (both X.Y.Z).
version_gt() {
  local a1 a2 a3 b1 b2 b3
  IFS=. read -r a1 a2 a3 <<<"$1"
  IFS=. read -r b1 b2 b3 <<<"$2"
  if ((a1 != b1)); then ((a1 > b1)); return; fi
  if ((a2 != b2)); then ((a2 > b2)); return; fi
  ((a3 > b3))
}

# The highest X.Y.Z among tags "<prefix>X.Y.Z" read from standard input (one tag name a line);
# empty when there is none.
latest_version() {
  local prefix=$1 name version best=""
  while IFS= read -r name; do
    version=${name#"$prefix"}
    [[ $name == "$prefix"* && $version =~ $SEMVER ]] || continue
    if [[ -z $best ]] || version_gt "$version" "$best"; then best=$version; fi
  done
  echo "$best"
}

# The tag names on origin (read-only; refuses when origin cannot be reached).
remote_tags() {
  git ls-remote --tags --refs origin 2>/dev/null | sed 's#.*refs/tags/##' \
    || die "cannot list the tags on origin; check the network (nothing was changed)"
}

# The content folder in noodle for a grade id (noodle-service/config/assets.json).
content_folder() {
  case $1 in
    kg-1) echo prek ;;
    kg-2) echo kindergarten ;;
    gr-*) echo "grade${1#gr-}" ;;
  esac
}

dry_run=false
main_version=""
args=()
while (($#)); do
  case $1 in
    --dry-run) dry_run=true ;;
    --tag-main)
      (($# >= 2)) || die "--tag-main needs a version X.Y.Z"
      main_version=$2
      shift
      ;;
    --tag-main=*) main_version=${1#--tag-main=} ;;
    -h | --help)
      usage
      exit 0
      ;;
    -*) die "unknown option $1 (see --help)" ;;
    *) args+=("$1") ;;
  esac
  shift
done
((${#args[@]} == 2)) || {
  usage >&2
  exit 2
}
grade=${args[0]}
version=${args[1]}
[[ $grade =~ $GRADE ]] || die "gradeId must be kg-1, kg-2 or gr-<n>, got '$grade'"
[[ $version =~ $SEMVER ]] || die "version must be X.Y.Z, got '$version'"
[[ -z $main_version || $main_version =~ $SEMVER ]] || die "--tag-main must be X.Y.Z, got '$main_version'"
tag="$grade-v$version"
main_tag=${main_version:+v$main_version}

# Work from the repository that holds this script.
cd "$(dirname "${BASH_SOURCE[0]}")"
repo=$(git rev-parse --show-toplevel) || die "not inside a git checkout"
cd "$repo"

# 1. A clean main holding the grade's folder.
branch=$(git symbolic-ref --quiet --short HEAD || true)
[[ $branch == main ]] || die "check out main first (on '${branch:-a detached HEAD}')"
[[ -z $(git status --porcelain) ]] || die "main has uncommitted or untracked changes; commit them on main first:
$(git status --short | head -20)"
[[ -n $(git ls-tree -d HEAD "exercises/$grade") ]] || die "main has no exercises/$grade/ folder"
[[ -n $(git ls-tree HEAD README.md) ]] || die "main has no README.md"
main_sha=$(git rev-parse HEAD)
short_sha=$(git rev-parse --short HEAD)
if upstream=$(git rev-parse --quiet --verify refs/remotes/origin/main); then
  git merge-base --is-ancestor "$upstream" HEAD \
    || die "main is behind or apart from origin/main; update it first (git pull --ff-only)"
fi

# 2. New tags, above the latest of their series (local and origin).
remote=$(remote_tags)
local_tags=$(git tag --list)
for name in "$tag" ${main_tag:+"$main_tag"}; do
  if git rev-parse --quiet --verify "refs/tags/$name" >/dev/null; then die "tag $name already exists locally"; fi
  if grep -qxF -- "$name" <<<"$remote"; then die "tag $name already exists on origin (git fetch --tags to see it)"; fi
done
latest=$(printf '%s\n%s\n' "$local_tags" "$remote" | latest_version "$grade-v")
if [[ -n $latest ]] && ! version_gt "$version" "$latest"; then
  die "version $version is not above $grade's latest tag $grade-v$latest"
fi
if [[ -n $main_tag ]]; then
  latest_main=$(printf '%s\n%s\n' "$local_tags" "$remote" | latest_version "v")
  if [[ -n $latest_main ]] && ! version_gt "$main_version" "$latest_main"; then
    die "--tag-main $main_version is not above main's latest tag v$latest_main"
  fi
fi

# 3. The grade's branch: local, else from origin, else a new orphan.
if git rev-parse --quiet --verify "refs/heads/$grade" >/dev/null; then
  branch_state=existing
  if git rev-parse --quiet --verify "refs/remotes/origin/$grade" >/dev/null \
    && ! git merge-base --is-ancestor "refs/remotes/origin/$grade" "refs/heads/$grade"; then
    die "branch $grade is behind or apart from origin/$grade; update it first (git fetch origin, then git branch -f $grade origin/$grade if it has nothing of its own)"
  fi
elif git rev-parse --quiet --verify "refs/remotes/origin/$grade" >/dev/null; then
  branch_state=from-origin
else
  branch_state=orphan
fi
if git worktree list --porcelain | grep -qxF "branch refs/heads/$grade"; then
  die "branch $grade is checked out in another worktree (git worktree list); remove that worktree first"
fi
if [[ $branch_state == orphan ]]; then
  change=$(git ls-tree -r --name-only HEAD -- "exercises/$grade" | wc -l | tr -d ' ')
  change="$change files in exercises/$grade/, plus README.md"
else
  base_ref=$grade
  [[ $branch_state == from-origin ]] && base_ref="origin/$grade"
  change=$(git diff --stat "$base_ref" "$main_sha" -- "exercises/$grade" README.md | tail -1)
  [[ -n $change ]] || die "exercises/$grade/ and README.md on main equal branch $grade; nothing to release"
fi

say "Release $grade v$version from main $short_sha"
case $branch_state in
  existing) say "  branch $grade: update the local branch" ;;
  from-origin) say "  branch $grade: create the local branch from origin/$grade" ;;
  orphan) say "  branch $grade: create it as an orphan branch (it exists neither locally nor on origin)" ;;
esac
say "  change: $change"
say "  commit: Release $grade v$version from main $short_sha"
say "  tag:    $tag (annotated)${main_tag:+; main: $main_tag (annotated)}"

if $dry_run; then
  say "Dry run: nothing was changed."
  exit 0
fi

# 4. Commit in a temporary worktree of the branch; the main checkout is never touched.
tmp=$(mktemp -d "${TMPDIR:-/tmp}/noodle-assets-release.XXXXXX")
worktree="$tmp/$grade"
cleanup() {
  if [[ -d $worktree ]]; then git -C "$repo" worktree remove --force "$worktree" || true; fi
  git -C "$repo" worktree prune || true
  if [[ -n $tmp && -d $tmp && $tmp == "${TMPDIR:-/tmp}"/noodle-assets-release.* ]]; then rm -rf -- "$tmp"; fi
}
trap cleanup EXIT

case $branch_state in
  existing) git worktree add --quiet "$worktree" "$grade" ;;
  from-origin) git worktree add --quiet -b "$grade" "$worktree" "origin/$grade" ;;
  orphan)
    git worktree add --quiet --no-checkout --detach "$worktree" "$main_sha"
    git -C "$worktree" checkout --quiet --orphan "$grade"
    git -C "$worktree" read-tree --empty
    ;;
esac
git -C "$worktree" rm -r -q --cached --ignore-unmatch -- "exercises/$grade" README.md
git -C "$worktree" checkout "$main_sha" -- "exercises/$grade" README.md
message="Release $grade v$version from main $short_sha"
git -C "$worktree" commit --quiet -m "$message"
release_sha=$(git -C "$worktree" rev-parse HEAD)
git tag -a "$tag" -m "$message" "$release_sha"
if [[ -n $main_tag ]]; then
  git tag -a "$main_tag" -m "Every grade at main $short_sha" "$main_sha"
fi

folder=$(content_folder "$grade")
say ""
say "Done: branch $grade at $(git rev-parse --short "$release_sha"), tag $tag${main_tag:+, main tagged $main_tag}. Nothing was pushed."
say "Check the content against the new tag (from the noodle checkout):"
say "  python3 tools/test/check_asset_refs.py --ref $folder=$tag"
say "Push when ready:"
say "  git push origin $grade $tag${main_tag:+ $main_tag}"
say "Then, in noodle-service/config/assets.json, set the $folder line (add it for a new grade) to:"
say "    \"$folder\": { \"gradeId\": \"$grade\", \"ref\": \"$tag\" },"
say "(and the built-in maps: noodle-service crates/noodle-api/src/assets.rs and noodle apps/server/src/modules/operations/assets.ts)"
