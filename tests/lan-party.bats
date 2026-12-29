setup() {
  export HOME="$BATS_TEST_TMPDIR/home"
  export XDG_CONFIG_HOME="$HOME/.config" XDG_DATA_HOME="$HOME/.local/share"
  games="$BATS_TEST_TMPDIR/LAN-Games 2026"
  mkdir -p "$HOME" "$games/Demo Game/Bin/players" "$BATS_TEST_TMPDIR/bin"
  echo original >"$games/Demo Game/Bin/Game.EXE"
  echo shared >"$games/Demo Game/Bin/players/guid.dat"
  sha=$(sha256sum "$games/Demo Game/Bin/Game.EXE" | cut -d' ' -f1)

  export LAN_PARTY_GAMES="$BATS_TEST_TMPDIR/games.json"
  write_games "$sha"

  mkdir -p "$BATS_TEST_TMPDIR/patch/new"
  echo engine >"$BATS_TEST_TMPDIR/patch/new/engine.exe"
  chmod -R a-w "$BATS_TEST_TMPDIR/patch"

  export LAN_PARTY_PROTON=/fake/proton
  export LAN_PARTY_RUNTIME="$BATS_TEST_TMPDIR/runtime.tar.xz"
  mkdir -p "$BATS_TEST_TMPDIR/SteamLinuxRuntime_4"
  echo manifest >"$BATS_TEST_TMPDIR/SteamLinuxRuntime_4/toolmanifest.vdf"
  tar -cJf "$LAN_PARTY_RUNTIME" -C "$BATS_TEST_TMPDIR" SteamLinuxRuntime_4
  export LAN_PARTY_UMU_NIXOS="$BATS_TEST_TMPDIR/bin/umu-nixos"
  export LAN_PARTY_UMU_HOST="$BATS_TEST_TMPDIR/bin/umu-host"
  export LAN_PARTY_OS_RELEASE="$BATS_TEST_TMPDIR/os-release"
  echo 'ID=nixos' >"$LAN_PARTY_OS_RELEASE"
  export LAN_PARTY_INPUT_DEVICES="$BATS_TEST_TMPDIR/input-devices"
  cat >"$LAN_PARTY_INPUT_DEVICES" <<'EOF'
I: Bus=0003 Vendor=19f5 Product=3245 Version=0111
N: Name="Keyboard"
H: Handlers=sysrq kbd leds event1

I: Bus=0003 Vendor=19f5 Product=3245 Version=0111
N: Name="Keyboard System Control"
H: Handlers=kbd event3 js0

I: Bus=0003 Vendor=045e Product=028e Version=0114
N: Name="Gamepad"
H: Handlers=event7 js1

I: Bus=0003 Vendor=28de Product=1142 Version=0111
N: Name="Steam Controller"
H: Handlers=sysrq kbd event8

EOF
  export CALLS="$BATS_TEST_TMPDIR/calls"
  : >"$CALLS"

  fake umu-nixos 'echo "nixos|$PWD|$*" >>"$CALLS"; [ -e players ] && ls players >>"$CALLS"; echo changed >>Game.EXE 2>/dev/null || true'
  fake umu-host 'echo "host|$PWD|$*" >>"$CALLS"'
  fake fuse-overlayfs '
    target="${@: -1}"
    opts="$2"; lower="${opts#lowerdir=}"; lower="${lower%%,upperdir=*}"
    if { : >&9; } 2>/dev/null; then echo "lock leaked" >>"$CALLS"; fi
    [ -e "$target/.mounted" ] && { echo "already mounted" >&2; exit 1; }
    upper="${opts#*upperdir=}"; upper="${upper%%,*}"
    cp -r "$lower/." "$target/"; cp -rf "$upper/." "$target/"; touch "$target/.mounted"'
  fake fusermount3 'target="${@: -1}"; find "$target" -mindepth 1 -delete'
  fake mountpoint '[ -e "${@: -1}/.mounted" ]'
  export PATH="$BATS_TEST_TMPDIR/bin:$PATH"
  script="$BATS_TEST_DIRNAME/../lan-party.sh"
}

