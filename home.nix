{ config, lib, pkgs, user, homeDirectory, profile, ... }:

let
  profiles = import ./profiles.nix;
  # One home.nix serves macOS (nix-darwin's home-manager module) and Linux
  # (standalone home-manager, flake.nix's `linux-<profile>`). Windows cannot
  # evaluate Nix and is setup/windows.sh's. Everything that differs by OS
  # branches on these two, so a third OS is a build error here, not a silent
  # fall-through to another OS's files.
  isDarwin = pkgs.stdenv.isDarwin;
  isLinux = pkgs.stdenv.isLinux;
  platform =
    if isDarwin then "darwin"
    else if isLinux then "linux"
    else throw "home.nix: unsupported platform ${pkgs.stdenv.hostPlatform.system}";
  overlay = profiles.overlayFor { inherit profile platform; };

  dotfiles = "${config.home.homeDirectory}/.dotfiles";
  # Which tracked file ~/.gitconfig.os and ~/.ssh/config-os point at, spelled out
  # per OS so a new OS has to choose rather than inherit another's. (Windows is
  # not evaluated here; setup/windows.sh makes the same choice by hand with
  # .gitconfig.windows and config-windows.)
  #
  # macOS: the 1Password signer and agent socket, or the empty `work` file for a
  # profile without the app. Linux: always its own file, and the profile does not
  # matter -- the machine has no 1Password desktop agent either way, so signing
  # goes through the SSH agent the client forwards (home/.gitconfig.linux).
  gitconfigOs = {
    darwin = if overlay.onePasswordDesktop then ".gitconfig.macos" else ".gitconfig.work";
    linux = ".gitconfig.linux";
  }.${platform};
  # Where the tracked home/.gitconfig is linked. `git config --global` writes
  # through a link at ~/.gitconfig into the checkout, and `gh auth login` runs
  # it, so on Linux that path is a real file which includes this link instead
  # (home.activation.ensureGitconfig). Provisioning only pulls a clean checkout.
  gitconfigShared = {
    darwin = ".gitconfig";
    linux = ".gitconfig.shared";
  }.${platform};
  sshConfigOs = {
    darwin = if overlay.onePasswordDesktop then "config-macos" else "config-work";
    linux = "config-linux";
  }.${platform};
  # Global npm CLIs installed via Volta. Bump a version here to upgrade it;
  # each is a semver range that npm itself resolves and satisfies in place.
  #
  # setup/windows.sh carries this same list -- Windows cannot evaluate Nix, so
  # there is nothing for it to import. Bump both together. The same goes for
  # axiAmbientContextTools, goPackages and secretEnvVars below.
  globalNpmPackages = [
    "@earendil-works/pi-coding-agent@^1.5.2" # https://www.npmjs.com/package/@earendil-works/pi-coding-agent
    "gh-axi@^0.1.51"                          # https://www.npmjs.com/package/gh-axi
    "chrome-devtools-axi@^0.1.46"             # https://www.npmjs.com/package/chrome-devtools-axi
    "quota-axi@^0.1.69"                       # https://www.npmjs.com/package/quota-axi
    "npm-axi@^0.1.1"                          # https://www.npmjs.com/package/npm-axi
    "lavish-axi@^0.1.96"                      # https://www.npmjs.com/package/lavish-axi
    "tasks-axi@^0.2.6"                        # https://www.npmjs.com/package/tasks-axi
    "@andrew-codes/twg-axi@^0.2.2"            # https://www.npmjs.com/package/@andrew-codes/twg-axi
    "backpass@^0.1.44"                        # https://www.npmjs.com/package/backpass
    "acpx@^0.22.0"                            # https://www.npmjs.com/package/acpx
  ];
  # The subset of the AXI CLIs above that ship an `axi <tool> setup hooks`
  # command: it installs a SessionStart hook so the tool's ambient context
  # (Lavish's live review sessions, the tasks backlog) is in front of the agent
  # from the first turn instead of needing a tool call. Both are documented as
  # explicit opt-in, idempotent, and self-repairing after a reinstall --
  # confirmed against `<tool> setup --help` for the versions pinned above -- so
  # installAxiAgentHooks below can run them on every rebuild. Pi is not one of
  # the harnesses they support; see the axi-ambient-context extension instead.
  axiAmbientContextTools = [ "lavish-axi" "tasks-axi" ];
  # Go modules installed via `go install`, pinned to a released tag. Their
  # own docs lead with an unpinned `curl | sh` from main with no checksum
  # verification; `go install @<tag>` instead goes through Go's module
  # system, which verifies against sum.golang.org.
  goPackages = [
    # v3 is a new major version, so the module path carries a /v3 suffix.
    "github.com/kunchenguid/treehouse/v3@v3.1.8" # https://github.com/kunchenguid/treehouse/releases
  ] ++ lib.optionals isLinux [
    # Grafana's CLI. macOS gets it from Homebrew core and Windows from this same
    # pin (GCX_GO_PACKAGE in setup/windows.sh; bump all three together). Not
    # nixpkgs' `gcx`: that one is several majors behind upstream.
    "github.com/grafana/gcx/cmd/gcx@v1.8.0" # https://github.com/grafana/gcx/releases
  ];
  # goPackages minus whatever the profile takes from somewhere else. Entries are
  # matched by module path, so the pinned @version can change without touching
  # profiles.nix.
  activeGoPackages = lib.filter
    (pkg: !(lib.elem (builtins.head (lib.splitString "@" pkg)) overlay.remove.goPackages))
    goPackages;
  # Secrets referenced by tooling that reads them from the environment --
  # currently the MCP servers in home/.config/mcp/mcp.json. Values never live
  # in this public repo: activation stubs each key into ~/.env (untracked),
  # and zsh sources that file so child processes inherit them. Add a key here
  # when a new config references one.
  #
  # No ATLASSIAN_* keys here on purpose: Jira and Confluence are reached through
  # the twg CLI (installed below), which holds its own OAuth credentials from
  # `twg login` rather than reading an API token from the environment.
  secretEnvVars = [
    "CONTEXT7_API_KEY"   # mcp.json: context7 headers
    "HA_TOKEN"           # read from the environment by a tool, not an MCP server
  ] ++ lib.optionals overlay.onePassword [
    # Read-only 1Password service account token for the agents vault, so agent
    # `op read` calls stop prompting. Personal profile only (the work profile
    # has no 1Password); every shell, and so every claude, inherits it from ~/.env.
    "OP_SERVICE_ACCOUNT_TOKEN"
  ];
  # The no-mistakes release binary, from the andrew-codes fork's GitHub releases
  # (never upstream kunchenguid's). Installed by setup/no-mistakes.sh, which
  # checks the archive against the release's checksums.txt. Bump this to
  # upgrade, and bump NO_MISTAKES_VERSION in setup/windows.sh with it.
  noMistakesVersion = "0.1.0"; # https://github.com/andrew-codes/no-mistakes/releases
  # Atlassian's Teamwork Graph CLI. Agents use this for every Jira and
  # Confluence operation instead of an Atlassian MCP server -- see the rule in
  # home/AGENTS.md. Atlassian ships no nixpkgs package, npm package, or Go
  # module for it, only a shell installer, so this is the one tool here that
  # comes from a downloaded script. Pinning an exact version is what makes that
  # acceptable: the installer resolves a versioned binary and verifies it
  # against Atlassian's published SHA256SUMS for that same version, so nothing
  # floating or unchecked is executed. Bump this to upgrade, and bump TWG_VERSION
  # in setup/windows.sh with it.
  twgVersion = "1.4.4"; # https://developer.atlassian.com/cloud/twg-cli/getting-started/installation/
