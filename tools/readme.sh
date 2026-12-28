#!/bin/sh
# Runs the README's commands as written, in a new temporary folder, and compares the output it shows
# with what `blood test` prints. A block is found by the `<!-- readme: NAME -->` line above it. Every
# `sh` block needs a name that is used here. It installs the release the README names from GitHub,
# so it needs the network, and `blood` on PATH. A release the README names before it is tagged is
# taken from this checkout's HEAD in its place, with only the source of each `pkg add` changed.
set -eu
repo=$(cd "$(dirname "$0")/.." && pwd)
readme="$repo/README.md"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
export XDG_CACHE_HOME="$work/cache"

local_source=
tag=$(sed -n 's|.*blood pkg add github:donvargax/blood-bdd@\(v[0-9.]*\) .*|\1|p' "$readme" | head -n 1)
if ! git -C "$repo" rev-parse -q --verify "refs/tags/$tag" >/dev/null; then
    echo "$tag is not tagged yet: installing this checkout's HEAD under that name"
    git clone -q --bare "$repo" "$work/blood-bdd.git"
    git -C "$work/blood-bdd.git" tag -f "$tag" "$(git -C "$repo" rev-parse HEAD)" >/dev/null
    export BLOOD_PKG_ALLOW_LOCAL=1
    local_source="file://$work/blood-bdd.git --tag=$tag"
fi

block() { # block NAME: the lines of the fenced block of that name
    awk -v mark="<!-- readme: $1 -->" '
        $0 == mark { want = 1; next }
        want && /^```/ { if (inside) { found = 1; exit } inside = 1; next }
        inside { print }
        END { exit !found }' "$readme" || { echo "README.md has no block named $1" >&2; exit 1; }
}
localise() { # localise FILE: its `pkg add` lines take the local source, when there is one
    if [ -n "$local_source" ]; then
        # `blood pkg add` wants `--flag=value` for a source that is not on GitHub.
        sed -i -e "/blood pkg add github:donvargax/{s|github:donvargax/blood-bdd@$tag|$local_source|;s/ --\(path\|name\|caps\) / --\1=/g}" "$1"
    fi
}
run() { # run NAME: the block's commands, in this shell, so that its `cd` lasts
    echo "== $1"
    echo "$1" >>"$work/ran"
    block "$1" >"$work/$1.sh"
    localise "$work/$1.sh"
    . "$work/$1.sh"
}
same() { # same NAME FILE: the block is what FILE holds
    block "$1" | diff -u - "$2" || { echo "README.md: block $1 differs from what ran (+)" >&2; exit 1; }
}

echo "== quick start"
cd "$work"
run quick-add
block quick-feature >features/greet.feature
block quick-steps >steps_tests.blood
block quick-gen >gen.blood
run quick-test >"$work/out" 2>&1
tail -n 1 "$work/out" >"$work/last"
same quick-pass "$work/last"

echo "== walk-through"
mkdir "$work/walk" && cd "$work/walk"
run walk-add
# The README says to write your compiler's version.
version=$(blood version | awk 'NR == 1 { print $2 }')
block walk-toolchain | sed "s/\"0\.0\.24\"/\"$version\"/" >"$work/toolchain"
sed -i "/^Package {/r $work/toolchain" package.blood
block walk-main >main.blood
mkdir features
block walk-feature >features/greet.feature
block walk-steps >steps_tests.blood
block walk-gen >gen.blood
same sample-feature features/greet.feature

# The sample at the top: the pass, then the same scenario expecting something else.
run walk-test >"$work/out" 2>&1
tail -n 1 "$work/out" >"$work/last"
same sample-pass "$work/last"
sed -i 's/"hello from greet"/"goodbye"/' features/greet.feature
blood run greet.gen.main
status=0
GREET_BIN="$PWD/../greet-bin" blood test >"$work/out" 2>&1 || status=$?
[ "$status" -eq 1 ] || { echo "the failing sample exited $status, not 1" >&2; exit 1; }
same sample-fail "$work/out"
block walk-feature >features/greet.feature
blood run greet.gen.main
run walk-check
GREET_BIN="$PWD/../greet-bin"
export GREET_BIN
# The third line is for example/, where example/demo.sh runs it.
echo "== tags"
echo tags >>"$work/ran"
block tags | grep -v id-cart >"$work/tags.sh"
. "$work/tags.sh"
unset GREET_BIN

echo "== a record of a run"
run record-add
block record-gen >gen.blood
block record-collect >collect.blood
run record-run
test -s record/record.ndjson

echo "== the generator in a package of its own"
mkdir "$work/ws" && cd "$work/ws"
run ws-new
block ws-workspace | sed "s/\"0\.0\.24\"/\"$version\"/" >"$work/members"
sed -i -e "/members: \[\]/r $work/members" -e '/members: \[\]/d' workspace.blood
run ws-add
walk="$work/walk/try/greet"
block walk-main >greet/main.blood
mkdir greet/features
block walk-feature >greet/features/greet.feature
cp "$walk/steps_tests.blood" greet/
block ws-gen >greetgen/main.blood
run ws-test
run child-add
blood check

echo "== several projects in one repository"
# greet records as "A record of a run" says, and shop is greet under its own names.
shop() { sed 's/greet/shop/g; s/GREET/SHOP/g'; }
(cd greet && run record-add)
blood new shop >/dev/null
blood new shopgen >/dev/null
sed -i 's/members: \["greet", "greetgen"\]/members: ["greet", "greetgen", "shop", "shopgen"]/' workspace.blood
block ws-add | shop >"$work/shop-add.sh"
block record-add >"$work/shop-record.sh"
localise "$work/shop-add.sh"
localise "$work/shop-record.sh"
. "$work/shop-add.sh"
(cd shop && . "$work/shop-record.sh")
block record-gen | sed 's/greet\.gen/greetgen/; s|"\([a-z_]*\.blood\)"|"greet/\1"|; s|"features"|"greet/features"|' >greetgen/main.blood
block record-collect | sed 's/greet\.collect/greetgen.collect/; s/greet\.gen\./greetgen./' >greetgen/collect.blood
mkdir shop/features
for file in main.blood steps_tests.blood features/greet.feature; do shop <"greet/$file" >"shop/$file"; done
shop <greetgen/main.blood >shopgen/main.blood
shop <greetgen/collect.blood >shopgen/collect.blood
run shared-optin
run shared-run
test -s record/greet/record.ndjson
test -s record/shop/record.ndjson
test ! -e record/record.ndjson

echo "== exit codes"
mkdir "$work/codes" && cd "$work/codes" && git init -q .
blood new app >/dev/null && cd app
run exitcode-add
{ printf 'namespace app\n\n'; block exitcode-main; } >main.blood
status=0
blood run app.main >"$work/out" 2>&1 || status=$?
[ "$status" -eq 80 ] && grep -q '^app: there is no app.toml$' "$work/out" ||
    { cat "$work/out" >&2; echo "the exit code example exited $status" >&2; exit 1; }

# `repository` is what ci.yml's own steps run. Any other sh block must have run above.
echo repository >>"$work/ran"
unrun=$(awk '/^<!-- readme: .* -->$/ { name = $3; next } /^```sh$/ { print name ? name : "(unnamed, line " NR ")" } { name = "" }' "$readme" |
    grep -vxF -f "$work/ran" || true)
[ -z "$unrun" ] || { echo "README.md has sh blocks that tools/readme.sh does not run: $unrun" >&2; exit 1; }
echo "README ok"
