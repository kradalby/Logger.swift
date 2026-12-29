{
  description = "Logger.swift - tiny coloured logging for Swift";

  # Pins live in .tack/pins.toml (`recomposable = true`); flake.nix only declares
  # placeholders so plain flakes can `follows` them (manic-systems/tack#260).
  inputs = {
    empty = {
      url = "file+https://raw.githubusercontent.com/NixOS/nixpkgs/619c39f6eac5d1ed6b8f073a9414baf7034b2356/nixos/tests/empty-file";
      flake = false;
    };
    nixpkgs.follows = "empty";
  };

  outputs =
    { self, ... }@args:
    let
      inputs = (import ./.tack) {
        overrides = args.tackOverrides or { };
        flakeInputs = args;
      };
      inherit (inputs) nixpkgs;
      inherit (nixpkgs) lib;

      eachSystem =
        f:
        lib.genAttrs [ "x86_64-linux" "aarch64-linux" "aarch64-darwin" ] (
          system: f nixpkgs.legacyPackages.${system}
        );

      only =
        paths:
        lib.fileset.toSource {
          root = ./.;
          fileset = lib.fileset.unions paths;
        };

      loggerFor =
        pkgs:
        pkgs.swiftPackages.stdenv.mkDerivation (finalAttrs: {
          pname = "Logger.swift";
          version = "0";
          # SwiftPM rejects a manifest whose test target has no sources.
          src = only [
            ./Package.swift
            ./Package.resolved
            ./Sources
            ./Tests
          ];

          nativeBuildInputs = with pkgs; [
            swift
            swiftpm
          ];

          swiftpmDeps = pkgs.swiftPackages.fetchSwiftPMDeps {
            src = only [ ./Package.resolved ];
            # Carries the digest: under a fixed name a changed pin reuses the old
            # store path instead of failing on the hash.
            name = "Logger.swift-deps-${
              builtins.substring 0 12 (builtins.hashFile "sha256" ./Package.resolved)
            }";
            hash = "sha256-W6shdisAj4fvqEyUj0h2h+PLdNvBDxpwnI74XANMnUc=";
          };

          # Not swift-build, the default since 6.4: it is unreliable in nixpkgs.
          swiftpmFlags = [
            "--build-system"
            "native"
          ];

          # swiftpmHook installs shared libraries only. Importing Logger loads
          # Rainbow's module, so that ships too; the archive holds its code.
          postInstall =
            let
              os = if pkgs.stdenv.hostPlatform.isDarwin then "macosx" else "linux";
            in
            ''
              products=$(swiftpmBinPath)
              install -Dm644 -t $out/lib "$products/libLogger.a"
              install -Dm644 -t $out/lib/swift/${os} "$products"/Modules/{Logger,Rainbow}.swift{module,doc}
            '';

          passthru.tests = {
            unit = finalAttrs.finalPackage.overrideAttrs {
              pname = "Logger.swift-unit-tests";
              doCheck = true;
              # A test bundle can exit 0 having run nothing.
              preCheck = ''
                swiftpmFlagsArray+=(--xunit-output "$TMPDIR/results.xml")
              '';
              postCheck = ''
                grep -qs '<testcase classname="LoggerTests\.' "$TMPDIR"/results*.xml
              '';
              installPhase = "touch $out";
            };

            # What the package installs is enough to import, link and run.
            consumer = pkgs.swiftPackages.stdenv.mkDerivation {
              name = "Logger.swift-consumer";
              src = ./nix/consumer;
              inherit (finalAttrs) nativeBuildInputs swiftpmFlags;
              buildInputs = [ finalAttrs.finalPackage ];
              installPhase = ''
                "$(swiftpmBinPath)/consumer" | grep linked
                touch $out
              '';
            };
          };

          meta = {
            description = "Tiny wrapper around print for prettier output";
            homepage = "https://github.com/kradalby/Logger.swift";
          };
        });
    in
    {
      packages = eachSystem (pkgs: rec {
        Logger = loggerFor pkgs;
        default = Logger;
      });

      checks = eachSystem (pkgs: {
        inherit (self.packages.${pkgs.stdenv.hostPlatform.system}.default.tests) unit consumer;
      });

      # `nix develop`: the package's own stdenv and inputs.
      devShells = eachSystem (pkgs: {
        default = (pkgs.mkShell.override { inherit (pkgs.swiftPackages) stdenv; }) {
          inputsFrom = [ self.packages.${pkgs.stdenv.hostPlatform.system}.default ];
          # No cache has swift-format for Darwin, and building it needs Xcode.
          packages = lib.optional pkgs.stdenv.hostPlatform.isLinux pkgs.swiftPackages.swift-format;
        };
      });
    };
}
