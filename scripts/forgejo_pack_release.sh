#!/usr/bin/env bash
# Create the release asset once. A retry after a delivery failure uses those same bytes.
set -euo pipefail
export LC_ALL=C
api="$GITHUB_API_URL/repos/$GITHUB_REPOSITORY/releases"
auth=(-H "Authorization: token $RELEASE_TOKEN")
tag="${GITHUB_REF#refs/tags/}"
encoded_tag=$(python3 -c 'import sys, urllib.parse; print(urllib.parse.quote(sys.argv[1], safe=""))' "$tag")
response=$(mktemp)
trap 'rm -f "$response"' EXIT
status=$(curl -sS "${auth[@]}" -o "$response" -w '%{http_code}' "$api/tags/$encoded_tag")

case "$status" in
    200)
        release_id=$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["id"])' "$response")
        asset_url=$(python3 -c 'import json,sys; print(next((a["browser_download_url"] for a in json.load(open(sys.argv[1]))["assets"] if a["name"] == "BloodStone.zip"), ""))' "$response")
        ;;
    404) release_id=; asset_url= ;;
    *) echo "Could not look up release (HTTP $status)" >&2; exit 1 ;;
esac

python3 scripts/normalize_bettermodel_limbs.py
if [[ -n "$asset_url" ]]; then
    curl -fsSL --retry 2 "$asset_url" -o BloodStone.zip
else
    "$RUNNER_TEMP/packsquash" .forgejo/packsquash.toml
fi
python3 scripts/verify_resourcepack_release.py BloodStone.zip

if [[ -z "$release_id" ]]; then
    python3 -c 'import json,sys; print(json.dumps({"tag_name": sys.argv[1], "name": sys.argv[1]}))' "$tag" > "$response"
    release_id=$(curl -fsS "${auth[@]}" -H 'Content-Type: application/json' --data-binary @"$response" "$api" |
        python3 -c 'import json,sys; print(json.load(sys.stdin)["id"])')
fi
if [[ -z "$asset_url" ]]; then
    curl -fsS "${auth[@]}" -F 'attachment=@BloodStone.zip;type=application/zip' \
        "$api/$release_id/assets?name=BloodStone.zip" -o /dev/null
fi
