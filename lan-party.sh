#!/usr/bin/env bash
set -euo pipefail

config_dir="${XDG_CONFIG_HOME:-$HOME/.config}/lan-party"
data_dir="${XDG_DATA_HOME:-$HOME/.local/share}/lan-party"
os_release="${LAN_PARTY_OS_RELEASE:-/etc/os-release}"
input_devices="${LAN_PARTY_INPUT_DEVICES:-/proc/bus/input/devices}"

info() { printf '%s\n' "$*"; }
warn() { printf 'Warnung: %s\n' "$*" >&2; }
die() {
  printf 'Fehler: %s\n' "$*" >&2
  exit 1
}

usage() {
  cat <<'EOF'
lan-party: LAN-Spiele über Proton starten

  lan-party setup <Ordner>         Ordner mit den Spielen festlegen (einmalig)
  lan-party [list]                 zeigen, welche Spiele startbereit sind
  lan-party run <Spiel> [Optionen] Spiel starten
  lan-party server <Spiel>         Server-Starter des Spiels öffnen (nur l4d2)
  lan-party path <Spiel> <Ordner>  abweichenden Ordner für ein Spiel festlegen
  lan-party config <Spiel>         Wine-Einstellungen eines Spiels öffnen
  lan-party reset <Spiel>          Einstellungen und Spielstände eines Spiels löschen
  lan-party doctor                 System prüfen
EOF
}

game_ids() { jq -r 'keys[]' "$LAN_PARTY_GAMES"; }
field() { jq -r --arg id "$1" --arg key "$2" '.[$id][$key] // empty' "$LAN_PARTY_GAMES"; }
list_field() { jq -r --arg id "$1" --arg key "$2" '.[$id][$key][]' "$LAN_PARTY_GAMES"; }

require_game() {
  [ -n "${1:-}" ] || die "Kein Spiel angegeben. Verfügbar: $(game_ids | paste -sd' ')"
  jq -e --arg id "$1" 'has($id)' "$LAN_PARTY_GAMES" >/dev/null ||
    die "Unbekanntes Spiel „$1“. Verfügbar: $(game_ids | paste -sd' ')"
}

is_nixos() { grep -qE '^ID="?nixos"?$' "$os_release"; }

# The FHS wrapper hides the host's /usr, and with it the NVIDIA driver on other distros.
umu() {
  local launcher="$LAN_PARTY_UMU_HOST"
  is_nixos && launcher="$LAN_PARTY_UMU_NIXOS"
  UMU_RUNTIME_UPDATE=0 PROTONPATH="$LAN_PARTY_PROTON" "$launcher" "$@"
}

# Windows paths are case-insensitive, so copies may differ in case.
resolve_path() {
  local current="$1" part match
  local -a parts
  IFS=/ read -ra parts <<<"$2"
  for part in "${parts[@]}"; do
    if [ ! -e "$current/$part" ]; then
      match=$(find "$current" -mindepth 1 -maxdepth 1 -iname "$part" -print -quit)
      [ -n "$match" ] || return 1
      current="$match"
    else
      current="$current/$part"
    fi
  done
  printf '%s\n' "$current"
}

game_source() {
  local id="$1" dir
  if [ -f "$config_dir/paths/$id" ]; then
    cat "$config_dir/paths/$id"
    return
  fi
  [ -f "$config_dir/games-dir" ] ||
    die "Der Spieleordner ist noch nicht festgelegt. Bitte zuerst: lan-party setup \"/pfad/zu/den/Spielen\""
  dir=$(field "$id" dir)
  resolve_path "$(cat "$config_dir/games-dir")" "$dir" ||
    die "Ordner „$dir“ fehlt in $(cat "$config_dir/games-dir"). Liegt das Spiel woanders: lan-party path $id \"/pfad/zum/Spiel\""
}

# Games started through an overlay have no executable of their own, so another file identifies them.
checked_file() {
  local file
  file=$(field "$1" check)
  [ -n "$file" ] || file=$(field "$1" exe)
  printf '%s\n' "$file"
}

# Prints "ready", "other-version" or "missing".
game_status() {
  local id="$1" source file
  if ! source=$(game_source "$id" 2>/dev/null) || ! file=$(resolve_path "$source" "$(checked_file "$id")"); then
    echo missing
  elif [ "$(sha256sum "$file" | cut -d' ' -f1)" = "$(field "$id" sha256)" ]; then
    echo ready
  else
    echo other-version
  fi
}

