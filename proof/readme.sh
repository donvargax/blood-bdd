#!/bin/sh
# Proof only, not to be merged. proof/readme.sh REV: REV's own README.md with the `readme:` marks
# that tools/readme.sh reads, for a revision from before the marks. Its first eight fenced blocks
# are the walk-through, unchanged. Then `checkout` mode runs on REV.
set -eu
cd "$(dirname "$0")/.."
rev=$1
out=$(mktemp)
trap 'rm -f "$out"' EXIT
git show "$rev:README.md" | awk '
    BEGIN { split("walk-add walk-toolchain walk-main walk-feature walk-steps walk-gen walk-test walk-check", name, " ") }
    /^```/ { if (!inside && n < 8) print "<!-- readme: " name[++n] " -->"; inside = !inside }
    { print }' >"$out"

# ad0f950 cannot record. Run a copy of the script without the recorded half, so that the run ends
# with `blood check`'s own status: red with the bug, green without it.
script=tools/readme.sh
if ! git show "$rev:README.md" | grep -q '^## A record of a run'; then
    script=proof/readme-unrecorded.sh
    sed '/echo "== the same, recorded"/,/test -s record\/record.ndjson/d' tools/readme.sh >"$script"
    if sed -n '/^if \[ "$mode" = checkout \]/,/^fi$/p' "$script" | grep -q 'run record-'; then exit 100; fi
    trap 'rm -f "$out" "$script"' EXIT
else
# Recording. At 24d45e5 it is built into bdd, with no package to add, and gen.blood collects.
{
    printf '\n<!-- readme: record-add -->\n```sh\n# no recorder package at this revision\n```\n'
    printf '<!-- readme: record-gen -->\n```blood\n'
    awk '/^<!-- readme: walk-gen -->$/ { want = 1; next }
         want && /^```/ { if (inside) exit; inside = 1; next }
         inside { print }
         inside && /program: "main\(\)"/ { print "        record: \"record\".clone()," }' "$out"
    printf '```\n<!-- readme: record-collect -->\n```blood\nnamespace greet.collect\n```\n'
    printf '<!-- readme: record-run -->\n```sh\nblood run greet.gen.main\nblood build greet.main -o ../greet-bin\n'
    printf 'GREET_BIN="$PWD/../greet-bin" blood test\nblood run greet.gen.main -- --collect\n```\n'
} >"$out.record"
cat "$out.record" >>"$out"
rm "$out.record"
fi
sh "$script" checkout "$rev" "$out"
