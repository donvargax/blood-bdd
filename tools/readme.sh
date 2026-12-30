#!/bin/sh
# Runs the README's commands as written, in a new temporary folder, and compares the output it shows
# with what `blood test` prints. A block is found by the `<!-- readme: NAME -->` line above it. Every
# `sh` block needs a name that is used here. It installs the release the README names from GitHub,
# `blood-bdd` included, so it needs the network, and `blood` on PATH. A release the README names
# before it is tagged is taken from this checkout's HEAD in its place: only the source of each
# `pkg add` is changed, and `blood-bdd` is built from HEAD instead of downloaded.
#
# `tools/readme.sh checkout [REV [README]]` installs REV (HEAD) by Git in its place, always, builds
# `blood-bdd` from it, and runs less: the walk-through's project and `blood check`, then the same with a record. The blocks
# come from REV's README.md, or from README. CI runs it on every change, so that one which works
# here but not in a project that installs it is caught before it is released.
set -eu
mode=${1:-release}
repo=$(cd "$(dirname "$0")/.." && pwd)
readme="$repo/README.md"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
export XDG_CACHE_HOME="$work/cache"

build_command() { # build_command REV: `blood-bdd` as REV builds it, into $work/bin
    echo "== building blood-bdd from $1"
    git clone -q "$work/blood-bdd.git" "$work/src"
    git -C "$work/src" checkout -q "$1"
    (
        cd "$work/src"
        # package.lock holds Blood's own `verify` at the pinned compiler's tag, and another compiler
        # refuses it: lock again, in this throwaway clone only.
        pinned=$(sed -n 's/^ *toolchain: "\([^"]*\)".*/\1/p' workspace.blood)
        [ "$(blood --version | awk 'NR == 1 { print $2 }')" = "$pinned" ] || blood pkg update
        blood pkg fetch
        blood build tool.command.main -o "$work/bin/blood-bdd"
    )
}
mkdir "$work/bin"
PATH="$work/bin:$PATH"
export PATH

local_source= # what each `pkg add` installs in place of `...blood-bdd@$from`, when not empty
bare() { # bare REV: a copy of this repository that `pkg add` can fetch REV from
    git clone -q --bare "$repo" "$work/blood-bdd.git"
    git -C "$work/blood-bdd.git" update-ref refs/heads/readme "$1"
    export BLOOD_PKG_ALLOW_LOCAL=1
}
case $mode in
release)
    from=$(sed -n 's|.*blood pkg add github:donvargax/blood-bdd@\(v[0-9.]*\) .*|\1|p' "$readme" | head -n 1)
    if ! git -C "$repo" rev-parse -q --verify "refs/tags/$from" >/dev/null; then
        echo "$from is not tagged yet: installing this checkout's HEAD under that name"
        bare "$(git -C "$repo" rev-parse HEAD)"
        git -C "$work/blood-bdd.git" tag -f "$from" readme >/dev/null
        local_source="file://$work/blood-bdd.git --tag=$from"
        build_command "$(git -C "$repo" rev-parse HEAD)"
    fi
    ;;
checkout)
    rev=$(git -C "$repo" rev-parse --verify "${2:-HEAD}^{commit}")
    if [ -n "${3:-}" ]; then
        readme=$(cd "$(dirname "$3")" && pwd)/$(basename "$3")
    else
        git -C "$repo" show "$rev:README.md" >"$work/README.md"
        readme="$work/README.md"
    fi
    echo "installing $rev"
    bare "$rev"
    from='[^ ]*'
    local_source="file://$work/blood-bdd.git --rev=$rev"
    build_command "$rev"
    ;;
*)
    echo "usage: tools/readme.sh [checkout [REV [README]]]" >&2
    exit 80
    ;;
esac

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
        sed -i -e "/blood pkg add github:donvargax/{s|github:donvargax/blood-bdd@$from|$local_source|;s/ --\(path\|name\|caps\) / --\1=/g}" "$1"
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