unmount() {
  local target="$1" attempt
  for attempt in 1 2 3 4 5 6; do
    mountpoint -q "$target" || return 0
    fusermount3 -u "$target" 2>/dev/null && return 0
    [ "$attempt" = 6 ] || sleep 0.5
  done
  fusermount3 -uz "$target"
}

registry_file() {
  local id="$1" windows_dir="$2"
  printf 'Windows Registry Editor Version 5.00\r\n'
  jq -r --arg id "$id" --arg dir "$windows_dir" '
    def quote: gsub("\\\\"; "\\\\") | gsub("\""; "\\\"") | "\"" + . + "\"";
    .[$id].registry | to_entries[] |
      "\r\n[" + .key + "]\r",
      (.value | to_entries[] |
        (.key | quote) + "=" +
        (if (.value | type) == "number"
         then "dword:" + (.value | tostring)
         else (.value | gsub("@DIR@"; $dir) | quote) end) + "\r")
  ' "$LAN_PARTY_GAMES"
}

prepare_prefix() {
  local id="$1" work="$2" stamp verbs
  if [ "$(jq -r --arg id "$id" '.[$id].registry | length' "$LAN_PARTY_GAMES")" -gt 0 ]; then
    registry_file "$id" "Z:${work//\//\\}\\merged" >"$work/settings.reg.new"
    if ! cmp -s "$work/settings.reg.new" "$work/settings.reg"; then
      info "Richte Registry ein …"
      umu regedit /S "Z:${work//\//\\}\\settings.reg.new"
      mv "$work/settings.reg.new" "$work/settings.reg"
    fi
    rm -f "$work/settings.reg.new"
  fi
  verbs=$(list_field "$id" winetricks | paste -sd' ')
  stamp="$work/winetricks"
  if [ -n "$verbs" ] && [ "$(cat "$stamp" 2>/dev/null)" != "$verbs" ]; then
    info "Installiere Zusatzkomponenten: $verbs …"
    # shellcheck disable=SC2086
    umu winetricks -q $verbs
    printf '%s' "$verbs" >"$stamp"
  fi
}

# Copied instead of mounted, because the read-only modes of the Nix store would leak into the game folder.
apply_overlay() {
  local id="$1" work="$2" overlay
  overlay=$(field "$id" overlay)
  [ "$(cat "$work/overlay-source" 2>/dev/null)" = "$overlay" ] && return
  cp -r --no-preserve=mode "$overlay/." "$work/changes/"
  printf '%s' "$overlay" >"$work/overlay-source"
}

# Only once per file, because the game may create its own version afterwards.
hide_files() {
  local id="$1" work="$2" hidden path
  touch "$work/hidden"
  while IFS= read -r hidden; do
    grep -Fxq -- "$hidden" "$work/hidden" && continue
    path=$(resolve_path "$work/merged" "$hidden") && rm -rf "$path"
    printf '%s\n' "$hidden" >>"$work/hidden"
  done < <(list_field "$id" hide)
}

export_env() {
  local entry
  while IFS= read -r entry; do
    export "${entry?}"
  done < <(jq -r --arg id "$1" '.[$id].env | to_entries[] | .key + "=" + .value' "$LAN_PARTY_GAMES")
}

# Some keyboards announce extra axes, so Wine presents them to games as a joystick that is never at rest.
# Only full keyboards have the sysrq handler. Valve's controllers have it too, because they emulate a keyboard.
hide_keyboard_joysticks() {
  local keyboards
  keyboards=$(awk -v RS= '/Handlers=[^\n]*sysrq/ && !/Vendor=28de/ {
    match($0, /Vendor=[0-9a-f]+/); vendor = substr($0, RSTART + 7, RLENGTH - 7)
    match($0, /Product=[0-9a-f]+/); print "0x" vendor "/0x" substr($0, RSTART + 8, RLENGTH - 8)
  }' "$input_devices" 2>/dev/null | sort -u | paste -sd,)
  [ -n "$keyboards" ] || return 0
  export SDL_GAMECONTROLLER_IGNORE_DEVICES="${SDL_GAMECONTROLLER_IGNORE_DEVICES:+$SDL_GAMECONTROLLER_IGNORE_DEVICES,}$keyboards"
}

lock_game() {
  mkdir -p "$1"
  exec 9>"$1/lock"
  flock -n 9 || die "$2 läuft bereits."
}

run_game() {
  start_game exe "$@"
}

run_server() {
  require_game "${1:-}"
  [ -n "$(field "$1" server)" ] ||
    die "$(field "$1" name) hat keinen eigenen Server-Starter. Partien werden im Spiel selbst erstellt: lan-party run $1"
  start_game server "$@"
}

