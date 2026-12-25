#!/usr/bin/env bash
set -euo pipefail

# Build and publish the GPG-signed flat Debian Sid APT repository onto the
# 'apt-sid' GitHub Release of pfavr/debian-n1x.
#
# IMPORTANT: Only redistributable open-source packages (GPL-2.0 / MIT / BSD)
# are included in the public APT repository. Proprietary NVIDIA userspace/GSP
# firmware and Windows DSP/CCU blobs are NEVER uploaded here; they are built
# or extracted locally on the user's machine by install-debian-n1x.sh.

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
REPO="${GITHUB_REPO:-pfavr/debian-n1x}"
TAG="${APT_TAG:-apt-sid}"
GPG_UID="${GPG_UID:-Peter Favrholdt (Debian N1X APT Repository) <linux@how.dk>}"
APT_DIR="$ROOT/apt-repo"

rm -rf "$APT_DIR"
mkdir -p "$APT_DIR"

if [[ $# -gt 0 ]]; then
  DEBS=("$@")
else
  DEBS=("$ROOT"/out/*.deb)
fi

for deb in "${DEBS[@]}"; do
  [[ -f "$deb" ]] || continue
  bn="$(basename "$deb")"
  # Guardrail: refuse to upload proprietary NVIDIA userspace or GSP firmware debs
  case "$bn" in
    nvidia-userspace-*|nvidia-firmware-*|*-dbg_*|linux-libc-dev_*)
      echo "  [skip non-redistributable/aux] $bn"
      continue
      ;;
  esac
  # GitHub Releases normalizes '~' and ':' in asset filenames to '.'; normalize
  # before dpkg-scanpackages so Filename: in Packages matches GitHub's URLs 1:1.
  safe_bn="${bn//[~:]/.}"
  cp -v "$deb" "$APT_DIR/$safe_bn"
done

cd "$APT_DIR"
if ! ls *.deb >/dev/null 2>&1; then
  echo "ERROR: No redistributable .deb files staged in $APT_DIR" >&2
  exit 1
fi

echo "==> Generating APT Packages & Release metadata..."
dpkg-scanpackages -m . > Packages
sed -i 's|^Filename: \./|Filename: |' Packages
gzip -9c Packages > Packages.gz

apt-ftparchive \
  -o APT::FTPArchive::Release::Origin="pfavr/debian-n1x" \
  -o APT::FTPArchive::Release::Label="Debian Sid N1X Repository" \
  -o APT::FTPArchive::Release::Suite="sid" \
  -o APT::FTPArchive::Release::Codename="sid" \
  -o APT::FTPArchive::Release::Architectures="arm64 all" \
  -o APT::FTPArchive::Release::Description="Debian Sid arm64 kernel, platform support, and camera DKMS packages for NVIDIA N1X laptops" \
  release . > Release

echo "==> Signing Release & InRelease with GPG key: $GPG_UID..."
gpg --batch --yes --local-user "$GPG_UID" --armor --detach-sign -o Release.gpg Release
gpg --batch --yes --local-user "$GPG_UID" --clearsign -o InRelease Release

mkdir -p "$ROOT/keyring"
gpg --export "$GPG_UID" > "$ROOT/keyring/debian-n1x-archive-keyring.gpg"

if [[ "${NO_UPLOAD:-0}" == "1" ]]; then
  echo "==> NO_UPLOAD=1 set; APT repo staged locally in $APT_DIR"
  ls -lh "$APT_DIR"
  exit 0
fi

echo "==> Ensuring GitHub Release '$TAG' exists on $REPO..."
if ! REL_JSON="$(gh api "repos/${REPO}/releases/tags/${TAG}" 2>/dev/null)"; then
  REL_JSON="$(gh api "repos/${REPO}/releases" \
    -f tag_name="${TAG}" \
    -f target_commitish="main" \
    -f name="Debian Sid arm64 APT Repository (Rolling)" \
    -f body="Rolling GPG-signed flat APT repository for \`pfavr/debian-n1x\` (open-source GPL/BSD/MIT packages only).

Configured automatically by \`install-debian-n1x.sh\`, or manually via \`/etc/apt/sources.list.d/debian-n1x.sources\`:
\`\`\`
Types: deb
URIs: https://github.com/${REPO}/releases/download/${TAG}
Suites: ./
Signed-By: /usr/share/keyrings/debian-n1x-archive-keyring.gpg
\`\`\`" \
    -F draft=false \
    -F prerelease=false)"
fi

REL_ID="$(printf '%s' "$REL_JSON" | python3 -c 'import sys,json; print(json.load(sys.stdin)["id"])')"
UPLOAD_URL="$(printf '%s' "$REL_JSON" | python3 -c 'import sys,json; print(json.load(sys.stdin)["upload_url"].split("{")[0])')"
TOKEN="$(gh auth token)"

# Upload .deb packages FIRST, then Packages/Release/InRelease metadata LAST for atomic clients
upload_asset() {
  local file="$1"
  local force="${2:-0}"
  local name local_size existing_info existing_id existing_size
  name="$(basename "$file")"
  local_size="$(stat -c %s "$file")"
  existing_info="$(gh api "repos/${REPO}/releases/${REL_ID}/assets?per_page=100" \
    --jq ".[] | select(.name == \"${name}\") | \"\(.id) \(.size)\"" | head -n 1 || true)"
  if [[ -n "$existing_info" ]]; then
    existing_id="${existing_info%% *}"
    existing_size="${existing_info##* }"
    if [[ "$force" != "1" && "$existing_size" == "$local_size" ]]; then
      echo "  -> Keeping unchanged $name ($(du -h "$file" | awk '{print $1}'))"
      return 0
    fi
    gh api -X DELETE "repos/${REPO}/releases/assets/${existing_id}" >/dev/null
  fi
  echo "  -> Uploading $name ($(du -h "$file" | awk '{print $1}'))..."
  curl -fsSL -X POST \
    -H "Authorization: Bearer $TOKEN" \
    -H "Content-Type: application/octet-stream" \
    --data-binary "@$file" \
    "${UPLOAD_URL}?name=${name}" >/dev/null
}

for f in "$APT_DIR"/*.deb; do
  upload_asset "$f" 0
done
for meta in Packages Packages.gz Release Release.gpg InRelease; do
  upload_asset "$APT_DIR/$meta" 1
done

# Prune superseded .deb revisions after the new Packages/InRelease is live
while IFS=' ' read -r aid aname; do
  [[ -n "$aid" && "$aname" == *.deb ]] || continue
  if [[ ! -f "$APT_DIR/$aname" ]]; then
    echo "  -> Pruning superseded release asset $aname..."
    gh api -X DELETE "repos/${REPO}/releases/assets/${aid}" >/dev/null || true
  fi
done < <(gh api "repos/${REPO}/releases/${REL_ID}/assets?per_page=100" \
  --jq '.[] | "\(.id) \(.name)"' || true)

echo "==> APT Repository published: https://github.com/${REPO}/releases/download/${TAG}"
