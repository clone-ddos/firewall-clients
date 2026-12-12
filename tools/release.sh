#!/bin/bash
# Publish a version: tools/release.sh 0.4.1
#   sets the number in VERSION and in every script, commits, tags vX.Y.Z, pushes, moves `stable` to the tag.
#   Write the CHANGELOG entry BEFORE running it. Then, on the clone-DDOS server, update
#   abonnements/clients_latest.php so that installed clients announce the update.
set -euo pipefail
V="${1:?usage: tools/release.sh X.Y.Z}"; [[ "$V" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || { echo "X.Y.Z expected"; exit 2; }
cd "$(dirname "$0")/.."
grep -q "^## $V " CHANGELOG.md || { echo "CHANGELOG.md has no entry for $V"; exit 1; }
echo "$V" > VERSION
sed -i -E "s/^VERSION = '[0-9.]+'/VERSION = '$V'/" linux-server/cddos-feed-server linux-server/cddos
sed -i -E "s/^VERSION=\"[0-9.]+\"/VERSION=\"$V\"/" linux-router/cddos-feed linux-server/setup.sh linux-router/setup.sh
sed -i -E "s/tag v[0-9]+\.[0-9]+\.[0-9]+\)/tag v$V)/" linux-server/cddos linux-server/cddos-feed-server linux-router/cddos-feed linux-server/setup.sh linux-router/setup.sh
git add -A; git diff --cached --quiet || git commit -m "Release $V"
git tag -a "v$V" -m "Release $V"
git push origin HEAD:main "v$V"
git push -f origin "v$V^{commit}:refs/heads/stable"
echo "published v$V — now update clients_latest.php on the clone-DDOS server"
