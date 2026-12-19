#!/usr/bin/env -S nix shell nixpkgs#bash nixpkgs#cargo nixpkgs#git nixpkgs#coreutils nixpkgs#gnused nixpkgs#gnugrep --command bash

set -euo pipefail

work=$(mktemp -d)
trap 'rm -rf "${work}"' EXIT

git clone --quiet "https://github.com/${GH_OWNER}/${GH_REPO}.git" "${work}/src"
git -C "${work}/src" checkout --quiet "${NEW_REV}"

# Avoid the atty advisory chain (GHSA-g98v-hv3f-hcfr) while retaining the CargoCallbacks API. Keep this override in sync with flake.nix.
cuse_toml="${work}/src/cuse-lowlevel/Cargo.toml"
grep -q '^bindgen = "0.60"$' "${cuse_toml}" || {
  echo "regen-cargo-lock: the cuse-lowlevel bindgen pin moved, so the atty bump in flake.nix no longer matches it" 1>&2
  exit 1
}
sed -i 's/^bindgen = "0.60"$/bindgen = "0.68"/' "${cuse_toml}"

# Keep cargo's progress off stdout. The hook's stdout is flake-lib's name=value channel, and we emit nothing there because cargoLock is hash-free.
(cd "${work}/src" && cargo generate-lockfile) 1>&2
cp "${work}/src/Cargo.lock" "${FLAKE_ROOT}/Cargo.lock"
