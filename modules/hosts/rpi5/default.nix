{
  self,
  inputs,
  withSystem,
  ...
}: {
  flake.nixosConfigurations.rpi5 = withSystem "aarch64-linux" ({pkgs-current, ...}:
    inputs.nixpkgs-current.lib.nixosSystem {
      modules = [
        self.nixosModules.rpi5Configuration
      ];
      specialArgs = {
        inherit pkgs-current;
      };
    });
}