in

{
  home.username = user;
  home.homeDirectory = homeDirectory;
  home.stateVersion = "24.11";
  home.packages = lib.filter (pkg: !(lib.elem (lib.getName pkg) overlay.remove.packages)) (with pkgs; [
    ripgrep   # fast search
    fd        # fast find
    eza       # modern ls; required by the oh-my-zsh `eza` plugin below, which
              # only defines aliases and silently leaves them all broken when
              # the binary is missing
    fzf       # fuzzy finder
    jq        # json on the command line
    lazygit
    neovim
    tree-sitter # CLI nvim-treesitter needs to build parsers (nvim's config lives in home/.config/nvim)
    yq
    uv
    shfmt
    shellcheck
    bash       # debug adapter for nvim's bash debugging needs bash 4 or 5; macOS ships 3.2
    dotnet-sdk_8 # OmniSharp (nvim, via mason) needs an SDK
    powershell # pwsh, which PowerShell Editor Services (nvim, via mason) runs on
    python3    # mason.nvim builds a venv per Python-based tool (sqlfmt, debugpy); distro pythons often lack venv
    kubeseal
    gh
    fluxcd     # flux CLI
    cloudflared # Cloudflare Tunnel CLI; the command only, no tunnel service
    kubectl
    terraform
    ansible
    volta      # node.js version management
    go         # on the profile PATH so ordinary processes (e.g. the no-mistakes
               # daemon's agents) can build and test Go; the pinned nixpkgs
               # ships a release newer than the go.mod of no-mistakes and treehouse
  ] ++ lib.optionals isLinux [
    # What macOS gets from Homebrew, taken from nixpkgs instead. Each has a
    # nixpkgs package for x86_64-linux; setup/windows-parity.md records why each
    # one is here rather than apt. `work` drops some by name (profiles.nix).
    unzip             # mason.nvim unpacks server archives with it; macOS ships /usr/bin/unzip
    tmux              # brew tmux
    weave-gitops      # brew weaveworks/tap/gitops; the binary is `gitops`
    telepresence2     # brew datawire/blackbird/telepresence
    codeql            # cask codeql on macOS
    nerd-fonts.hack   # cask font-hack-nerd-font; see fonts.fontconfig below
  ] ++ lib.optionals (isLinux && overlay.onePassword) [
    _1password-cli    # cask 1password-cli, the `op` CLI. Not the desktop app:
                      # see onePasswordDesktop in profiles.nix
  ]);
  home.sessionVariables.EDITOR = "nvim";
  home.sessionVariables.REPO_HOME = "${config.home.homeDirectory}/developer/repos";
  home.sessionVariables.VOLTA_HOME = "${config.home.homeDirectory}/.volta";
  # Dracula for eza, the "universal" EZA_COLORS from https://draculatheme.com/eza
  # (urrickhunt/Dracula-for-eza). That repo publishes no theme.yml, so the
  # variable is the only official mechanism even though eza 0.23 reads themes.
  # setup/windows.sh and home/.bashrc carry the page's Windows variant.
  home.sessionVariables.EZA_COLORS = lib.concatStringsSep ":" [
    "uu=36" "uR=31" "un=35" "gu=37" "da=2;34" "ur=34" "uw=95" "ux=36" "ue=36"
    "gr=34" "gw=35" "gx=36" "tr=34" "tw=35" "tx=36" "xx=95"
  ];
  # 1Password's desktop app is the SSH agent on a profile and platform that has
  # it. Without it the variable stays unset, so ssh falls back to whatever agent
  # the system has -- on Linux that is the one forwarded by the SSH client, which
  # sshd points SSH_AUTH_SOCK at for the session. Setting it here would shadow
  # that agent with a socket nothing serves.
  home.sessionVariables.SSH_AUTH_SOCK = lib.mkIf overlay.onePasswordDesktop
    "${config.home.homeDirectory}/.1password/agent.sock";
  # Lets fontconfig find the fonts installed with home.packages (Hack Nerd Font,
  # which starship and eza draw their glyphs from). macOS's own font system needs
  # nothing; the Homebrew cask is used there.
  fonts.fontconfig.enable = lib.mkIf isLinux true;
  home.sessionPath = [
    "${config.home.homeDirectory}/.local/bin" # custom bin/ commands (db, fa, ...) symlinked here
    "${config.home.homeDirectory}/.volta/bin"
    "${config.home.homeDirectory}/go/bin" # go install targets, and the no-mistakes binary
  ];

  programs.zsh = {
    enable = true;
    autosuggestion.enable = true;      # ghost text from history
    syntaxHighlighting.enable = true;  # commands turn green when valid

    # oh-my-zsh comes from the nixpkgs `oh-my-zsh` package (no curl|sh clone);
    # home-manager points $ZSH at the store path and sources oh-my-zsh.sh.
    # `theme` is left at its "" default on purpose: an empty ZSH_THEME loads no
    # oh-my-zsh prompt, so starship (below) stays in sole control of the prompt.
    # Autosuggestion and syntax highlighting stay on the native modules above --
    # not re-added here as omz plugins -- to avoid double-loading them.
    oh-my-zsh = {
      enable = true;
      # Kept intentionally conflict-free: the `git` plugin is deliberately
      # omitted because its `gco`/`glg` aliases would shadow the
      # ~/.local/bin scripts of the same name.
      plugins = profiles.without overlay.remove.zshPlugins [
        "sudo"
        "colored-man-pages"
        "pj"
        "docker"
        "yarn"
        "encode64"
        "eza"
        "fluxcd"
        "gh"
        "git-escape-magic"
      ];
    };

    initContent = ''
      # home.sessionPath is applied once per environment in ~/.zshenv, guarded
      # by __HM_SESS_VARS_SOURCED. A shell that inherits that guard but a PATH
      # missing these dirs never re-adds them. That is exactly what happens in
      # herdr panes: the persistent `herdr server` froze an environment with
      # the guard already set and ~/.local/bin absent, and every pane it forks
      # inherits it. Re-add the home bin dirs idempotently for each interactive
      # shell so custom commands (db, gco, ...) resolve everywhere.
      for _d in "$HOME/go/bin" "$HOME/.volta/bin" "$HOME/.local/bin"; do
        case ":$PATH:" in
          *":$_d:"*) ;;
          *) PATH="$_d:$PATH" ;;
        esac
      done
      export PATH
      unset _d

      bindkey '^f' autosuggest-accept

      # Completions for the custom bin/ commands are written as bash-style
      # `complete -F` scripts; bashcompinit lets zsh load them unchanged.
      autoload -U +X bashcompinit && bashcompinit
      for f in ~/.config/zsh/bin-completion/*(N); do
        source "$f"
      done

      # Secrets live in ~/.env (untracked; activation stubs the keys in).
      # `set -a` exports everything it defines, so child processes -- pi, its
      # MCP servers, etc. -- inherit them.
      if [[ -f ~/.env ]]; then
        set -a
        source ~/.env
        set +a
      fi

      # Say so, every shell, until each stubbed secret actually has a value.
      () {
        local var
        local -a missing
        for var in ${lib.concatStringsSep " " secretEnvVars}; do
          if [[ -z ''${(P)var} ]]; then
            missing+=($var)
          fi
        done
        if (( $#missing )); then
          print -u2 "⚠  Unset secrets in ~/.env: ''${(j:, :)missing}"
          print -u2 "   Set them there before using tooling that needs them."
        fi
      }
    '';
    shellAliases = {
      ".." = "cd ..";
      add = "git add .";
      m = "git switch main";
      co = "codex --full-auto";
      # Always-colored eza, the Dracula page's own alias. A separate name on
      # purpose: plain `eza` and the oh-my-zsh eza plugin's aliases (ls, ll, la,
      # lS, ...) keep eza's automatic color, which turns itself off in pipes.
      zl = "eza -lagX --icons --color=always";
      cc = "claude --dangerously-skip-permissions --remote-control";
    };
  };

  # No `settings` here on purpose: those would be rendered into a read-only
  # store file, and Windows has no way to evaluate them. The prompt config is a
  # tracked starship.toml symlinked below instead, so one file serves both
  # platforms and stays editable in place.
  programs.starship.enable = true;

  # Edit-in-place: the real file stays in my repo, ~/.config just points at it.
  home.file = {
    ".config/starship.toml".source =
      config.lib.file.mkOutOfStoreSymlink "${dotfiles}/home/.config/starship.toml";
    ".config/nvim".source =
      config.lib.file.mkOutOfStoreSymlink "${dotfiles}/home/.config/nvim";
    ".config/herdr".source =
      config.lib.file.mkOutOfStoreSymlink "${dotfiles}/home/.config/herdr";
    ".config/zsh/bin-completion".source =
      config.lib.file.mkOutOfStoreSymlink "${dotfiles}/home/bin-completion";
    # No ".claude/settings.json" entry here on purpose -- it is applied by
    # home.activation.syncClaudeSettings below, for the same reason
    # ~/.claude.json is: a third-party tool writes into it. `lavish-axi setup
    # hooks` / `tasks-axi setup hooks` add their SessionStart entries to
    # ~/.claude/settings.json, and writeFileSync follows symlinks, so while that
    # path was an out-of-store symlink every hook install landed in the tracked
    # repo file -- rewriting it with a machine-specific absolute path and
    # leaving the checkout permanently dirty.
    # Skills and subagents are linked one by one in the generated attrsets at the
    # end of this block, not as whole directories. (MCP servers can't be
    # symlinked into Claude's stateful ~/.claude.json; they are synced from the
    # same mcp.json by home.activation.syncClaudeMcp below.)
    # Dracula theme for Claude Code (needs >= 2.1.118); selected by "theme" in home/.config/.claude/settings.json.
    # Fetched at a pinned commit and linked file by file from the store, not
    # symlinked into a clone: ~/.claude/themes stays a real directory.
    # setup/windows.sh pins the same revision and hash. To bump: change rev,
    # then `nix store prefetch-file --json <raw url>` for the new hash.
    ".claude/themes/dracula.json".source = pkgs.fetchurl {
      url = "https://raw.githubusercontent.com/dracula/claude-code-cli/5e7044877a25296e7f4fc8ec9a4bd0ea5a8cafb8/Dracula.json";
      hash = "sha256-zBGGv7l07Tw4Ig0R02uw77Bv/lITceQxZ8OH3ot/BSE=";
    };

    # Dracula theme for pi, selected by "theme" in home/.pi/agent/settings.json.
    # Same approach as the Claude Code theme above: one pinned, hash-verified
    # file from the store, so ~/.pi/agent/themes stays a real directory.
    # setup/windows.sh pins the same revision and hash. To bump: change rev,
    # then `nix store prefetch-file --json <raw url>` for the new hash.
    ".pi/agent/themes/dracula.json".source = pkgs.fetchurl {
      url = "https://raw.githubusercontent.com/dracula/pi-coding-agent/4636a603d3c96395732a73ac84d1e7dee1368a55/dracula.json";
      hash = "sha256-ZChULW9N5ehy741rWjtQxyXzp7fwb9yAXIrYDOTvE3I=";
    };

    # Keep Pi's credential and runtime state local by linking only authored files.
    ".pi/agent/themes/rose-pine-moon.json".source =
      config.lib.file.mkOutOfStoreSymlink "${dotfiles}/home/.pi/agent/themes/rose-pine-moon.json";
    ".pi/agent/models.json".source =
      config.lib.file.mkOutOfStoreSymlink "${dotfiles}/home/.pi/agent/models.json";
    ".pi/agent/settings.json".source =
      config.lib.file.mkOutOfStoreSymlink "${dotfiles}/home/.pi/agent/settings.json";
    ".pi/agent/extensions/terminal-status-title.js".source =
      config.lib.file.mkOutOfStoreSymlink "${dotfiles}/home/.pi/agent/extensions/terminal-status-title.js";
    # Pi's own equivalent of what `<tool> setup hooks` installs for the other
    # harnesses. Pi is not one of the harnesses those commands support, and none
    # of the extensions in .pi/agent/settings.json can stand in for it, so this
    # one is ours; the file header records why.
    ".pi/agent/extensions/axi-ambient-context.js".source =
      config.lib.file.mkOutOfStoreSymlink "${dotfiles}/home/.pi/agent/extensions/axi-ambient-context.js";
    ".pi/agent/hook/hooks.yaml".source =
      config.lib.file.mkOutOfStoreSymlink "${dotfiles}/home/.pi/agent/hook/hooks.yaml";
    # Session-start actions shared by both harnesses: pi runs it from hooks.yaml,
    # Claude Code runs it from .claude/settings.json's SessionStart hook.
    ".pi/agent/hook/session-start.sh".source =
      config.lib.file.mkOutOfStoreSymlink "${dotfiles}/home/.pi/agent/hook/session-start.sh";

    ".claude/CLAUDE.md".source =
      config.lib.file.mkOutOfStoreSymlink "${dotfiles}/home/AGENTS.md";
    ".codex/AGENTS.md".source =
      config.lib.file.mkOutOfStoreSymlink "${dotfiles}/home/AGENTS.md";

    ".gitignore".source =
      config.lib.file.mkOutOfStoreSymlink "${dotfiles}/home/gitignore";

    # Shared git config (at ~/.gitconfig.shared on Linux, see gitconfigShared),
    # with the 1Password signing bits pulled in via its own
    # `[include] path = ~/.gitconfig.os`. Signing itself is on in the shared
    # file for every profile; only the signer program is per-profile, and a
    # profile without 1Password gets an empty file here (see the .gitconfig.os
    # note in home/.gitconfig.work). Its key always comes from the untracked
    # ~/.gitconfig.local.
    ${gitconfigShared}.source =
      config.lib.file.mkOutOfStoreSymlink "${dotfiles}/home/.gitconfig";
    ".gitconfig.os".source =
      config.lib.file.mkOutOfStoreSymlink "${dotfiles}/home/${gitconfigOs}";

    # macOS re-runs rebuild.sh (darwin-rebuild). Linux has no equivalent of that
    # command, so, as on Windows, re-running the setup script is the rebuild:
    # it is idempotent and also covers the steps no Nix module does.
    ".local/bin/devtools-rebuild".source =
      config.lib.file.mkOutOfStoreSymlink
        "${dotfiles}/${if isLinux then "setup/linux.sh" else "rebuild.sh"}";


    # MCP servers for pi-mcp-adapter (and anything else that reads the
    # standard ~/.config/mcp/mcp.json location). Secrets are referenced via
    # ${VAR}/bearerTokenEnv, never embedded, since this repo is public.
    ".config/mcp/mcp.json".source =
      config.lib.file.mkOutOfStoreSymlink "${dotfiles}/home/.config/mcp/mcp.json";

    # Personal host entries live in ~/.ssh/config.local (untracked, Included
    # from here) since this repo is public. OS-specific bits (the 1Password
    # IdentityAgent socket on macOS; on Windows 1Password serves the OpenSSH
    # named pipe instead; on Linux nothing, the forwarded agent is used) come via
    # ~/.ssh/config-os, same split as .gitconfig.os above, and a profile without
    # 1Password's desktop app gets an empty file.
    ".ssh/config".source =
      config.lib.file.mkOutOfStoreSymlink "${dotfiles}/home/.ssh/config";
    ".ssh/config-os".source =
      config.lib.file.mkOutOfStoreSymlink "${dotfiles}/home/.ssh/${sshConfigOs}";
  }
  # WezTerm and firstmate's notification hook are macOS-only here: neither is
  # installed on Linux (a headless VM, with no Notification Center).
  // lib.optionalAttrs isDarwin {
    ".config/wezterm".source =
      config.lib.file.mkOutOfStoreSymlink "${dotfiles}/home/.config/wezterm";
    # Notification hook for firstmate only; registered per project in the
    # firstmate checkout, never in the global settings. One file, so
    # ~/.claude/hooks stays a real directory.
    ".claude/hooks/fm-notify.sh".source =
      config.lib.file.mkOutOfStoreSymlink "${dotfiles}/home/.claude/hooks/fm-notify.sh";
  }
  # The key list 1Password's SSH agent offers. Only a profile and platform with
  # the desktop agent has one to read.
  // lib.optionalAttrs overlay.onePasswordDesktop {
    ".config/1Password/ssh/agent.toml".source =
      config.lib.file.mkOutOfStoreSymlink "${dotfiles}/home/.config/1Password/ssh/agent.toml";
  }
  # SSH_AUTH_SOCK points at ~/.1password/agent.sock, which 1Password never
  # creates. Link it to the real macOS socket; 1Password's docs suggest this
  # alias to avoid the space in the real path. It dangles while 1Password is
  # not running, which is fine.
  // lib.optionalAttrs (overlay.onePasswordDesktop && isDarwin) {
    ".1password/agent.sock".source =
      config.lib.file.mkOutOfStoreSymlink
        "${config.home.homeDirectory}/Library/Group Containers/2BUA8C4S2C.com.1password/t/agent.sock";
  }
  # Bash utility scripts, symlinked individually into ~/.local/bin (which already
  # holds other unmanaged entries) so home-manager only owns these specific names.
  // builtins.listToAttrs (map
    (name: {
      name = ".local/bin/${name}";
      value.source = config.lib.file.mkOutOfStoreSymlink "${dotfiles}/home/bin/${name}";
    })
    # A profile can leave scripts out (k8s needs the personal 1Password vault).
    (profiles.without overlay.remove.bin (builtins.attrNames (builtins.readDir ./home/bin))))
  # Hand-written skills (skills/<name>/), linked one by one into every harness.
  # The parent directories are left real on purpose: `npx skills`, `twg skills
  # install` and pi packages write third-party skills into them, and through a
  # whole-directory symlink every such write would land in this tracked, public
  # checkout. Those third-party skills are installed by
  # setup/third-party-skills.sh from third-party-skills.txt instead. A skill
  # added to the repo needs a rebuild to be linked, like a new home/bin script.
  # Subagents are not linked at all; see home.activation.installSubagents.
  // builtins.listToAttrs (lib.concatMap
    (name: map
      (dir: {
        name = "${dir}/${name}";
        value.source = config.lib.file.mkOutOfStoreSymlink "${dotfiles}/skills/${name}";
      })
      # ~/.agents/skills is what pi and Codex read; Claude Code reads its own.
      [ ".agents/skills" ".claude/skills" ])
    (builtins.attrNames (lib.filterAttrs (_: type: type == "directory") (builtins.readDir ./skills))));


  # Global npm CLIs (pi.dev's coding agent, plus the AXI tools its
  # session-start hook invokes): none have a nixpkgs package, and their docs
  # recommend npm with --ignore-scripts (skip install-time lifecycle
  # scripts, a common supply-chain vector) over ad-hoc alternatives.
  # Installed through Volta's npm shim, which pins each to the Node version
  # active at install time -- they keep working even after
  # `volta install node@X` changes the default later. Provisions Node via
  # Volta first if it isn't there yet (defaults to latest LTS), so a fresh
  # machine gets everything working in a single rebuild pass. Each entry in
  # globalNpmPackages above is a semver range; npm itself checks whether the
  # installed version already satisfies it and no-ops if so, so bumping the
  # range is the only thing needed to upgrade.
  home.activation.installGlobalNpmPackages = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    # Run in a subshell so the PATH/VOLTA_HOME exports below stay contained and
    # do not leak into later activation steps (all steps share one shell).
    (
      VOLTA="${pkgs.volta}/bin/volta"
      VOLTA_NPM="${config.home.homeDirectory}/.volta/bin/npm"

      # Volta writes a shim per installed binary into ~/.volta/bin, then checks
      # that the new command actually resolves, printing "cannot find command
      # <x>. Please ensure that ~/.volta/bin is available on your PATH" when it
      # doesn't. home.sessionPath puts that directory on PATH for interactive
      # shells, but activation scripts don't get sessionPath or
      # sessionVariables, so during a rebuild the check always fails and every
      # freshly shimmed tool prints the note. The installs themselves succeed;
      # the note is only about this script's PATH. Set both so it stays quiet
      # and so Volta uses the same VOLTA_HOME the shells do.
      export VOLTA_HOME="${config.home.homeDirectory}/.volta"
      export PATH="$VOLTA_HOME/bin:$PATH"

      if [ ! -x "$VOLTA_NPM" ]; then
        $DRY_RUN_CMD "$VOLTA" install node || true
      fi

      if [ -x "$VOLTA_NPM" ]; then
        ${lib.concatMapStringsSep "\n        " (pkg: ''
          $DRY_RUN_CMD "$VOLTA_NPM" install -g --ignore-scripts "${pkg}" || true'') globalNpmPackages}
      fi
    )
  '';

  # Linux has no Xcode, so the /usr/bin ordering described in the script does not
  # apply there: /usr/bin is not added (a stock Ubuntu has no C compiler anyway),
  # and cgo is switched off so the build is the pure-Go one. Both pinned modules
  # were built with CGO_ENABLED=0 for linux/amd64 to confirm they need no C
  # toolchain; a future one that does will fail here with Go's own message.
  home.activation.installGoPackages = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    # `go install` shells out to git to resolve VCS versions for modules
    # (e.g. pinned @<tag> refs), and to clang (via cgo) for deps that need a
    # C compiler. Activation scripts don't inherit the interactive shell's
    # PATH, so without this both are invisible and the install fails with
    # "exec: \"git\": executable file not found in $PATH" or the same for
    # clang. /usr/bin carries Xcode Command Line Tools' clang; no need to
    # pull in a separate Nix toolchain for it.
    #
    # Run in a subshell so these exports stay contained. All activation steps
    # share one shell, and prepending /usr/bin here would otherwise leak into
    # later steps -- notably home-manager's own linkGeneration, whose
    # `readlink -e` would then resolve to BSD /usr/bin/readlink (no -e flag)
    # and fail, aborting the entire switch under `set -e`.
    (
      export GOBIN="${config.home.homeDirectory}/go/bin"
      export PATH="${pkgs.git}/bin:${lib.optionalString isDarwin "/usr/bin:"}$PATH"${lib.optionalString isLinux "\n      export CGO_ENABLED=0"}
      ${lib.concatMapStringsSep "\n      " (pkg: ''
        $DRY_RUN_CMD ${pkgs.go}/bin/go install "${pkg}" || true'') activeGoPackages}
    )
  '';

  # no-mistakes, from the andrew-codes fork's release assets, on every profile.
  # Not a `go install`: the fork's go.mod still declares upstream's module path,
  # so Go cannot install it by path, and a release binary reports a real
  # version where a source build would not. The work is in
  # setup/no-mistakes.sh, shared with setup/windows.sh and read through
  # ~/.dotfiles, so editing it needs no rebuild. Lands in ~/go/bin, already on
  # PATH. A failure warns and the switch carries on.
  home.activation.installNoMistakes = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    (
      export PATH="${pkgs.curl}/bin:${pkgs.coreutils}/bin:${pkgs.gnugrep}/bin:${pkgs.gawk}/bin:/usr/bin:/bin"
      $DRY_RUN_CMD ${pkgs.bash}/bin/bash "${dotfiles}/setup/no-mistakes.sh" \
        --version "${noMistakesVersion}" \
        --bindir "${config.home.homeDirectory}/go/bin" \
        || echo "==> WARNING: installNoMistakes finished with warnings (see above); the rest of the switch is unaffected." >&2
    )
  '';

  # The work profile's firstmate, from the andrew-codes fork (`forkTools` in
  # profiles.nix; the personal profile has no such step at all, so its
  # evaluation is unchanged). Runs here, in activation, with the other
  # developer tools -- not at evaluation time: cloning needs the network, which
  # a pure evaluation never has. The work is in setup/fork-tools.sh, shared with
  # setup/windows.sh; it is read through ~/.dotfiles, not copied into the
  # store, so editing it needs no rebuild.
  #
  # It keeps ~/developer/firstmate (which home/bin/firstmate launches in)
  # fast-forwarded to the fork's `main` and refuses to touch a checkout with
  # local work. A refusal warns and the switch carries on: nothing here may
  # fail a rebuild.
  home.activation.installForkTools = lib.mkIf overlay.forkTools
    (lib.hm.dag.entryAfter [ "writeBoundary" ] ''
      # Subshell so the PATH below stays contained.
      (
        export PATH="${pkgs.git}/bin:${pkgs.coreutils}/bin:/usr/bin:/bin"
        $DRY_RUN_CMD ${pkgs.bash}/bin/bash "${dotfiles}/setup/fork-tools.sh" \
          --firstmate-dir "${config.home.homeDirectory}/developer/firstmate" \
          || echo "==> WARNING: installForkTools finished with warnings (see above); the rest of the switch is unaffected." >&2
      )
    '');

  # Install the twg CLI (see twgVersion above for why this is a script and not
  # a package). Lands in ~/.local/bin, which home.sessionPath already exports.
  home.activation.installTwg = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    (
      TWG="${config.home.homeDirectory}/.local/bin/twg"

      # Activation scripts inherit none of the interactive shell's PATH, so the
      # installer's own dependencies have to be handed to it explicitly: curl to
      # download, coreutils for sha256sum/mktemp/uname, /usr/bin for awk and
      # sed. ~/.local/bin goes first for a second reason -- when the installer
      # finds its install dir absent from PATH it appends an `export PATH=...`
      # line to the detected shell profile, and ~/.zshrc here is a read-only
      # symlink into the nix store. Having it already on PATH takes that branch
      # out of play entirely. Subshell so none of this leaks into later
      # activation steps, which share one shell.
      export PATH="${config.home.homeDirectory}/.local/bin:${pkgs.curl}/bin:${pkgs.coreutils}/bin:/usr/bin:/bin"

      # Idempotent by version rather than by presence: re-running the installer
      # works, but re-downloads a 70MB binary every time, and rebuilds are
      # frequent. `twg -v` prints a bare version and works before login.
      INSTALLED=""
      if [ -x "$TWG" ]; then
        INSTALLED="$("$TWG" -v 2>/dev/null | ${pkgs.coreutils}/bin/head -n1)"
      fi

      case "$INSTALLED" in
        *"${twgVersion}"*)
          : # already on the pinned version
          ;;
        *)
          echo "==> Installing twg ${twgVersion}"
          # Flags:
          #   --skip-login  login is an interactive browser OAuth flow; it must
          #     not run inside a rebuild. Run `twg login` once by hand; the
          #     credentials then persist across every later rebuild.
          #   --skip-skills the skills are installed by installTwgSkills instead,
          #     on every rebuild and not only on a fresh install, so a machine
          #     that is already on the pinned version gets them too.
          #   --yes         records terms consent. Load-bearing: the installer
          #     runs `twg setup finalize` after downloading, and if finalize
          #     fails the installer ROLLS BACK and deletes the binary. Without
          #     consent finalize tries to prompt, fails with no controlling
          #     terminal, and nothing is left installed. The installer only
          #     forwards consent to finalize when --yes, --skip-login and
          #     --skip-skills are all given, so all three must stay together.
          ${pkgs.curl}/bin/curl -fsSL --retry 2 \
              https://teamwork-graph.atlassian.com/cli/install \
            | ${pkgs.bash}/bin/bash -s -- \
                --version "${twgVersion}" --yes --skip-login --skip-skills \
            || true
          ;;
      esac

      # Verify against the binary, and record terms consent non-interactively
      # so nothing prompts on any later run. Re-running --agree is a no-op.
      INSTALLED=""
      if [ -x "$TWG" ]; then
        INSTALLED="$("$TWG" -v 2>/dev/null | ${pkgs.coreutils}/bin/head -n1)"
      fi

      case "$INSTALLED" in
        *"${twgVersion}"*)
          "$TWG" consent --agree >/dev/null 2>&1 || true
          ;;
        *)
          # Never fail the switch over this: a network blip or an Atlassian
          # outage must not block an otherwise good rebuild.
          echo "==> WARNING: twg ${twgVersion} is not installed; Atlassian tooling will be unavailable." >&2
          ;;
      esac
    )
  '';

  # Everything below that writes into ~/.agents/skills, ~/.claude/skills or the
  # subagent directories runs after linkGeneration, not just after writeBoundary.
  # Until the links are in place, a machine switching over from the old layout
  # still has those paths as symlinks into this repo checkout, and a write now
  # would land in tracked files.

  # The twg-* skills ship inside the binary, so they follow the pinned twg
  # version and need no entry in third-party-skills.txt. They land in the real
  # ~/.agents/skills and ~/.claude/skills, not in this repo.
  home.activation.installTwgSkills = lib.hm.dag.entryAfter [ "linkGeneration" "installTwg" ] ''
    TWG="${config.home.homeDirectory}/.local/bin/twg"
    if [ -x "$TWG" ]; then
      $DRY_RUN_CMD "$TWG" skills install --yes --agent claude >/dev/null 2>&1 \
        || echo "==> WARNING: twg skills install failed; the twg-* skills may be missing or stale." >&2
    fi
  '';

  # Each harness's subagent files, generated from the tool-neutral
  # subagents/<name>.md plus subagents/layers/<tool>.yaml: Claude Code and pi
  # take markdown with different model and tool names, Codex takes TOML. See
  # setup/subagents.sh; it only ever rewrites files it generated, and leaves a
  # same-named file of someone else's untouched. Shared with setup/windows.sh and
  # read through ~/.dotfiles, so editing the script or a layer needs no rebuild
  # beyond the one that runs it.
  home.activation.installSubagents = lib.hm.dag.entryAfter [ "linkGeneration" ] ''
    (
      export PATH="${pkgs.coreutils}/bin:${pkgs.gawk}/bin:${pkgs.gnugrep}/bin:${pkgs.gnused}/bin:${pkgs.yq-go}/bin:/usr/bin:/bin"
      $DRY_RUN_CMD ${pkgs.bash}/bin/bash "${dotfiles}/setup/subagents.sh" \
        --source "${dotfiles}/subagents" \
        --home "${config.home.homeDirectory}" \
        || echo "==> WARNING: installSubagents finished with warnings (see above); the rest of the switch is unaffected." >&2
    )
  '';

  # Third-party skills (third-party-skills.txt) at their pinned refs, into the
  # real ~/.agents/skills. The work is in setup/third-party-skills.sh, shared with
  # setup/windows.sh and read through ~/.dotfiles, so editing it or the manifest
  # needs no rebuild beyond the one that runs it. It needs npx, which Volta
  # provides, so it runs after installGlobalNpmPackages has provisioned Node. A
  # failure warns and the switch carries on.
  home.activation.installThirdPartySkills = lib.hm.dag.entryAfter [ "linkGeneration" "installGlobalNpmPackages" ] ''
    (
      export VOLTA_HOME="${config.home.homeDirectory}/.volta"
      export PATH="${config.home.homeDirectory}/.volta/bin:${pkgs.git}/bin:${pkgs.coreutils}/bin:${pkgs.gnugrep}/bin:${pkgs.gawk}/bin:/usr/bin:/bin"
      $DRY_RUN_CMD ${pkgs.bash}/bin/bash "${dotfiles}/setup/third-party-skills.sh" \
        --manifest "${dotfiles}/third-party-skills.txt" \
        || echo "==> WARNING: installThirdPartySkills finished with warnings (see above); the rest of the switch is unaffected." >&2
    )
  '';

  # Dia's skill format is plain text with no YAML frontmatter and no external
  # file references, unlike this repo's Claude/pi skills. Flatten the tracked
  # write-blog-post skill (skills/write-blog-post, itself
  # symlinked into ~/.agents/skills above) into one self-contained text file:
  # strip SKILL.md's frontmatter, then append every file under references/ so
  # nothing there needs a second read. Generated into
  # ~/.local/state rather than the repo checkout, since it's a derived
  # artifact and must never dirty the tracked, public checkout. Ordered after
  # writeBoundary like installTwg: the source is a static tracked file, so no
  # other activation step needs to run first. macOS only: Dia is not installed
  # on Linux.
  home.activation.buildDiaSkills = lib.mkIf isDarwin (lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    SKILL_DIR="${dotfiles}/skills/write-blog-post"
    GENERATED_DIR="${config.home.homeDirectory}/.local/state/devtools/generated/dia-skills"
    GENERATED="$GENERATED_DIR/write-blog-post.txt"
    DIA_SKILLS_DIR="${config.home.homeDirectory}/.config/dia/skills"
    DIA_LINK="$DIA_SKILLS_DIR/write-blog-post.txt"
    AWK="${pkgs.gawk}/bin/awk"

    if [ -f "$SKILL_DIR/SKILL.md" ]; then
      $DRY_RUN_CMD ${pkgs.coreutils}/bin/mkdir -p "$GENERATED_DIR"

      TMP="$(${pkgs.coreutils}/bin/mktemp)"

      # Drop the `---`-delimited frontmatter header: print everything after the
      # second `---` line.
      "$AWK" '
        /^---$/ { delim++; next }
        delim >= 2 { print }
      ' "$SKILL_DIR/SKILL.md" > "$TMP"

      if [ -d "$SKILL_DIR/references" ]; then
        while IFS= read -r -d $'\0' ref; do
          {
            echo ""
            echo "## Appendix: $(${pkgs.coreutils}/bin/basename "$ref")"
            echo ""
            ${pkgs.coreutils}/bin/cat "$ref"
          } >> "$TMP"
        done < <(${pkgs.findutils}/bin/find "$SKILL_DIR/references" -type f -print0 | LC_ALL=C ${pkgs.coreutils}/bin/sort -z)
      fi

      $DRY_RUN_CMD ${pkgs.coreutils}/bin/mv "$TMP" "$GENERATED"

      $DRY_RUN_CMD ${pkgs.coreutils}/bin/mkdir -p "$DIA_SKILLS_DIR"

      # Belt and braces: a previous run, or something else entirely, may have
      # left a stale symlink or a plain file at this path.
      if [ -e "$DIA_LINK" ] || [ -L "$DIA_LINK" ]; then
        $DRY_RUN_CMD ${pkgs.coreutils}/bin/rm -f "$DIA_LINK"
      fi
      $DRY_RUN_CMD ${pkgs.coreutils}/bin/ln -sf "$GENERATED" "$DIA_LINK"
    else
      echo "==> buildDiaSkills: $SKILL_DIR/SKILL.md not found; skipping." >&2
    fi
  '');

  # Stub every secretEnvVars key into ~/.env without touching values that are
  # already set, so adding a key to that list later tops up an existing file
  # rather than needing a hand edit. The file itself is never tracked.
  home.activation.ensureEnvFile = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    ENV_FILE="${config.home.homeDirectory}/.env"
    GREP="${pkgs.gnugrep}/bin/grep"
    TEE="${pkgs.coreutils}/bin/tee"

    if [ ! -e "$ENV_FILE" ]; then
      $DRY_RUN_CMD ${pkgs.coreutils}/bin/install -m 600 /dev/null "$ENV_FILE"
      $DRY_RUN_CMD "$TEE" -a "$ENV_FILE" >/dev/null <<< $'# Secrets sourced by zsh on startup. Never commit this file.\n# Quote values containing spaces or shell metacharacters.\n'
    fi

    ${lib.concatMapStringsSep "\n    " (var: ''
      if ! "$GREP" -q '^${var}=' "$ENV_FILE"; then
        $DRY_RUN_CMD "$TEE" -a "$ENV_FILE" >/dev/null <<< '${var}='
        echo "==> Stubbed ${var} in ~/.env -- set its value."
      fi'') secretEnvVars}
  '';

  # ~/.gitconfig on Linux: this machine's own file, untracked, where
  # `git config --global` and `gh auth login` write. It only has to include the
  # tracked settings; anything else in it is left alone. git applies it top to
  # bottom, so what a tool writes below the include wins over the tracked value.
  #
  # After linkGeneration, which removes the ~/.gitconfig link an older
  # generation left. A link that is still there is not home-manager's, and is
  # removed because git would write the include through it.
  # tests/gitconfig.test.sh runs this step and a gh sign-in in a scratch home.
  home.activation.ensureGitconfig = lib.mkIf isLinux (lib.hm.dag.entryAfter [ "linkGeneration" ] ''
    GITCONFIG="${config.home.homeDirectory}/.gitconfig"
    GIT="${pkgs.git}/bin/git"

    if [ -L "$GITCONFIG" ]; then
      $DRY_RUN_CMD ${pkgs.coreutils}/bin/rm -f "$GITCONFIG"
    fi

    if ! "$GIT" config --file "$GITCONFIG" --fixed-value --get-all include.path \
      "~/${gitconfigShared}" >/dev/null; then
      $DRY_RUN_CMD "$GIT" config --file "$GITCONFIG" --add include.path "~/${gitconfigShared}"
    fi
  '');

  # Keep Claude Code's MCP servers in sync with the shared mcp.json that pi uses
  # (home/.config/mcp/mcp.json, symlinked to ~/.config/mcp/mcp.json). Claude
  # reads user-scope MCP servers from ~/.claude.json, which also holds auth,
  # history, and per-project state, so it can't be symlinked wholesale. Instead
  # merge the shared servers into its .mcpServers key with jq, leaving every
  # other field -- and any Claude-only servers -- untouched. Same ${VAR}
  # substitution syntax mcp.json already uses is expanded by Claude at runtime.
  # Idempotent: re-running only re-applies the same merge.
  home.activation.syncClaudeMcp = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    CLAUDE_JSON="${config.home.homeDirectory}/.claude.json"
    MCP_SRC="${config.home.homeDirectory}/.config/mcp/mcp.json"
    JQ="${pkgs.jq}/bin/jq"

    if [ -f "$CLAUDE_JSON" ] && [ -f "$MCP_SRC" ]; then
      TMP="$(${pkgs.coreutils}/bin/mktemp)"
      if "$JQ" --slurpfile mcp "$MCP_SRC" \
        '.mcpServers = ((.mcpServers // {}) + $mcp[0].mcpServers)' \
        "$CLAUDE_JSON" > "$TMP"; then
        $DRY_RUN_CMD ${pkgs.coreutils}/bin/mv "$TMP" "$CLAUDE_JSON"
      else
        ${pkgs.coreutils}/bin/rm -f "$TMP"
        echo "==> syncClaudeMcp: jq merge failed; left ~/.claude.json unchanged." >&2
      fi
    fi
  '';

  # Apply this repo's Claude Code settings to ~/.claude/settings.json.
  #
  # This is a copy-and-merge rather than the symlink every other authored file
  # here gets, because ~/.claude/settings.json is not exclusively ours: the
  # `<tool> setup hooks` commands run by installAxiAgentHooks below write their
  # SessionStart entries into it, and their writes follow symlinks. Pointing the
  # path at the repo therefore let a third-party installer rewrite a tracked,
  # public file with a machine-specific absolute path -- the same reason
  # ~/.claude.json is merged rather than linked, and the same reason the twg
  # installer above is invoked with --skip-skills.
  #
  # The tradeoff is that editing home/.config/.claude/settings.json no longer
  # takes effect without a rebuild, unlike the symlinked configs.
  #
  # `$live * $repo` deep-merges with this repo winning, so settings Claude Code
  # writes itself survive. hooks.SessionStart is an array, so the merge replaces
  # it outright and drops the axi entries -- installAxiAgentHooks runs straight
  # after and re-adds them, which is also what keeps a stale hook path repaired
  # after an npm reinstall moves the binaries.
  #
  # Ordered after linkGeneration, not the usual writeBoundary, because this path
  # was a home.file entry until the change above dropped it. On the first switch
  # after that, linkGeneration's orphan cleanup visits ~/.claude/settings.json
  # looking for the previous generation's symlink. Running first would leave it
  # a regular file by then, which the cleanup refuses to delete but reports as
  # "does not link into a Home Manager generation. Skipping delete." Writing
  # after the cleanup keeps that warning off an otherwise clean switch.
  home.activation.syncClaudeSettings = lib.hm.dag.entryAfter [ "linkGeneration" ] ''
    CLAUDE_SETTINGS="${config.home.homeDirectory}/.claude/settings.json"
    SETTINGS_SRC="${dotfiles}/home/.config/.claude/settings.json"
    JQ="${pkgs.jq}/bin/jq"

    if [ -f "$SETTINGS_SRC" ]; then
      $DRY_RUN_CMD ${pkgs.coreutils}/bin/mkdir -p "${config.home.homeDirectory}/.claude"

      # Belt and braces for the generation that drops the old home.file entry:
      # if anything ever leaves a symlink here again, remove it rather than
      # writing through it into the repo.
      if [ -L "$CLAUDE_SETTINGS" ]; then
        $DRY_RUN_CMD ${pkgs.coreutils}/bin/rm -f "$CLAUDE_SETTINGS"
      fi

      # A missing current file merges against an empty object, so a fresh
      # machine and a re-run take the same path. /dev/null can't stand in for
      # it: `jq -s` would slurp a one-element array and shift the operands.
      TMP="$(${pkgs.coreutils}/bin/mktemp)"
      EMPTY="$(${pkgs.coreutils}/bin/mktemp)"
      echo '{}' > "$EMPTY"
      CURRENT="$EMPTY"
      if [ -f "$CLAUDE_SETTINGS" ]; then
        CURRENT="$CLAUDE_SETTINGS"
      fi

      if "$JQ" -s '.[0] * .[1]' "$CURRENT" "$SETTINGS_SRC" > "$TMP"; then
        $DRY_RUN_CMD ${pkgs.coreutils}/bin/mv "$TMP" "$CLAUDE_SETTINGS"
      else
        ${pkgs.coreutils}/bin/rm -f "$TMP"
        echo "==> syncClaudeSettings: jq merge failed; left ~/.claude/settings.json unchanged." >&2
      fi
      ${pkgs.coreutils}/bin/rm -f "$EMPTY"
    fi
  '';

  # Dracula theme for lazygit, merged into lazygit's own config.yml rather than
  # linked or overwritten: lazygit's config dir is per-platform (on macOS
  # ~/Library/Application Support/lazygit, on Linux ~/.config/lazygit, or
  # $XDG_CONFIG_HOME/lazygit when set), so ask lazygit itself with `-cd` --
  # nothing here assumes either -- and the user keeps whatever other keys they
  # have there. `*` deep-merges with the repo winning; arrays are replaced, so
  # the theme colours are exactly the published ones.
  # Source: https://github.com/dracula/lazygit at f60ffa9e53d011739d86f0dcb681efacf3bc3cfb
  # (home/.config/lazygit/dracula.yml, verbatim). Keep setup/windows.sh in step.
  home.activation.syncLazygitTheme = lib.hm.dag.entryAfter [ "linkGeneration" ] ''
    THEME_SRC="${dotfiles}/home/.config/lazygit/dracula.yml"
    YQ="${pkgs.yq-go}/bin/yq"

    if [ -f "$THEME_SRC" ]; then
      LAZYGIT_DIR="$(${pkgs.lazygit}/bin/lazygit -cd)"
      LAZYGIT_CONFIG="$LAZYGIT_DIR/config.yml"
      $DRY_RUN_CMD ${pkgs.coreutils}/bin/mkdir -p "$LAZYGIT_DIR"

      # Never write through a symlink into the repo (see AGENTS.md).
      if [ -L "$LAZYGIT_CONFIG" ]; then
        $DRY_RUN_CMD ${pkgs.coreutils}/bin/rm -f "$LAZYGIT_CONFIG"
      fi

      TMP="$(${pkgs.coreutils}/bin/mktemp)"
      EMPTY="$(${pkgs.coreutils}/bin/mktemp)"
      CURRENT="$EMPTY"
      if [ -f "$LAZYGIT_CONFIG" ]; then
        CURRENT="$LAZYGIT_CONFIG"
      fi

      if "$YQ" eval-all '. as $i ireduce ({}; . * $i)' "$CURRENT" "$THEME_SRC" > "$TMP"; then
        $DRY_RUN_CMD ${pkgs.coreutils}/bin/mv "$TMP" "$LAZYGIT_CONFIG"
      else
        ${pkgs.coreutils}/bin/rm -f "$TMP"
        echo "==> syncLazygitTheme: yq merge failed; left lazygit config.yml unchanged." >&2
      fi
      ${pkgs.coreutils}/bin/rm -f "$EMPTY"
    fi
  '';

  # Install the AXI SessionStart hooks for every harness the tools themselves
  # support: Claude Code (~/.claude/settings.json), Codex (~/.codex/hooks.json
  # plus the [features] hooks flag in ~/.codex/config.toml), OpenCode, and
  # GitHub Copilot CLI. Letting each tool own its own wiring keeps this repo out
  # of the business of hand-writing four harnesses' hook formats, and each
  # command is idempotent and repairs a stale binary path, so running it on
  # every rebuild is a no-op once everything is in place.
  #
  # Ordered after the npm installs (the binaries have to exist) and after
  # syncClaudeSettings, whose merge drops the SessionStart entries these
  # commands then put back.
  #
  # Pi gets the same context from home/.pi/agent/extensions/axi-ambient-context.js
  # instead; none of these tools support it as a hook target.
  home.activation.installAxiAgentHooks =
    lib.hm.dag.entryAfter [ "installGlobalNpmPackages" "syncClaudeSettings" ] ''
      # Subshell so the exports stay contained; all activation steps share one
      # shell. Volta's own shims need VOLTA_HOME, and the tools resolve the hook
      # command they write by looking themselves up on PATH.
      (
        export VOLTA_HOME="${config.home.homeDirectory}/.volta"
        export PATH="$VOLTA_HOME/bin:$PATH"

        # Skipped rather than fatal when a binary is missing, and never fatal on
        # failure: an optional context integration must not fail the switch.
        for tool in ${lib.concatStringsSep " " axiAmbientContextTools}; do
          if [ -x "$VOLTA_HOME/bin/$tool" ]; then
            $DRY_RUN_CMD "$VOLTA_HOME/bin/$tool" setup hooks >/dev/null \
              || echo "==> WARNING: \`$tool setup hooks\` failed; agents start without its ambient context." >&2
          fi
        done
      )
    '';
}
