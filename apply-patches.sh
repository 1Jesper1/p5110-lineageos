#!/bin/bash
# Apply the patches to a synced LineageOS 24.0 tree. usage: ./apply-patches.sh p5110-24.0 <lineage tree>
set -eu
P=$(cd "$1" && pwd)/patches; TREE=$(cd "$2" && pwd)
find "$P" -name '*.patch' -printf '%h\n' | sort -u | while read -r dir; do
    path=${dir#"$P"/}
    for p in "$dir"/*.patch; do
        case ${p##*/} in
        9*) git -C "$TREE/$path" apply "$p" ;;                # plain diffs
        *) git -C "$TREE/$path" -c user.name=p5110-setup -c user.email=setup@localhost am -q "$p" ;;
        esac
    done
    echo "ok $path"
done
