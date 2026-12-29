#!/bin/sh
# Test mode: downloads the release-assets artifact of one release.yml run of
# the main repository into <out>/run-<id> and verifies it against that run's
# branch. Needs gh and GH_TOKEN.
# Usage: fetch-run.sh <run-id> <out>
set -eu
here=$(cd "$(dirname "$0")" && pwd)
# shellcheck source=scripts/lib.sh
. "$here/lib.sh"
[ $# -eq 2 ] || die "usage: fetch-run.sh <run-id> <out>"
run=$1
out=$2
main=${MAIN_REPO:?}
echo "$run" | grep -Eq '^[0-9]+$' || die "run id must be a number: $run"
info=$(gh run view "$run" --repo "$main" --json workflowName,headBranch,headSha,conclusion \
    --jq '[.workflowName, .headBranch, .headSha, .conclusion] | @tsv')
workflow=$(echo "$info" | cut -f1)
branch=$(echo "$info" | cut -f2)
sha=$(echo "$info" | cut -f3)
[ "$workflow" = Release ] || die "run $run is $workflow, not Release"
echo "run $run: $branch $sha"
d=$out/run-$run
mkdir -p "$d"
gh run download "$run" --repo "$main" --name release-assets --dir "$d/all" || die "downloading the artifact failed"
find "$d/all" -maxdepth 1 \( -name '*.deb' -o -name '*.rpm' -o -name SHA256SUMS \) -exec mv {} "$d/" \;
rm -rf "$d/all"
sh "$here/verify-files.sh" "$d" "$main" .github/workflows/release.yml "refs/heads/$branch"