start_game() {
  local program="$1" id="${2:-}" source exe work status=0
  local -a args=()
  require_game "$id"
  shift 2
  source=$(game_source "$id")
  [ -d "$source" ] || die "Ordner nicht gefunden: $source"
  case "$(game_status "$id")" in
    missing) die "Datei $(checked_file "$id") fehlt in $source." ;;
    other-version) warn "$(field "$id" name) ist eine andere Version als vorgesehen. LAN-Spiele klappen nur, wenn alle dieselbe Version haben." ;;
  esac
  install_runtime

  work="$data_dir/$id"
  lock_game "$work" "$(field "$id" name)"
  mkdir -p "$work"/{changes,overlay,merged,prefix}
  unmount "$work/merged"
  # shellcheck disable=SC2064
  trap "unmount '${work//\'/\'\\\'\'}/merged'" EXIT
  apply_overlay "$id" "$work"
  # The link keeps commas and colons in the path out of the mount options.
  ln -sfn "$source" "$work/source"
  fuse-overlayfs -o "lowerdir=$work/source,upperdir=$work/changes,workdir=$work/overlay" "$work/merged" 9>&-
  hide_files "$id" "$work"

  export WINEPREFIX="$work/prefix" GAMEID="umu-lan-party-$id"
  hide_keyboard_joysticks
  export_env "$id"
  prepare_prefix "$id" "$work"

  [ "$program" = server ] || mapfile -t args < <(list_field "$id" args)
  exe=$(resolve_path "$work/merged" "$(field "$id" "$program")") ||
    die "Startdatei $(field "$id" "$program") fehlt in $source."
  cd "$(dirname "$exe")"
  info "Starte $(field "$id" name) …"
  umu "$exe" "${args[@]}" "$@" 9>&- || status=$?
  cd /
  return "$status"
}

# umu would fetch "latest" at first start, which needs internet and may differ between players.
install_runtime() {
  local target="${XDG_DATA_HOME:-$HOME/.local/share}/umu/steamrt4" unpacked
  [ -e "$target/toolmanifest.vdf" ] && return
  info "Entpacke die Steam-Laufzeit …"
  mkdir -p "$target"
  unpacked=$(mktemp -d "$(dirname "$target")/.lan-party-XXXXXX")
  tar -xJf "$LAN_PARTY_RUNTIME" -C "$unpacked" --strip-components=1
  ln -sfn _v2-entry-point "$unpacked/umu"
  rmdir "$target" 2>/dev/null || die "$target ist unvollständig. Bitte den Ordner löschen und erneut starten."
  mv "$unpacked" "$target"
}

setup() {
  local dir="${1:-}"
  [ -d "$dir" ] || die "Bitte den Ordner mit den Spielen angeben: lan-party setup \"/pfad/zu/den/Spielen\""
  mkdir -p "$config_dir"
  realpath "$dir" >"$config_dir/games-dir"
  info "Spieleordner: $(cat "$config_dir/games-dir")"
  install_runtime
  info ""
  list_games
}

set_path() {
  require_game "${1:-}"
  [ -d "${2:-}" ] || die "Ordner nicht gefunden: ${2:-}"
  mkdir -p "$config_dir/paths"
  realpath "$2" >"$config_dir/paths/$1"
  info "$(field "$1" name): $(cat "$config_dir/paths/$1")"
}

print_game() {
  local note="${3:-}"
  printf '  %-14s %s%s\n' "$1" "$2" "${note:+  ($note)}"
}

list_games() {
  local id
  local -a ready=() other=() missing=()
  if [ ! -f "$config_dir/games-dir" ] && [ ! -d "$config_dir/paths" ]; then
    info "Unterstützte Spiele:"
    for id in $(game_ids); do print_game "$id" "$(field "$id" name)" "$(field "$id" note)"; done
    info ""
    info "Zuerst den Spieleordner festlegen: lan-party setup \"/pfad/zu/den/Spielen\""
    return
  fi
  for id in $(game_ids); do
    case "$(game_status "$id")" in
      ready) ready+=("$id") ;;
      other-version) other+=("$id") ;;
      missing) missing+=("$id") ;;
    esac
  done
  if [ "${#ready[@]}" -gt 0 ]; then
    info "Startbereit:"
    for id in "${ready[@]}"; do print_game "$id" "$(field "$id" name)" "$(field "$id" note)"; done
  fi
  if [ "${#other[@]}" -gt 0 ]; then
    info "Andere Version als vorgesehen (startet eventuell, im LAN problematisch):"
    for id in "${other[@]}"; do print_game "$id" "$(field "$id" name)" "$(field "$id" note)"; done
  fi
  if [ "${#missing[@]}" -gt 0 ]; then
    info "Nicht gefunden:"
    for id in "${missing[@]}"; do print_game "$id" "$(field "$id" name)" "Ordner: $(field "$id" dir)"; done
  fi
  info ""
  info "Starten mit: lan-party run <Spiel>   oder: nix run .#<Spiel>"
}

