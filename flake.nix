{
  inputs = {
    sops-nix.url = "github:Mic92/sops-nix";
    disko.url = "github:nix-community/disko";
    nixos-anywhere.url = "github:nix-community/nixos-anywhere";

    nixpkgs-unstable.url = "github:NixOS/nixpkgs/nixos-unstable";
    nixpkgs-24-11.url = "github:nixos/nixpkgs/nixos-24.11";
    nixpkgs-current.url = "github:nixos/nixpkgs/nixos-26.11";
    nixos-hardware.url = "github:NixOS/nixos-hardware/master";
    # Pinned: later revisions use the Linux 7.4 driver source, which does not build.
    # Unpin once https://github.com/cmspam/mt7927-nixos/issues/8 is fixed.
    mt7927.url = "github:cmspam/mt7927-nixos/5211f1800d4ce01c1adc8dabc5534f7be49626a9";

    nix-local-cache.url = "git+ssh://gitlab@git.ikovalev.nl/nix/nix-local-cache.git";

    gpd-fp-driver.url = "github:shokerplz/ft9362-driver/master";

    flake-parts.url = "github:hercules-ci/flake-parts";
    import-tree.url = "github:vic/import-tree";
    wrapper-modules.url = "github:BirdeeHub/nix-wrapper-modules";
  };

  outputs = inputs:
    inputs.flake-parts.lib.mkFlake {
      inherit inputs;
    } (inputs.import-tree [./modules]);
}
