{
  description = "My personal website";

  inputs = {
    nixpkgs.url = "https://channels.nixos.org/nixpkgs-unstable/nixexprs.tar.zst";
    flake-parts.url = "github:hercules-ci/flake-parts";
    treefmt-nix = {
      url = "github:numtide/treefmt-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs =
    inputs@{ flake-parts, ... }:
    flake-parts.lib.mkFlake { inherit inputs; } {
      systems = [
        "aarch64-darwin"
        "aarch64-linux"
        "x86_64-linux"
      ];

      imports = [ inputs.treefmt-nix.flakeModule ];

      perSystem =
        { system, pkgs, ... }:
        let
          # Temporary overlay for newer pnpm
          # while https://github.com/NixOS/nixpkgs/pull/569968
          # is in review.
          # I need a new pnpm because of
          # https://github.com/advisories/GHSA-385w-h9pq-mg7q
          currentVersion = "12.25.1";
          custom_pnpm = pkgs.callPackage ./pnpm.nix {
            version = currentVersion;
            srcHash = "sha256-Eg/6R7HYDF3iiAxCAEpqxLS8fZ0iLFPfv/1cnGNH+BI=";
            cargoHash = "sha256-7MtuBGb4FgUIj6nHViEqg9lwsDGH5zGNsbucblnLu3M=";
          };

          custom_pnpm_bin = pkgs.callPackage ./pnpm-bin.nix {
            version = currentVersion;
            hashes = {
              # get with `nix store prefetch-file --json --hash-type sha256 <url>`
              "x86_64-linux" = "sha256-OQSV6Yrb7X/wDYwoKNaO45rQtb2VSQ4eG+dF5f27dyM=";
              "aarch64-darwin" = "sha256-QIWqxSnGWD0OaAUHmkgm+uxPHb98a1vOsXi633tY1Ik=";
            };
          };

          pkgsWithPnpmOverlay = import inputs.nixpkgs {
            inherit system;
            overlays = [
              (final: prev: {
                pnpm_12 =
                  let
                    noOverride = final.lib.versionAtLeast prev.pnpm_12.version currentVersion;
                  in
                  final.lib.warnIf noOverride "pnpm_12 has been updated to at least ${currentVersion}, remove overlay"
                    (if noOverride then prev.pnpm_12 else custom_pnpm);
              })
            ];
          };
        in
        {
          devShells = {
            default = pkgs.mkShellNoCC {
              packages = with pkgsWithPnpmOverlay; [
                nodejs_26
                pnpm_12
                just
              ];
            };

            # Again, temporary devshell
            # there's almost certainly a nicer way to do this without repeating myself
            # but this is intended to be temporary anyways
            pnpm-bin = pkgs.mkShellNoCC {
              packages = with pkgs; [
                nodejs_26
                custom_pnpm_bin
                just
              ];
            };
          };

          # Formatting/linting the files prettier doesn't
          treefmt = {
            programs = {
              nixfmt.enable = true; # This flake
              just.enable = true; # Justfile
              zizmor.enable = true; # GH Actions
              # prettier formats markdown,
              # but doesn't lint it (ie dead link scanning).
              # it's printWidth setting also breaks
              # existing line breaks.
              # so additionally use rumdl
              rumdl-check.enable = true; # Markdown
            };
          };
        };
    };
}