configure_game() {
  require_game "${1:-}"
  lock_game "$data_dir/$1" "$(field "$1" name)"
  install_runtime
  WINEPREFIX="$data_dir/$1/prefix" GAMEID="umu-lan-party-$1" umu winecfg
}

reset_game() {
  local work answer
  require_game "${1:-}"
  work="$data_dir/$1"
  [ -d "$work" ] || die "Für $1 gibt es nichts zurückzusetzen."
  lock_game "$work" "$(field "$1" name)"
  read -rp "Alle Einstellungen und Spielstände von $(field "$1" name) löschen? [j/N] " answer
  [ "$answer" = j ] || die "Abgebrochen."
  unmount "$work/merged"
  rm -rf "$work"
  info "Zurückgesetzt."
}

ok() { printf '  ok      %s\n' "$*"; }
bad() {
  printf '  PROBLEM %s\n' "$*"
  problems=$((problems + 1))
}

doctor() {
  local problems=0 id lan
  info "System:"
  if is_nixos; then ok "NixOS"; else ok "$(sed -n 's/^PRETTY_NAME=//p' "$os_release" | tr -d '"')"; fi
  if [ -r /proc/driver/nvidia/version ]; then
    ok "NVIDIA-Treiber $(grep -oE '[0-9]+\.[0-9]+(\.[0-9]+)?' /proc/driver/nvidia/version | head -1)"
    if ! is_nixos; then
      if [ -e /usr/lib/libGLX_nvidia.so.0 ]; then ok "NVIDIA 64 Bit"; else bad "nvidia-utils fehlt"; fi
      if [ -e /usr/lib32/libGLX_nvidia.so.0 ]; then ok "NVIDIA 32 Bit"; else bad "lib32-nvidia-utils fehlt"; fi
    fi
  fi
  if [ -e /dev/fuse ] && command -v fusermount3 >/dev/null; then ok "FUSE"; else bad "FUSE fehlt (auf Arch: sudo pacman -S fuse3)"; fi
  if unshare -Ur true 2>/dev/null; then ok "User-Namespaces"; else bad "User-Namespaces sind gesperrt, Proton kann nicht starten"; fi
  if [ -e "${XDG_DATA_HOME:-$HOME/.local/share}/umu/steamrt4/toolmanifest.vdf" ]; then
    ok "Steam-Laufzeit"
  else
    bad "Steam-Laufzeit fehlt, bitte „lan-party setup“ ausführen"
  fi

  info "Spiele:"
  for id in $(game_ids); do
    case "$(game_status "$id")" in
      ready) ok "$id" ;;
      other-version) bad "$id: andere Version als vorgesehen" ;;
      missing) bad "$id: nicht gefunden" ;;
    esac
  done

  lan=$(ip -4 route show default 2>/dev/null | sed -n 's/.* dev \([^ ]*\).*/\1/p' | head -1)
  [ -z "$lan" ] || lan=$(ip -4 route show dev "$lan" proto kernel | cut -d' ' -f1 | head -1)
  info ""
  if is_nixos; then
    info "Firewall: programs.lan-party.openFirewall = true; öffnet alle nötigen Ports."
  else
    info "Firewall: Diese Befehle erlauben die Spiele aus dem lokalen Netz:"
    jq -r --arg lan "${lan:-192.168.0.0/16}" '
      [.[].ports | (.tcp[] | [., "tcp"]), (.udp[] | [., "udp"])] | unique[] |
      "  sudo ufw allow from \($lan) to any port \(.[0]) proto \(.[1])"' "$LAN_PARTY_GAMES"
  fi
  [ "$problems" = 0 ] || die "$problems Problem(e) gefunden."
}

command="${1:-list}"
[ $# = 0 ] || shift
case "$command" in
  setup) setup "$@" ;;
  list) list_games ;;
  run) run_game "$@" ;;
  server) run_server "$@" ;;
  path) set_path "$@" ;;
  config) configure_game "$@" ;;
  reset) reset_game "$@" ;;
  doctor) doctor ;;
  help | --help | -h) usage ;;
  *)
    usage >&2
    exit 1
    ;;
esac
