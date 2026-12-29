self:
{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.programs.lan-party;
  games = lib.attrVals cfg.games (import ./games.nix);
in
{
  options.programs.lan-party = {
    enable = lib.mkEnableOption "the LAN party game launcher";
    openFirewall = lib.mkEnableOption "the LAN ports of the selected games";
    games = lib.mkOption {
      type = lib.types.listOf (lib.types.enum (lib.attrNames (import ./games.nix)));
      default = lib.attrNames (import ./games.nix);
      defaultText = lib.literalMD "all games";
      description = "Games whose ports are opened.";
    };
  };

  config = lib.mkIf cfg.enable {
    environment.systemPackages = [ self.packages.${pkgs.stdenv.hostPlatform.system}.default ];
    networking.firewall = lib.mkIf cfg.openFirewall {
      allowedTCPPorts = lib.concatMap (game: game.ports.tcp) games;
      allowedUDPPorts = lib.concatMap (game: game.ports.udp) games;
    };
  };
}
