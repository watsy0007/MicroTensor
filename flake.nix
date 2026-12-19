{
  description = "MicroTensor development environment";
  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    microhs = { url = "github:augustss/MicroHs/master"; flake = false; };
  };
  outputs = { self, nixpkgs, microhs }:
    let
      systems = [ "aarch64-darwin" "aarch64-linux" "x86_64-linux" "x86_64-darwin" ];
      each = nixpkgs.lib.genAttrs systems;
    in {
      devShells = each (system:
        let
          pkgs = import nixpkgs { inherit system; };
          pythonEnv = pkgs.python3.withPackages (ps: with ps; [
              numpy tokenizers
            ]);
          mk = source: variant: pkgs.mkShell {
            packages = with pkgs; [ git gnumake pkg-config pcre2 icu zsh neovim ripgrep fd fzf curl cacert patchelf pythonEnv bash time ];
            MHS_SOURCE = "${source}";
            MHS_VARIANT = variant;
            CC = "gcc";
            CXX = "g++";
            shellHook = ''
              if [ ! -x /bin/sh ]; then
                ln -sfn ${pkgs.bash}/bin/sh /bin/sh
              fi
              export PATH="$HOME/.mcabal/bin:$PATH"
              echo "MicroHs source: $MHS_SOURCE ($MHS_VARIANT)"
              echo "Run make toolchain once, then make smoke."
            '';
          };
        in {
          default = mk microhs "master";
          container = mk microhs "master";
        });
    };
}
