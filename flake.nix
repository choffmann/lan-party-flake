{
  description = "LAN party games on Linux through Proton";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

  outputs =
    { self, nixpkgs }:
    let
      system = "x86_64-linux";
      inherit (nixpkgs) lib;
      pkgs = import nixpkgs {
        inherit system;
        config.allowUnfreePredicate =
          pkg:
          builtins.elem (lib.getName pkg) [
            "quake3-pointrelease"
            "steam"
            "steam-unwrapped"
          ];
      };
      games = lib.recursiveUpdate (import ./games.nix) { quake3.overlay = ioquake3; };

      # The Windows build runs through Proton like every other game and thus finds the host's GPU driver.
      ioquake3 = pkgs.runCommand "ioquake3-windows" { nativeBuildInputs = [ pkgs.unzip ]; } ''
        unzip -q ${
          pkgs.fetchurl {
            urls = [
              "https://files.ioquake3.org/Windows.zip"
              "https://web.archive.org/web/20250709002419id_/https://files.ioquake3.org/Windows.zip"
            ];
            hash = "sha256-8awag3JMaK5nZkGbhODpFom6OxAUmGr4D89hlBAYKWA=";
          }
        }
        mv ioquake3 $out
        chmod -R u+w $out
        cp ${pkgs.quake3pointrelease}/baseq3/*.pk3 $out/baseq3/
      '';

      # The "latest" link next to it can serve an archive that does not match its checksum.
      steamRuntime = pkgs.fetchurl {
        url = "https://repo.steampowered.com/steamrt4/images/4.0.20261110.268882/SteamLinuxRuntime_4.tar.xz";
        hash = "sha256-RKwaiTqrbYtgLgjzboV8GqriaKeEJzFoOwnbg9xifyQ=";
      };

      launcher = pkgs.writeShellApplication {
        name = "lan-party";
        # fusermount3 has to come from the host, because it needs setuid.
        runtimeInputs = with pkgs; [
          coreutils
          diffutils
          findutils
          fuse-overlayfs
          gawk
          gnugrep
          gnused
          gnutar
          iproute2
          jq
          util-linux
          xz
        ];
        runtimeEnv = {
          LAN_PARTY_GAMES = pkgs.writeText "games.json" (builtins.toJSON games);
          LAN_PARTY_PROTON = pkgs.proton-ge-bin.steamcompattool;
          LAN_PARTY_RUNTIME = steamRuntime;
          LAN_PARTY_UMU_NIXOS = lib.getExe pkgs.umu-launcher;
          LAN_PARTY_UMU_HOST = lib.getExe pkgs.umu-launcher-unwrapped;
        };
        excludeShellChecks = [ "SC1111" ];
        text = builtins.readFile ./lan-party.sh;
      };

      serverGames = lib.filterAttrs (_: game: game ? server) games;

      desktopItems =
        lib.mapAttrsToList (
          id: game:
          pkgs.makeDesktopItem {
            name = "lan-party-${id}";
            desktopName = game.name;
            exec = "lan-party run ${id}";
            icon = "applications-games";
            categories = [ "Game" ];
          }
        ) games
        ++ lib.mapAttrsToList (
          id: game:
          pkgs.makeDesktopItem {
            name = "lan-party-${id}-server";
            desktopName = "${game.name} (Server)";
            exec = "lan-party server ${id}";
            icon = "applications-games";
            categories = [ "Game" ];
          }
        ) serverGames;

      package = pkgs.symlinkJoin {
        name = "lan-party";
        paths = [ launcher ] ++ desktopItems;
        meta.mainProgram = "lan-party";
      };

      app = name: arguments: {
        type = "app";
        meta.description = name;
        program = toString (
          pkgs.writeShellScript "lan-party-app" ''exec ${lib.getExe launcher} ${arguments} "$@"''
        );
      };
    in
    {
      packages.${system}.default = package;

      apps.${system} = {
        default = app "LAN party launcher" "";
        setup = app "Choose the game folder" "setup";
        list = app "Show the startable games" "list";
        doctor = app "Check the system" "doctor";
      }
      // lib.mapAttrs (id: game: app game.name "run ${id}") games
      // lib.mapAttrs' (
        id: game: lib.nameValuePair "${id}-server" (app "${game.name} server" "server ${id}")
      ) serverGames;

      nixosModules.default = import ./module.nix self;

      checks.${system} = {
        inherit package;

        launcher =
          pkgs.runCommand "lan-party-tests"
            {
              nativeBuildInputs = with pkgs; [
                bats
                jq
                util-linux
                xz
              ];
            }
            ''
              cp -r ${./lan-party.sh} lan-party.sh
              cp -r ${./tests} tests
              bats tests
              touch $out
            '';

        firewall =
          let
            inherit (nixos.config.networking) firewall;
            nixos = lib.nixosSystem {
              modules = [
                self.nixosModules.default
                {
                  nixpkgs.hostPlatform = system;
                  system.stateVersion = "26.05";
                  programs.lan-party.enable = true;
                  programs.lan-party.openFirewall = true;
                }
              ];
            };
          in
          assert lib.elem 27960 firewall.allowedUDPPorts;
          assert lib.elem 6112 firewall.allowedTCPPorts;
          pkgs.emptyFile;
      };

      formatter.${system} = pkgs.nixfmt-tree;
    };
}
