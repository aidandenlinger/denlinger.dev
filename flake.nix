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
          # TODO: move to npm from pnpm
          # pnpm's development pace and breaking changes
          # causes issues with nixpkgs,
          # and that pace is enough of a reason to get off of it
          # and rely on npm for stability
          # https://github.com/NixOS/nixpkgs/pull/569968#issuecomment-7532022042
          # I wanted a new pnpm because of
          # https://github.com/advisories/GHSA-385w-h9pq-mg7q
          # nixpkgs has since applied this to their older pnpm12
          # but since I already bumped my pnpm it's safer to stay on
          # new versions
          currentVersion = "12.29.0";
          custom_pnpm = pkgs.callPackage ./pnpm.nix {
            version = currentVersion;
            srcHash = "sha256-GreiM4BOUwhrc27c1GBM+zoJFLFI3O3w1jEZiP6S5g0=";
            cargoHash = "sha256-eNb1BbI4lKJxiL3+l1J6AfVy+mkXVFdfrCLK2P07nTo=";
          };

          custom_pnpm_bin = pkgs.callPackage ./pnpm-bin.nix {
            version = currentVersion;
            hashes = {
              # get with `nix store prefetch-file --json --hash-type sha256 <url>`
              "x86_64-linux" = "sha256-pTtTb1NNEA0bHX50CUlZEL1SsgFKcxVq4d1GPbi2Hq8=";
              "aarch64-darwin" = "sha256-Rxi7KQisIc6rFqvE2dB12e9MSZiYLpWzNIRvk4Y4GlI=";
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