teardown() { chmod -R u+w "$BATS_TEST_TMPDIR/patch"; }

fake() {
  printf '#!%s\n%s\n' "$(command -v bash)" "$2" >"$BATS_TEST_TMPDIR/bin/$1"
  chmod +x "$BATS_TEST_TMPDIR/bin/$1"
}

write_games() {
  cat >"$LAN_PARTY_GAMES" <<EOF
{"demo": {"name": "Demo Game", "dir": "Demo Game", "exe": "bin/game.exe",
  "args": ["-lan"], "sha256": "$1", "registry": {}, "winetricks": [],
  "hide": ["Bin/players/guid.dat"], "env": {}, "ports": {"tcp": [], "udp": [27960]}},
 "patched": {"name": "Patched Game", "dir": "Demo Game", "exe": "new/engine.exe", "check": "Bin/Game.EXE",
  "overlay": "$BATS_TEST_TMPDIR/patch", "note": "braucht Disc 2", "server": "Bin/Server Launcher.exe",
  "args": [], "sha256": "$1", "registry": {}, "winetricks": [],
  "hide": [], "env": {}, "ports": {"tcp": [], "udp": []}},
 "absent": {"name": "Absent Game", "dir": "Nowhere", "exe": "a.exe",
  "args": [], "sha256": "x", "registry": {}, "winetricks": [],
  "hide": [], "env": {}, "ports": {"tcp": [], "udp": []}}}
EOF
}

lan_party() { run bash "$script" "$@"; }

@test "setup accepts a folder with spaces and run starts the game" {
  lan_party setup "$games"
  [ "$status" -eq 0 ]
  lan_party run demo +map q3dm17
  [ "$status" -eq 0 ]
  grep -q 'nixos|.*/demo/merged/Bin|.*Game.EXE -lan +map q3dm17' "$CALLS"
}

@test "run without setup names the setup command" {
  lan_party run demo
  [ "$status" -ne 0 ]
  [[ "$output" == *"lan-party setup"* ]]
}

@test "missing game folder explains the override" {
  mv "$games/Demo Game" "$games/Other"
  lan_party setup "$games"
  lan_party run demo
  [ "$status" -ne 0 ]
  [[ "$output" == *"lan-party path demo"* ]]
}

@test "override points a game to another folder" {
  mv "$games/Demo Game" "$BATS_TEST_TMPDIR/my copy"
  lan_party setup "$games"
  lan_party path demo "$BATS_TEST_TMPDIR/my copy"
  [ "$status" -eq 0 ]
  lan_party run demo
  [ "$status" -eq 0 ]
}

@test "stale mount from a crash is replaced" {
  lan_party setup "$games"
  mkdir -p "$XDG_DATA_HOME/lan-party/demo/merged"
  touch "$XDG_DATA_HOME/lan-party/demo/merged/.mounted"
  lan_party run demo
  [ "$status" -eq 0 ]
}

@test "second start while running is refused" {
  lan_party setup "$games"
  mkdir -p "$XDG_DATA_HOME/lan-party/demo"
  exec 8>"$XDG_DATA_HOME/lan-party/demo/lock"
  flock 8
  lan_party run demo
  [ "$status" -ne 0 ]
  [[ "$output" == *"läuft bereits"* ]]
}

@test "wrong checksum warns but starts" {
  write_games deadbeef
  lan_party setup "$games"
  lan_party run demo
  [ "$status" -eq 0 ]
  [[ "$output" == *"andere Version"* ]]
}

@test "hidden files are gone in the game view but not in the original" {
  lan_party setup "$games"
  lan_party run demo
  ! grep -q guid.dat "$CALLS"
  [ "$(cat "$games/Demo Game/Bin/players/guid.dat")" = shared ]
}

