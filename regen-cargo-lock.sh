#!/usr/bin/env -S nix shell nixpkgs#bash nixpkgs#cargo nixpkgs#git nixpkgs#coreutils nixpkgs#gnused nixpkgs#gnugrep --command bash

# flake-lib artifactHook: regenerate the vendored Cargo.lock (upstream ships none). flake-lib invokes it with NEW_REV / FLAKE_ROOT / GH_OWNER / GH_REPO. Because cargoLock is hash-free, it emits no extra hashes.

set -euo pipefail

work=$(mktemp -d)
trap 'rm -rf "${work}"' EXIT

git clone --quiet "https://github.com/${GH_OWNER}/${GH_REPO}.git" "${work}/src"
git -C "${work}/src" checkout --quiet "${NEW_REV}"

# Drop the atty advisory chain (GHSA-g98v-hv3f-hcfr): bindgen 0.60 pulls clap 3 / env_logger 0.9 → atty. Resolve against 0.68 instead (see the matching bump in flake.nix's build postPatch). If upstream's requirement shifts, fail loudly rather than silently re-vendoring the vulnerable tree.
cuse_toml="${work}/src/cuse-lowlevel/Cargo.toml"
grep -q '^bindgen = "0.60"$' "${cuse_toml}" || {
  echo "regen-cargo-lock: the cuse-lowlevel bindgen pin moved, so the atty bump in flake.nix no longer matches it" 1>&2
  exit 1
}
sed -i 's/^bindgen = "0.60"$/bindgen = "0.68"/' "${cuse_toml}"

# Keep cargo's progress off stdout. The hook's stdout is flake-lib's name=value channel, and we emit nothing there because cargoLock is hash-free.
(cd "${work}/src" && cargo generate-lockfile) 1>&2
cp "${work}/src/Cargo.lock" "${FLAKE_ROOT}/Cargo.lock"
