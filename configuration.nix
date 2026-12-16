{ user, uid, profile, pkgs, lib, ... }:

let
  profiles = import ./profiles.nix;
  overlay = profiles.overlay profile;
in

{
  # Determinate already manages the Nix daemon, so nix-darwin shouldn't.
  nix.enable = false;

  nixpkgs.config.allowUnfree = true;
  nixpkgs.hostPlatform = "aarch64-darwin";

  system.primaryUser = user;
  # Nothing else here sets the login shell: home-manager's `programs.zsh` only
  # writes ~/.zshrc, it never touches the account record, so an account whose
  # shell was set to bash out of band stays on bash. nix-darwin does set it,
  # via `dscl . -create /Users/<user> UserShell`, but only for users listed in
  # `knownUsers` -- which is what opts this account into being managed here.
  #
  # The uid/gid have to match the real account or nix-darwin prints "existing
  # user has unexpected uid, skipping" and leaves the shell alone, and
  # home-manager's activation stops with "UID is ..., expected ...". The uid
  # comes from flake.nix (setup/macOS.sh writes this machine's `id -u` there;
  # 501 is the first admin account on any Mac). 20 is staff everywhere;
  # confirm with `id -g` if a switch ever reports that warning.
  #
  # Existing accounts are never re-created -- nix-darwin only runs
  # `sysadminctl -addUser` when the user doesn't exist, and otherwise just
  # updates these properties in place.
  users.knownUsers = [ user ];
  users.users.${user} = {
    inherit uid;
    gid = 20;  # staff
    home = "/Users/${user}";
    shell = pkgs.zsh;
    # Only consulted if nix-darwin ever creates the account rather than
    # adopting one macOS already made, but the option defaults to true and a
    # hidden primary account doesn't appear at the login window.
    isHidden = false;
  };
  # Also list it in /etc/shells, so `chsh` accepts it by hand later.
  environment.shells = [ pkgs.zsh ];
  system.stateVersion = 6;
  system.defaults = {
    NSGlobalDomain = {
      AppleInterfaceStyle = "Dark";
      KeyRepeat = 2;          # fast key repeat
      InitialKeyRepeat = 15;  # short delay before repeat
      _HIHideMenuBar = true;  # auto-hide the menu bar
      AppleShowAllExtensions = true;
    };
    dock.autohide = true;
    finder.FXPreferredViewStyle = "Nlsv";  # list view by default
    finder.CreateDesktop = false;          # clean desktop
    trackpad.Clicking = false;              # tap to click
  };
  # claude-code and claude-code@latest install the same app, so Homebrew
  # refuses to install the latter while the former is still around. Run this
  # ahead of the homebrew module's own activation (which just runs `brew
  # bundle` over the casks list above and, with cleanup = "none", never
  # uninstalls a cask dropped from that list) so the swap doesn't need
  # `onActivation.cleanup` turned on for every other unlisted package too.
  system.activationScripts.preActivation.text = ''
    if /opt/homebrew/bin/brew list --cask claude-code &>/dev/null; then
      /opt/homebrew/bin/brew uninstall --cask claude-code || true
    fi
  '';
  # Raycast replaces Spotlight search, so keep Spotlight's own indexing off.
  system.activationScripts.postActivation.text = ''
    mdutil -i off -d / >/dev/null
  '' + lib.optionalString overlay.rosetta ''

    # Rosetta 2, for the CodeQL CLI (its build tracer is x86_64). Apple silicon
    # only, and only when its runtime is not already installed (oahd is on
    # demand, so the file is the steadier check).
    # Never fails the rebuild: offline or a declined license just warns.
    if [ "$(/usr/bin/uname -m)" = arm64 ] && [ ! -e /Library/Apple/usr/libexec/oah/libRosettaRuntime ]; then
      /usr/sbin/softwareupdate --install-rosetta --agree-to-license \
        || echo "warning: could not install Rosetta; CodeQL's build tracer needs it" >&2
    fi
  '' + ''

    # user.signingkey and user.email are machine-specific (each dev machine has
    # its own SSH signing key, and this repo is public so the address is not
    # tracked), so neither is symlinked by this repo -- they're pulled in via
    # home/.gitconfig's `[include] path = ~/.gitconfig.local`.
    if [ ! -f "/Users/${user}/.gitconfig.local" ]; then
      echo ""
      echo "==================================================================="
      echo "NEXT STEP: create ~/.gitconfig.local with this machine's git"
      echo "signing key, e.g.:"
      echo ""
      echo "  [user]"
      echo "      signingkey = ssh-ed25519 AAAA..."
      echo "==================================================================="
    fi

    # Warning only: activation carries on. A machine that predates this check
    # got its address from the tracked home/.gitconfig, which no longer sets one.
    if ! ${pkgs.git}/bin/git config --file "/Users/${user}/.gitconfig.local" --get user.email >/dev/null 2>&1; then
      echo ""
      echo "==================================================================="
      echo "NEXT STEP: ~/.gitconfig.local has no user.email, so commits on this"
      echo "machine have no author address. Set it with:"
      echo ""
      echo "  git config --file ~/.gitconfig.local user.email you@example.com"
      echo "==================================================================="
    fi
  '';
  nix-homebrew = {
    enable = true;
    inherit user;
    autoMigrate = true;
  };
  homebrew = {
    enable = true;
    # "none" leaves Homebrew packages that aren't listed here alone. Anything
    # installed out of band (bash, git, gcc, ghostty, ...) survives a rebuild.
    onActivation.cleanup = "none";
    onActivation.autoUpdate = true;
    # A rebuild leaves installed packages at their version (onActivation.upgrade
    # is off). backroom is the exception: it follows its latest release. The flag
    # takes the short name; brew silently ignores the full tap name here.
    onActivation.extraFlags = [ "--force" ]
      ++ lib.optional (!(builtins.elem "andrew-codes/tap/backroom" overlay.remove.brews))
        "--upgrade-formulae=backroom";
    # What each profile drops from these two lists is in profiles.nix.
    brews = profiles.without overlay.remove.brews [
      "herdr"
      "weaveworks/tap/gitops"
      "datawire/blackbird/telepresence"
      "mas"  # for driving the App Store by hand; see mas-apps.nix
      # nixpkgs also ships tmux, but Homebrew is what's wanted here: it tracks
      # upstream releases closely and builds against the system libraries the
      # terminal already uses. brew bundle no-ops when it's already installed.
      "tmux"
      # macOS notifications, used by home/.claude/hooks/fm-notify.sh. Homebrew
      # rather than nixpkgs: nixpkgs repackages upstream's Intel-only binary,
      # which fails with "Bad CPU type" on Apple Silicon without Rosetta, while
      # the formula ships a native arm64 bottle.
      "terminal-notifier"
      # Grafana's CLI; personal only. Homebrew core ships a bottle with the
      # release version stamped in, and `brew upgrade` tracks upstream. Its
      # service account token lives in the OS keychain, not in this repo.
      "gcx"
      # backroom, ephemeral local VMs for agents; work only. Its release workflow
      # publishes the formula to andrew-codes/tap.
      "andrew-codes/tap/backroom"
    ];
    casks = profiles.without overlay.remove.casks [
      "wezterm"
      "claude-code@latest"
      "claude"    # Claude Desktop; personal only
      # Codex desktop now ships inside the ChatGPT app; Homebrew's separate
      # codex-app cask is deprecated in favor of it.
      "chatgpt"   # personal only
      # Codex CLI (OpenAI's `codex` command), separate from the desktop app
      # above. Personal only. homebrew-cask's `codex` cask installs the
      # official release binary; it is autobumped upstream and `brew upgrade`
      # (onActivation.autoUpdate) tracks it.
      "codex"
      # Infinitary, the AI studio app. Both profiles. Its own tap's cask (the
      # stable channel); brew bundle taps infinitary-labs/tap from the full name,
      # as it does for gitops above. A copy from Homebrew updates through
      # Homebrew, not inside the app.
      "infinitary-labs/tap/infinitary"
      "1password"
      "1password-cli"
      "docker-desktop"
      "raycast"
      "thebrowsercompany-dia" # Dia; unpinned like every cask, and it updates itself
      # Chrome stable, at /Applications/Google Chrome.app. chrome-devtools-axi
      # launches the installed stable channel by default and has nothing else to
      # fall back on, so without this every screenshot fails with
      # BRIDGE_NOT_READY. Self-updating, so unpinned like Dia.
      "google-chrome"
      "logi-options+"
      "lens"
      "zed"
      # CodeQL CLI; personal only. nixpkgs' codeql is Linux-only, so the cask is
      # the only macOS route. Lets agents run `codeql` locally before a PR.
      "codeql"
      # The font everything renders in. A cask, not nixpkgs: home-manager's copy
      # lands in a nested ~/Library/Fonts/HomeManager folder macOS never indexed.
      "font-hack-nerd-font"
    ];
    # No `masApps` here on purpose -- brew bundle can't install Mac App Store
    # apps from inside activation. The app list lives in mas-apps.nix and is
    # applied by setup/macOS.sh; that file explains why.
  };
}
