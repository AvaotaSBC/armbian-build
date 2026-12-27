#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-2.0
# Fetch one ARM64 package from an AvaotaSBC release on the build host.
set -euo pipefail

repo=$1
package=$2
output=$3
curl_args=(--fail --silent --show-error --location --proto '=https' --retry 3 --connect-timeout 15 --max-time 300)
metadata=$(curl "${curl_args[@]}" "https://api.github.com/repos/AvaotaSBC/$repo/releases/latest")
asset=$(jq -er --arg prefix "${package}_" '
	[.assets[] | select(.name | startswith($prefix) and endswith("_arm64.deb"))]
	| if length != 1 then error("Expected one ARM64 release asset for " + $prefix)
	  else .[0] | [.name, .digest, .browser_download_url] | @tsv end
' <<< "$metadata")
IFS=$'\t' read -r name digest url <<< "$asset"
if [[ ! $digest =~ ^sha256:[a-f0-9]{64}$ || $url != "https://github.com/AvaotaSBC/$repo/releases/download/"* ]]; then
	echo "Invalid release digest or download URL for $name" >&2
	exit 1
fi

echo "Downloading $repo/$name"
tmp=$(mktemp "${output}.XXXXXXXX")
trap 'rm -f -- "$tmp"' EXIT
curl "${curl_args[@]}" --output "$tmp" "$url"
printf '%s  %s\n' "${digest#sha256:}" "$tmp" | sha256sum --check -
if [[ $(dpkg-deb -f "$tmp" Package) != "$package" ||
      $(dpkg-deb -f "$tmp" Architecture) != arm64 ||
      $name != "${package}_$(dpkg-deb -f "$tmp" Version)_arm64.deb" ]]; then
	echo "Unexpected package metadata in $name" >&2
	exit 1
fi
chmod 0644 "$tmp"
mv -f -- "$tmp" "$output"