walk() { # the walk-through's project, ready to test
    mkdir "$work/walk" && cd "$work/walk"
    run walk-add
    block walk-main >main.blood
    mkdir features
    block walk-feature >features/greet.feature
    block walk-steps >steps_tests.blood
}
passes_both() { # passes_both NAME: the block's `blood test` ran the scenario under both drivers
    # In a subshell of its own, and not tested by `||`, which would turn `set -e` off in the block: a
    # failed build must not leave an older program to be tested.
    set +e
    (set -e; run "$1") >"$work/out" 2>&1
    status=$?
    set -e
    cat "$work/out"
    [ "$status" -eq 0 ] || exit "$status"
    grep -q ' passed=2 failed=0 skipped=0 refused=0' "$work/out" ||
        { echo "$1: the scenario did not pass under both drivers" >&2; exit 1; }
}

if [ "$mode" = checkout ]; then
    echo "== a fresh project"
    walk
    passes_both walk-test
    run walk-check
    # A refusal here fails the run at the end, so that the recorded run is shown too.
    refused=
    blood check || refused=1
    echo "== the same, recorded"
    run record-add
    passes_both record-run
    test -s record/greet/record.ndjson
    blood check
    [ -z "$refused" ] || { echo "blood check refused the project without a record, above" >&2; exit 1; }
    echo "checkout $rev ok"
    exit 0
fi

# The release itself, where it is tagged; else the program was built above in its place.
echo "== install"
echo install >>"$work/ran"
if [ -z "$local_source" ]; then
    block install | sed "s|\$HOME/\.local/bin|$work/bin|g" >"$work/install.sh"
    . "$work/install.sh"
    command -v blood-bdd
    blood-bdd version | grep -qx "blood-bdd ${from#v}"
fi

echo "== quick start"
cd "$work"
run quick-add
block quick-feature >features/greet.feature
block quick-steps >steps_tests.blood
run quick-test >"$work/out" 2>&1
tail -n 1 "$work/out" >"$work/last"
same quick-pass "$work/last"

echo "== walk-through"
walk
same sample-feature features/greet.feature

# The sample at the top: the pass, then the same scenario expecting something else.
run walk-test >"$work/out" 2>&1
tail -n 1 "$work/out" >"$work/last"
same sample-pass "$work/last"
run walk-check
sed -i 's/"hello from greet"/"goodbye"/' features/greet.feature
status=0
GREET_BIN="$PWD/../greet-bin" blood-bdd test >"$work/out" 2>&1 || status=$?
[ "$status" -eq 1 ] || { echo "the failing sample exited $status, not 1" >&2; exit 1; }
# Without the two lines `blood-bdd` adds after what `blood test` said.
grep -v '^blood-bdd: ' "$work/out" >"$work/said"
same sample-fail "$work/said"
block walk-feature >features/greet.feature
blood-bdd generate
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
run record-run
test -s record/greet/record.ndjson

echo "== several packages"
walk="$work/walk/try/greet"
mkdir "$work/ws" && cd "$work/ws"
run ws-new
block ws-workspace >"$work/members"
sed -i -e "/members: \[/r $work/members" -e '/members: \[/d' workspace.blood
# shop is greet under its own names.
shop() { sed 's/greet/shop/g; s/GREET/SHOP/g'; }
block walk-add | grep '^blood pkg add' >"$work/add.sh"
localise "$work/add.sh"
(cd greet && . "$work/add.sh")
(cd shop && . "$work/add.sh")
for dir in greet shop; do mkdir "$dir/features"; done
cp "$walk/main.blood" "$walk/steps_tests.blood" greet/
block walk-feature >greet/features/greet.feature
for file in main.blood steps_tests.blood features/greet.feature; do shop <"greet/$file" >"shop/$file"; done
run ws-test
blood check
cd greet
run child-add
blood check
cd ..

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
