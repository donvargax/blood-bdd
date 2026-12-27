#!/bin/sh
# The version every package.blood that carries one must declare: the release's tag without its `v`.
# Blood records it in a user's package.lock. Run from the repository root.
#   sh .github/versions.sh set v1.2.3     writes it into the manifests (release.yml)
#   sh .github/versions.sh check v1.2.3   fails if a manifest says another (ci.yml, release.yml)
set -eu
mode=$1 tag=$2
want=${tag#v}
files=$(git grep -l '^    version: ' -- '*package.blood')
status=0
for file in $files; do
    case $mode in
        set) sed -i -E "s/^(    version: )\"[^\"]*\"/\1\"$want\"/" "$file" ;;
        check)
            got=$(sed -n -E 's/^    version: "([^"]*)".*/\1/p' "$file")
            if [ "$got" = "$want" ]; then
                echo "$file: version $got matches $tag"
            else
                echo "$file: version $got, but the tag is $tag" >&2
                status=1
            fi
            ;;
        *) echo "usage: $0 set|check TAG" >&2; exit 2 ;;
    esac
done
exit $status
