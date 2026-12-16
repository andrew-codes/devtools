# Machine profiles: one shared base configuration, plus a small overlay per
# profile that only removes from it.
#
#   personal  the base minus backroom, which only work installs. The default
#             whenever nothing selects a profile, so existing machines and
#             unflagged runs are unchanged.
#   work      the base minus 1Password and a few tools the work machine does
#             not get, with firstmate taken from andrew-codes' fork
#             (setup/fork-tools.sh).
#
# This is plain data and stays pure -- no files are read at evaluation time.
# Which profile a machine uses is recorded outside the repo by
# setup/profile.sh; flake.nix turns it into a `mac-<profile>` output, and
# rebuild.sh and setup/macOS.sh pick that output.
#
# setup/windows.sh cannot evaluate Nix, so it carries the same overlay by hand
# (WORK_OMIT_WINGET_PACKAGES, WITH_FORK_TOOLS and the
# `[ "$PROFILE" = personal ]` guards).
# Change both together; setup/windows-parity.md records the mapping.
#
# Linux uses this file directly (flake.nix's `linux-<profile>` outputs), through
# `overlayFor`, which adds what the platform itself rules out on top of the
# profile. setup/linux.sh reads the profile name and nothing else from here; the
# apt packages it installs (Chrome, Docker, Claude Code) are the same for both
# profiles, as the casks they stand in for are.
let
  # Every list a profile may remove from. Naming them all here keeps a
  # profile's `remove` from needing to spell out the ones it does not touch.
  noRemovals = {
    brews = [ ];     # homebrew.brews entries, as written in configuration.nix
    casks = [ ];     # homebrew.casks entries
    masApps = [ ];   # names in mas-apps.nix
    packages = [ ];  # home.packages, by package name (lib.getName)
    zshPlugins = [ ]; # oh-my-zsh plugins whose tool the profile drops
    goPackages = [ ]; # home.nix goPackages, by module path without the @version
    bin = [ ];       # home/bin scripts, by file name, left unlinked from ~/.local/bin
  };

  mkProfile =
    { remove ? { }
    , # Whether this profile uses 1Password at all: the `op` CLI, the service
      # account token stubbed into ~/.env, and (on macOS and Windows) the app.
      # See onePasswordDesktop for the part that is more than an install.
      onePassword ? true
    , # 1Password's desktop app as the SSH agent: it supplies the agent socket,
      # the agent.toml key list and the op-ssh-sign commit signer. A profile
      # without the app must also drop those, or every commit fails to sign.
      # Always false on Linux, whatever the profile says; see `platforms`.
      onePasswordDesktop ? onePassword
    , # firstmate from the andrew-codes fork, tracking its `main`. A profile
      # that sets this has home.nix (and setup/windows.sh) run
      # setup/fork-tools.sh. no-mistakes is not part of this: every profile
      # installs it from the fork's releases.
      forkTools ? false
    , # Rosetta 2 on Apple silicon, installed by configuration.nix's
      # postActivation. Only the CodeQL CLI needs it (its build tracer is an
      # x86_64 binary), so a profile without the codeql cask does not get it.
      rosetta ? true
    }: {
      remove = noRemovals // remove;
      inherit onePassword onePasswordDesktop forkTools rosetta;
    };

  overlays = {
    personal = mkProfile {
      remove.brews = [ "andrew-codes/tap/backroom" ];
    };

    work = mkProfile {
      onePassword = false;
      forkTools = true;
      rosetta = false;
      remove = {
        brews = [
          "weaveworks/tap/gitops"
          "datawire/blackbird/telepresence"
          "gcx"
        ];
        casks = [
          "1password"
          "1password-cli"
          "claude"
          "chatgpt"
          "codex"
          "codeql"
        ];
        masApps = [ "Dynamic Wallpaper Library" ];
        # kubeseal, fluxcd and cloudflared come from nixpkgs on both OSes. The
        # rest are in home.nix's Linux-only list, where they stand in for the
        # brews and the codeql cask above.
        packages = [ "kubeseal" "fluxcd" "cloudflared" "weave-gitops" "telepresence2" "codeql" ];
        # Go CLIs home.nix installs only on Linux, where gcx has no brew.
        goPackages = [ "github.com/grafana/gcx/cmd/gcx" ];
        zshPlugins = [ "fluxcd" ]; # wraps the flux CLI, which work does not get
        bin = [ "k8s" ];           # kubectl with the home-ops kubeconfig from 1Password
      };
    };
  };
  # What a platform rules out whatever the profile says. Applied over the
  # profile by `overlayFor`.
  #
  #   linux  1Password's desktop app is not there, and must not be assumed: the
  #          machine is a headless VM reached over SSH. Pointing SSH_AUTH_SOCK at
  #          the desktop agent's socket would also shadow the agent forwarded by
  #          the SSH client (the Mac's 1Password), which is how this machine signs
  #          commits and reaches GitHub, so none of the desktop-agent pieces
  #          (SSH_AUTH_SOCK, agent.toml, op-ssh-sign, the IdentityAgent override)
  #          exist there. `onePassword` stays as the profile says: the `op` CLI
  #          and the service account token do work on a headless machine.
  #          Rosetta is Apple's.
  platforms = {
    darwin = { };
    linux = { onePasswordDesktop = false; rosetta = false; };
  };
in
{
  default = "personal";
  names = builtins.attrNames overlays;
  overlay = profile: overlays.${profile};

  # The profile's overlay with its platform's restrictions applied. macOS's is
  # the profile's own, unchanged, so its evaluation does not move.
  overlayFor = { profile, platform }: overlays.${profile} // platforms.${platform};

  # `without removed list` is `list` minus every element named in `removed`.
  without = removed: builtins.filter (x: !(builtins.elem x removed));

  # setup/macOS.sh's Mac App Store list for a profile: one "<id> <name>" line
  # per app in mas-apps.nix that the profile keeps, empty when none remain.
  # mas-apps.nix is not a flake input -- see the comment there for why -- so
  # this is how the profile reaches it.
  masAppLines = profile:
    let
      apps = import ./mas-apps.nix;
      removed = overlays.${profile}.remove.masApps;
      kept = builtins.filter (n: !(builtins.elem n removed)) (builtins.attrNames apps);
    in
    builtins.concatStringsSep "\n" (map (n: "${toString apps.${n}} ${n}") kept);
}
