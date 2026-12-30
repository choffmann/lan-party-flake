# Checksums belong to the versions the Windows players use, so do not "update" them.
let
  game =
    {
      args ? [ ],
      registry ? { },
      winetricks ? [ ],
      hide ? [ ],
      env ? { },
      ports ? { },
      ...
    }@attrs:
    attrs
    // {
      inherit
        args
        registry
        winetricks
        hide
        env
        ;
      ports = {
        tcp = [ ];
        udp = [ ];
      }
      // ports;
    };
in
builtins.mapAttrs (_: game) {
  # Version 1.11 needs the original CD, so everyone plays with ioquake3, see flake.nix.
  quake3 = {
    name = "Quake III Arena (ioquake3)";
    dir = "Quake 3";
    exe = "ioquake3.x86_64.exe";
    check = "baseq3/pak0.pk3";
    sha256 = "7ce8b3910620cd50a09e4f1100f426e8c6180f68895d589f80e6bd95af54bcae";
    hide = [ "baseq3/q3config.cfg" ];
    note = "Windows-Spieler brauchen ebenfalls ioquake3";
    ports.udp = [ 27960 ];
  };

  warcraft3 = {
    name = "Warcraft III: The Frozen Throne";
    dir = "Warcraft III";
    exe = "Warcraft III.exe";
    # The intro video crashes the game in Wine's DirectShow code.
    hide = [ "Movies" ];
    # Without it the game wants to migrate old save games at every start and asks for admin rights.
    registry."HKEY_CURRENT_USER\\Software\\Blizzard Entertainment\\Warcraft III"."Migration Complete" =
      1;
    sha256 = "38bd447146f2b4dc145ada85a94fb3139efceb81675fa13b6c4481c9425354c6";
    ports.tcp = [ 6112 ];
    ports.udp = [ 6112 ];
  };

  cod4 = {
    name = "Call of Duty 4: Modern Warfare";
    dir = "Call of Duty 4 Modern Warfare";
    exe = "iw3mp.exe";
    sha256 = "e41fcd5921dfdcb8c71a76a605f71df4b5f6a525b5859e590e2dd9645f1fa893";
    ports.udp = [ 28960 ];
  };

  flatout2 = {
    name = "FlatOut 2";
    dir = "FlatOut 2 Patched";
    exe = "flatout2.exe";
    # Wine's own version fails to compile the shader pro_static2x.
    winetricks = [ "d3dx9_30" ];
    note = "erster Start braucht Internet";
    sha256 = "73cdd92819d48abf6f08cc1215ac311221f626f6417d7d162d43331db2333cf7";
    ports.udp = [ 23756 ];
  };

  nfsu2 = {
    name = "Need for Speed: Underground 2";
    dir = "Need for Speed Underground 2";
    exe = "SPEED2.EXE";
    registry."HKEY_LOCAL_MACHINE\\Software\\Wow6432Node\\EA Games\\Need for Speed Underground 2" = {
      "Install Dir" = "@DIR@\\";
      Folder = "@DIR@\\";
      Language = "English US";
      StreamingInstall = 0;
    };
    note = "verlangt Original-Disc 2";
    sha256 = "f9dd86c054878ce6276beb07c1fd61874f7a1e4bf1f241b084c65b73e24168a7";
    ports.udp = [
      3658
      3659
    ];
  };

  worms = {
    name = "Worms Armageddon";
    dir = "Worms Armageddon";
    exe = "WA.exe";
    # Answers the two compatibility dialogs of the first start. The second one quits the game.
    registry."HKEY_CURRENT_USER\\Software\\Team17SoftwareLTD\\WormsArmageddon\\Options" = {
      WineCompatibilitySuggested = 1;
      Windows8CompatibilitySuggested = 1;
      ForceWineVirtualDesktop = 1;
      SlowFrontendWorkaround = 0;
      FrontendUseDesktopWindow = 1;
    };
    sha256 = "dbb06720ed7577c33f435bf3cc857d261576526f998ccbedc37df061b7084711";
    ports.tcp = [ 17011 ];
  };

  empire-earth = {
    name = "Empire Earth";
    dir = "Empire Earth";
    exe = "Empire Earth.exe";
    sha256 = "a0c999efd2235eb7b15010433cdf8ca578e779db44c88d488ea3f1de8ec3f0c4";
    ports.tcp = [ 33335 ];
    ports.udp = [ 33334 ];
  };

  battlefront2 = {
    name = "Star Wars: Battlefront II (2005)";
    dir = "Star Wars Battlefront II";
    exe = "GameData/BattlefrontII.exe";
    sha256 = "c0df28c559d27604093acac0895f970aa0980af3277fc64ff7469526a8b7196a";
    ports.udp = [
      3658
      3659
    ];
  };

  ut3 = {
    name = "Unreal Tournament 3";
    dir = "Unreal Tournament 3 Black Edition";
    exe = "Binaries/UT3.exe";
    note = "fragt nach dem eigenen CD-Key";
    sha256 = "dbd54f164538d9231294ce9004f70e432dbe147e2eb004558bb31d0f47daf980";
    ports.udp = [
      6500
      7777
      14001
    ];
  };

  mw2 = {
    name = "Call of Duty: Modern Warfare 2 (IW4x)";
    dir = "Call of Duty Modern Warfare 2";
    exe = "iw4x.exe";
    sha256 = "e8026dd43d348584034329610ca7691b7bef866142531382f1fb8155ea4f7269";
    # Two players with the same guid.dat kick each other off the server.
    hide = [ "players/guid.dat" ];
    ports.udp = [ 28960 ];
  };

  hl2dm = {
    name = "Half-Life 2: Deathmatch";
    dir = "hl2 deathmatch";
    exe = "hl2.exe";
    args = [
      "-game"
      "hl2mp"
    ];
    sha256 = "4a06de84351ffbccc9bb1575c21142074c240f54902557e13e40ba037976d25f";
    ports.udp = [ 27015 ];
  };

  l4d2 = {
    name = "Left 4 Dead 2";
    dir = "Left 4 Dead 2";
    exe = "left4dead2.exe";
    server = "Left 4 Dead 2 Launcher.exe";
    note = "Server erstellen: l4d2-server";
    # The engine aborts with "Out of thread ids" on CPUs with many cores.
    env.WINE_CPU_TOPOLOGY = "4:0,1,2,3";
    sha256 = "7c67761ad3fb30ba1dda1ac63222cd815aa0cd29ae38741102efb393777d3400";
    ports.udp = [ 27015 ];
  };

  css = {
    name = "Counter-Strike: Source";
    dir = "Counter-Strike Source";
    exe = "hl2.exe";
    args = [
      "-game"
      "cstrike"
    ];
    note = "Partien verlangen Steam";
    sha256 = "bbe4cb7a5cee76dd5b8eb08e2cfe66e6fddf075f0d0ff07ac6749c5cf38d3823";
    ports.udp = [ 27015 ];
  };

  dead-island = {
    name = "Dead Island";
    dir = "Dead Island";
    exe = "deadislandgame.exe";
    sha256 = "91ac1fdc7c3b835aa34cb6675f916106b2c422fa41e5bb72e9f9fec8d39d311b";
    ports.udp = [
      43112
      43124
    ];
  };

  ets2 = {
    name = "Euro Truck Simulator 2";
    dir = "EuroTruckSimulator";
    exe = "Euro Truck Simulator 2/bin/win_x86/eurotrucks2.exe";
    note = "Einzelspieler, fragt nach dem Produktschlüssel";
    sha256 = "9425c0ca44d8464a7b617f90f4346e483a7f1ca899c754592722f773ada1021c";
  };

  keep-talking = {
    name = "Keep Talking and Nobody Explodes";
    dir = "Keep.Talking.and.Nobody.Explodes.Update.27.01.2017";
    exe = "ktane.exe";
    note = "ein PC, die anderen lesen das Handbuch";
    sha256 = "f8c0ab1a18670acb4f20399300d2e9f7001e716388d5d83d286a8406818e491c";
  };

  prison-architect = {
    name = "Prison Architect";
    dir = "Prison Architect";
    exe = "Prison Architect.exe";
    note = "Einzelspieler";
    sha256 = "8dcba14bce0447343aa040fab48accb06de6492fae3f2726b6f7308910590e5f";
  };

  real-lives = {
    name = "Real Lives 2007";
    dir = "Real Lives 2007";
    exe = "Real Lives 2007/RealLives.exe";
    note = "Einzelspieler";
    sha256 = "8f20fded32b5c02ea472c32699e24cc5ffbf3c699ce3607253cd689e4775d298";
  };
}
