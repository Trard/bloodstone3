#!/usr/bin/env bash
set -euo pipefail
umask 077
ssh_dir=$(mktemp -d)
trap 'rm -rf -- "$ssh_dir"' EXIT
printf '%s\n' "$PACK_DEPLOY_KEY" > "$ssh_dir/key"
printf '%s\n' 'r1.bloodstone.boo ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIEuG8mZ5olM6rzT6nr3R2IYLhkiNh8VgBCbXpvMn/wdn' > "$ssh_dir/known_hosts"
remote=(ssh -T -i "$ssh_dir/key" -o BatchMode=yes -o IdentitiesOnly=yes -o StrictHostKeyChecking=yes
    -o "UserKnownHostsFile=$ssh_dir/known_hosts" -o ConnectTimeout=15 -o ServerAliveInterval=15
    -o ServerAliveCountMax=3 resourcepack-deploy@r1.bloodstone.boo)
if [[ "${1:-}" == check ]]; then
    "${remote[@]}" check </dev/null
    exit
fi

tag="${GITHUB_REF#refs/tags/}"
tag_dir=$(python3 -c 'import sys, urllib.parse; print(urllib.parse.quote(sys.argv[1], safe=""))' "$tag")
url_path=$(python3 -c 'import sys, urllib.parse; print(urllib.parse.quote(sys.argv[1], safe=""))' "$tag_dir")
url="http://resources2.bloodstone.boo:8880/releases/$url_path/BloodStone.zip"
digest=$(sha256sum BloodStone.zip | cut -d ' ' -f1)
size=$(wc -c < BloodStone.zip | tr -d '[:space:]')
for attempt in 1 2 3; do
    if "${remote[@]}" "publish $tag_dir $digest $size" < BloodStone.zip; then break; fi
    if ((attempt == 3)); then exit 1; fi
    sleep "$((attempt * 5))"
done
served=$(curl -fsS --max-time 120 --retry 2 "$url" | sha256sum | cut -d ' ' -f1)
if [[ "$served" != "$digest" ]]; then
    echo 'Public ZIP checksum mismatch' >&2
    exit 1
fi
printf 'Verified %s\nSHA-1: %s\nSet this URL in BloodPacks, then run bloodpacks reload manually.\n' \
    "$url" "$(sha1sum BloodStone.zip | cut -d ' ' -f1)"
