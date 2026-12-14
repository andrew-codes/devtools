{
  description = "devtools";

  inputs = {
    # Use `github:NixOS/nixpkgs/nixpkgs-26.05-darwin` to use Nixpkgs 26.05.
    nixpkgs.url = "github:NixOS/nixpkgs/nixpkgs-26.05-darwin";
    # Use `github:nix-darwin/nix-darwin/nix-darwin-26.05` to use Nixpkgs 26.05.
    nix-darwin.url = "github:nix-darwin/nix-darwin/nix-darwin-26.05";
    nix-darwin.inputs.nixpkgs.follows = "nixpkgs";

    home-manager.url = "github:nix-community/home-manager/release-26.05";
    home-manager.inputs.nixpkgs.follows = "nixpkgs";

    nix-homebrew.url = "github:zhaofengli/nix-homebrew";

    # Linux gets its own nixpkgs, from the `nixos-26.05` channel. The input above
    # is the `-darwin` channel, which only advances when the macOS jobs pass: a
    # revision of it carries no promise that Hydra finished the Linux builds, so
    # a Linux machine on it can miss the binary cache and compile from source.
    # `nixos-26.05` advances only after the Linux jobs pass. Same release, so
    # package versions stay close to macOS; home-manager (release-26.05) is
    # shared and takes whichever nixpkgs it is handed.
    nixpkgs-linux.url = "github:NixOS/nixpkgs/nixos-26.05";
  };

  outputs = inputs@{ self, nix-darwin, nix-homebrew, home-manager, nixpkgs, nixpkgs-linux }:
    let
      # The one username line to change if this isn't your machine.
      # bootstrap.sh offers to rewrite this for you if your macOS username differs.
      user = "andrew";
      # That account's numeric uid (`id -u`). 501 is the first admin account on
      # any Mac; setup/macOS.sh rewrites this line when the real one differs
      # (a second account created first gets 502, and home-manager's activation
      # refuses with "UID is ..., expected ..." when it doesn't match).
      uid = 501;

      profiles = import ./profiles.nix;

      # One system per profile. `profile` reaches configuration.nix and
      # home.nix as a specialArgs value (a string, "personal" or "work"), so
      # evaluation stays pure: nothing here reads a file, and the machine's
      # recorded profile is only used to pick which output to build.
      mkDarwin = profile: nix-darwin.lib.darwinSystem {
        specialArgs = { inherit user uid profile; };
        modules = [
          ./configuration.nix
          nix-homebrew.darwinModules.nix-homebrew
          home-manager.darwinModules.home-manager
          {
            home-manager.useGlobalPkgs = true;
            home-manager.useUserPackages = true;
            # home-manager refuses to clobber a file it didn't create, which
            # otherwise aborts the switch on a machine that already has a real
            # ~/.zshrc, ~/.gitconfig, etc. Move the existing file aside as
            # <name>.bak instead of failing.
            home-manager.backupFileExtension = "bak";
            home-manager.extraSpecialArgs = {
              inherit user uid profile;
              homeDirectory = "/Users/${user}";
            };
            home-manager.users.${user} = import ./home.nix;
          }
        ];
      };

      # The Linux login user and home directory come from the machine, never from
      # this file: the Linux user is whatever account home-ops (or anyone) created,
      # not necessarily the `user` above. setup/linux.sh exports them as
      # DEVTOOLS_USER and DEVTOOLS_HOME and builds with `--impure`, the only way an
      # evaluation can read the environment. The fallbacks are for pure evaluation
      # (`nix flake check`, `nix eval` without --impure), which sees an empty
      # environment. home-manager's activation compares them with the real
      # $USER and $HOME and refuses to run on a mismatch, so a stale fallback
      # fails loudly instead of configuring the wrong account.
      linuxUser =
        let u = builtins.getEnv "DEVTOOLS_USER"; in if u != "" then u else user;
      linuxHome =
        let h = builtins.getEnv "DEVTOOLS_HOME"; in if h != "" then h else "/home/${linuxUser}";

      linuxSystem = "x86_64-linux";
      linuxPkgs = import nixpkgs-linux {
        system = linuxSystem;
        # terraform and the 1Password and CodeQL CLIs are unfree, as on macOS
        # (configuration.nix sets the same).
        config.allowUnfree = true;
      };

      # Standalone home-manager: Linux has no nix-darwin, and the machine's own
      # OS stays Ubuntu's, so only the user environment is declared here. The
      # same home.nix serves both OSes; it branches on pkgs.stdenv.
      mkLinux = profile: home-manager.lib.homeManagerConfiguration {
        pkgs = linuxPkgs;
        extraSpecialArgs = {
          user = linuxUser;
          homeDirectory = linuxHome;
          inherit profile;
        };
        modules = [ ./home.nix ];
      };
    in
    {
      # `mac-<profile>` is what rebuild.sh and setup/macOS.sh build, from the
      # profile recorded in ~/.config/devtools/profile. `mac` predates profiles
      # and stays the personal one, so anything that still names it is unchanged.
      darwinConfigurations =
        builtins.listToAttrs (map
          (profile: { name = "mac-${profile}"; value = mkDarwin profile; })
          profiles.names)
        // { mac = mkDarwin profiles.default; };

      # `linux-<profile>`, for x86_64 Ubuntu. setup/linux.sh builds the one for
      # the recorded profile. There is no bare `linux` alias: nothing predates
      # profiles here.
      homeConfigurations = builtins.listToAttrs (map
        (profile: { name = "linux-${profile}"; value = mkLinux profile; })
        profiles.names);

      # The home-manager CLI at the revision flake.lock pins, so setup/linux.sh
      # does not fetch whatever the release branch holds today.
      packages.${linuxSystem}.home-manager = home-manager.packages.${linuxSystem}.home-manager;
    };
}