@test "original files stay unchanged when the game writes" {
  lan_party setup "$games"
  lan_party run demo
  [ "$(cat "$games/Demo Game/Bin/Game.EXE")" = original ]
}

@test "other distributions use the host launcher" {
  echo 'ID=arch' >"$LAN_PARTY_OS_RELEASE"
  lan_party setup "$games"
  lan_party run demo
  grep -q '^host|' "$CALLS"
}

@test "unknown game lists the available ones" {
  lan_party run nope
  [ "$status" -ne 0 ]
  [[ "$output" == *"demo"* ]]
}

@test "runtime is unpacked and an existing one is kept" {
  lan_party setup "$games"
  runtime="$XDG_DATA_HOME/umu/steamrt4"
  [ "$(cat "$runtime/toolmanifest.vdf")" = manifest ]
  [ "$(readlink "$runtime/umu")" = _v2-entry-point ]
  echo newer >"$runtime/toolmanifest.vdf"
  lan_party setup "$games"
  [ "$(cat "$runtime/toolmanifest.vdf")" = newer ]
}

@test "background mount does not keep the game locked after a crash" {
  lan_party setup "$games"
  lan_party run demo
  [ "$status" -eq 0 ]
  ! grep -q "lock leaked" "$CALLS"
}

@test "files the game creates itself are not hidden again" {
  lan_party setup "$games"
  lan_party run demo
  fake umu-nixos 'ls players >>"$CALLS"'
  mkdir -p "$games/Demo Game/Bin/players"
  lan_party run demo
  grep -q guid.dat "$CALLS"
}

@test "list separates startable from missing games and shows notes" {
  lan_party setup "$games"
  lan_party list
  [ "$status" -eq 0 ]
  ready="${output%%Nicht gefunden*}"
  missing="${output#*Nicht gefunden}"
  [[ "$ready" == *"demo"*"Demo Game"* ]]
  [[ "$ready" == *"patched"*"braucht Disc 2"* ]]
  [[ "$ready" != *"absent"* ]]
  [[ "$missing" == *"absent"*"Nowhere"* ]]
}

@test "list before setup shows all games and names the setup command" {
  lan_party list
  [ "$status" -eq 0 ]
  [[ "$output" == *"demo"* ]]
  [[ "$output" == *"lan-party setup"* ]]
}

@test "no arguments shows the list" {
  lan_party setup "$games"
  lan_party
  [ "$status" -eq 0 ]
  [[ "$output" == *"Demo Game"* ]]
}

@test "overlay supplies files that are missing in the game folder" {
  lan_party setup "$games"
  lan_party run patched
  [ "$status" -eq 0 ]
  grep -q 'nixos|.*/patched/merged/new|.*engine.exe' "$CALLS"
  [ ! -e "$games/Demo Game/new" ]
  lan_party run patched
  [ "$status" -eq 0 ]
}

@test "keyboards are not offered as joysticks but gamepads are" {
  fake umu-nixos 'echo "ignored=$SDL_GAMECONTROLLER_IGNORE_DEVICES" >>"$CALLS"'
  lan_party setup "$games"
  lan_party run demo
  grep -qx 'ignored=0x19f5/0x3245' "$CALLS"
  export SDL_GAMECONTROLLER_IGNORE_DEVICES=0x1234/0x5678
  lan_party run demo
  grep -qx 'ignored=0x1234/0x5678,0x19f5/0x3245' "$CALLS"
}

@test "server starts the game's own server launcher" {
  echo server >"$games/Demo Game/Bin/Server Launcher.exe"
  lan_party setup "$games"
  lan_party server patched
  [ "$status" -eq 0 ]
  grep -q 'nixos|.*/patched/merged/Bin|.*Server Launcher.exe' "$CALLS"
  lan_party server demo
  [ "$status" -ne 0 ]
  [[ "$output" == *"im Spiel selbst"* ]]
}
