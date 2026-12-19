{
  description = "vuinputd: container-safe mediation daemon for /dev/uinput using CUSE (joleuger/vuinputd). Each container gets a private virtual uinput, so concurrent compositors cannot grab each other's devices.";

  inputs = {
    flake-lib = {
      inputs.nixpkgs.follows = "nixpkgs";
      url = "github:jgus-org/flake-lib/v1";
    };
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
  };

  outputs =
    {
      self,
      flake-lib,
      nixpkgs,
    }:
    flake-lib.lib.eachDefaultLinuxSystem (
      system:
      let
        pin = import ./pin.nix;
        pkgs = import nixpkgs { inherit system; };
        inherit (pkgs) lib;
        orgFormatting = flake-lib.lib.mkFormatting {
          inherit self system;
        };
        source = {
          owner = "joleuger";
          repo = "vuinputd";
          track = "tag";
          type = "github";
        };
      in
      {
        checks.formatting = orgFormatting.check;
        formatter = orgFormatting.formatter;
        packages = rec {
          default = vuinputd;
          update-branches = flake-lib.lib.mkUpdateBranches {
            inherit pkgs source;
            extraBranchOwnedFiles = [ "Cargo.lock" ];
            minimumTrackingVersion = "0.3.0";
            pinSchema = "github";
          };
          update-version = flake-lib.lib.mkUpdateVersion {
            inherit pkgs source;
            artifactHook = ./regen-cargo-lock.sh; # regen-cargo-lock.sh regenerates the vendored Cargo.lock on version bumps
          };
          vuinputd = pkgs.rustPlatform.buildRustPackage {
            inherit (pin) version;
            buildInputs = [
              pkgs.fuse3 # cuse-lowlevel probes for fuse3 with pkg-config. CUSE support comes from fuse3.
              pkgs.udev # libudev crate (enumerate-udev)
            ];
            # The workspace also holds example and test crates whose tests need root and bwrap. Build and install only the daemon.
            cargoBuildFlags = [
              "--package"
              "vuinputd"
            ];
            # Upstream ships no Cargo.lock, so the build vendors a generated one. The update-version artifact hook refreshes that lock file.
            cargoLock.lockFile = ./Cargo.lock;
            doCheck = false;
            meta = {
              description = "Container-safe mediation daemon for /dev/uinput using CUSE";
              homepage = "https://github.com/joleuger/vuinputd";
              license = lib.licenses.mit;
              mainProgram = "vuinputd";
              platforms = [
                "x86_64-linux"
                "aarch64-linux"
              ];
            };
            nativeBuildInputs = [
              pkgs.pkg-config
              pkgs.rustPlatform.bindgenHook # libclang for cuse-lowlevel's bindgen build.rs
            ];
            # Local patches, not upstreamed yet. 0001 adds errno replies to force-feedback ioctls. 0002 proxies CUSE read and poll so the force-feedback handshake reaches device owners. 0003 forwards UI_ABS_SETUP so virtual-pad axes carry their absinfo ranges. Without 0003 every axis lands as min=max=0, and analog triggers read as a fixed half-press.
            patches = [
              ./0001-uinput-harden-FF-ioctl-forwarding.patch
              ./0002-cuse-implement-read-and-poll-proxying-the-real-uinpu.patch
              ./0003-uinput-forward-UI_ABS_SETUP-so-virtual-pad-axes-get-.patch
            ];
            pname = "vuinputd";
            postPatch = ''
              cp ${./Cargo.lock} Cargo.lock

              # Drop the atty advisory chain (GHSA-g98v-hv3f-hcfr, unmaintained, no fix available). Upstream's bindgen 0.60 pulls clap 3 and env_logger 0.9, which pull atty. Bindgen 0.63 split the CLI out, so the library no longer pulls atty. Version 0.68 is the last release before 0.69 deprecated the bindgen::CargoCallbacks unit form that build.rs uses. The same bump must appear in regen-cargo-lock.sh, which feeds the vendored Cargo.lock.
              substituteInPlace cuse-lowlevel/Cargo.toml \
                --replace-fail 'bindgen = "0.60"' 'bindgen = "0.68"'

              # fuse 3.17 added `struct libfuse_version`, which the lowlevel API references. Upstream's bindgen allowlist targets fuse 3.14 and keeps only `fuse.*`, so bindgen drops the type and the generated bindings fail to compile. Allowlist the type as well.
              substituteInPlace cuse-lowlevel/build.rs \
                --replace-fail '.allowlist_type("(?i)^fuse.*")' '.allowlist_type("(?i)^fuse.*").allowlist_type("(?i)^libfuse.*")'
            '';
            src = pkgs.fetchFromGitHub {
              inherit (source) owner repo;
              hash = pin.sourceHash;
              rev = pin.sourceRev;
            };
          };
        };
      }
    );
}
