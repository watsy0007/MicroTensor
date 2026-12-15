{
  description = "MicroTensor development environment";
  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    microhs = { url = "github:augustss/MicroHs/master"; flake = false; };
    asm-eval = { url = "github:augustss/MicroHs/asm-eval"; flake = false; };
  };
  outputs = { self, nixpkgs, microhs, asm-eval }:
    let
      systems = [ "aarch64-darwin" "aarch64-linux" "x86_64-linux" "x86_64-darwin" ];
      each = nixpkgs.lib.genAttrs systems;
    in {
      devShells = each (system:
        let
          pkgs = import nixpkgs { inherit system; };
          mk = source: variant: pkgs.mkShell {
            packages = with pkgs; [ git gnumake pkg-config zsh neovim ripgrep fd fzf curl cacert patchelf python3 ];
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
          asm = mk asm-eval "asm-eval";
        });
    };
}
