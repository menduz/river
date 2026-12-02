# Builds river from this fork: the main branch of
# https://codeberg.org/river/river (the development version of river 0.6, after
# the release of 0.5.0) with patches. The recipe of nixpkgs for river builds
# it. This file changes only the source, the version and the Zig
# dependencies.
#
# `riverSource` and `version` are for a flake that has this fork as an input,
# for example:
#
#   pkgs.callPackage "${inputs.river}/nix" {
#     riverSource = inputs.river;
#     version = "0.6.0-dev-${inputs.river.shortRev or "dirty"}";
#   }
#
# Without them, the recipe builds the files of this repository. (callPackage
# gives the river of nixpkgs in the argument `river`.)
#
# After a change of the Zig dependencies in build.zig.zon, the hash below
# changes. Then the build fails and shows the new hash. Put that hash below.
{
  lib,
  stdenv,
  river,
  callPackage,
  # Zig 0.17.1. mzde gives the Zig of kwm, so the system builds one Zig.
  riverZig ? callPackage ./zig.nix { },
  riverSource ? ../.,
  version ? "0.6.0-dev",
}:
let
  zigSystemDeps = callPackage ./zig-system-deps.nix { zig = riverZig; };

  # The files of the build. A change of the Nix files does not build river
  # again.
  source = builtins.path {
    name = "river-source";
    path = riverSource;
    filter =
      path: type:
      !(builtins.elem (baseNameOf path) [
        ".git"
        ".zig-cache"
        "zig-out"
        "zig-pkg"
        "result"
        "nix"
      ]);
  };
in
river.overrideAttrs (
  finalAttrs: previousAttrs: {
    inherit version;
    src = source;

    deps = zigSystemDeps {
      inherit (finalAttrs) pname version src;
      hash = "sha256-GeO50wSiU+E+HPvOXNaaJv5d7pUGODeQ/GHvW8JqJMI=";
    };

    # The recipe of nixpkgs builds with zig_0_16. This fork needs Zig 0.17.1.
    nativeBuildInputs =
      lib.filter (p: !(lib.hasPrefix "zig-" (p.name or ""))) previousAttrs.nativeBuildInputs
      ++ [ riverZig ];

    zigBuildFlags = previousAttrs.zigBuildFlags ++ [
      # The source has no .git directory. Without this flag, build.zig runs
      # git to find the version.
      "-Dversion-string=${finalAttrs.version}"
      # The official Zig does not find the dynamic linker of Nix in the
      # sandbox. Give it.
      "-Ddynamic-linker=${stdenv.cc.bintools.dynamicLinker}"
    ];

    passthru = previousAttrs.passthru // {
      updateScript = null;
    };
  }
)
