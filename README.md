# LAN-Party-Flake

Startet Windows-Spiele für die LAN-Party unter Linux, auf NixOS und auf anderen Distributionen mit installiertem Nix. Die Flake enthält nur Starter und Konfiguration. Spieldateien und CD-Keys bringt jede Person selbst mit.

## Nix unter Omarchy oder Arch einrichten

```bash
sudo pacman -S --needed nix fuse3
sudo systemctl enable --now nix-daemon
sudo usermod -aG nix-users "$USER"
echo 'experimental-features = nix-command flakes' | sudo tee -a /etc/nix/nix.conf
sudo systemctl restart nix-daemon
```

Danach einmal ab- und wieder anmelden. Der NVIDIA-Treiber bleibt der von Arch, `lib32-nvidia-utils` muss installiert sein. Omarchy erledigt das normalerweise selbst.

## Spielen

Im Ordner der Flake:

```bash
nix run .#setup -- "/pfad/zu/den/Spielen"   # einmalig
nix run .#doctor                            # prüft das System und nennt die Firewall-Befehle
nix run .#list                              # zeigt, welche Spiele startbereit sind
nix run .#cod4                              # startet ein Spiel
```

Wer Einträge im App-Menü möchte, installiert die Flake mit `nix profile add .` und meldet sich neu an. Dann steht auch der Befehl `lan-party` zur Verfügung, zum Beispiel `lan-party run cod4` oder `lan-party help`. Ohne weitere Angaben zeigt `lan-party` die Liste der Spiele.

Die Spielordner müssen so heißen wie in der Tabelle. Liegt ein Spiel woanders, hilft `lan-party path cod4 "/anderer/Ordner"`.

Die Originaldateien bleiben unverändert. Einstellungen und Spielstände liegen unter `~/.local/share/lan-party/<Spiel>`, und `lan-party reset <Spiel>` löscht sie.

**Bitte jedes Spiel schon vor der Party einmal starten.** Der erste Start dauert länger, und FlatOut 2 lädt dabei eine Bibliothek von Microsoft herunter.

## Spiele

„Läuft“ bedeutet: auf NixOS mit AMD-Grafik bis ins Menü oder ins Spiel gestartet, Bild und Tonausgabe vorhanden.

| Spiel | Befehl | Ordner | Stand |
|---|---|---|---|
| Call of Duty 4 (1.7) | `cod4` | `Call of Duty 4 Modern Warfare` | läuft, Hosten geprüft |
| Half-Life 2: Deathmatch | `hl2dm` | `hl2 deathmatch` | läuft, Hosten geprüft |
| Left 4 Dead 2 (2.0.0.5) | `l4d2` | `Left 4 Dead 2` | läuft, Hosten und Beitritt geprüft |
| Modern Warfare 2 (IW4x) | `mw2` | `Call of Duty Modern Warfare 2` | läuft, Partien über das Menü erstellen |
| Warcraft III (1.28.5) | `warcraft3` | `Warcraft III` | läuft, ohne Videos |
| FlatOut 2 (1.2) | `flatout2` | `FlatOut 2 Patched` | läuft, erster Start mit Internet |
| Worms Armageddon (3.7.2.1) | `worms` | `Worms Armageddon` | läuft, auch unter Arch gestartet |
| Empire Earth | `empire-earth` | `Empire Earth` | läuft |
| Star Wars: Battlefront II (1.0) | `battlefront2` | `Star Wars Battlefront II` | läuft |
| Unreal Tournament 3 | `ut3` | `Unreal Tournament 3 Black Edition` | läuft, fragt nach dem eigenen CD-Key |
| Quake III Arena (ioquake3) | `quake3` | `Quake 3` | läuft, Hosten und Beitritt geprüft |
| Need for Speed: Underground 2 | `nfsu2` | `Need for Speed Underground 2` | startet, verlangt aber Disc 2 |
| Dead Island (1.0.0) | `dead-island` | `Dead Island` | läuft, Koop für bis zu vier Personen, Hosten geprüft |
| Counter-Strike: Source | `css` | `Counter-Strike Source` | startet bis ins Menü, Partien verlangen Steam |
| Keep Talking and Nobody Explodes | `keep-talking` | `Keep.Talking.and.Nobody.Explodes.Update.27.01.2017` | läuft, ein PC genügt |
| Prison Architect | `prison-architect` | `Prison Architect` | läuft, Einzelspieler |
| Real Lives 2007 | `real-lives` | `Real Lives 2007` | läuft unregistriert, keine Tonausgabe beobachtet, Einzelspieler |
| Euro Truck Simulator 2 (1.2.5) | `ets2` | `EuroTruckSimulator` | startet, fragt nach dem Produktschlüssel, Einzelspieler |

Die Disc-Abfrage von Need for Speed gehört zum Kopierschutz und wird hier nicht umgangen. Ob das Spiel eine echte Disc im Laufwerk erkennt, ist nicht getestet.

Counter-Strike: Source bricht Partien ohne laufendes Steam mit „CD Key authentication invalid“ ab, auch im LAN-Modus. Wer mitspielen möchte, installiert das Spiel am besten direkt über Steam.

Für LAN-Partien in Dead Island muss in den Optionen unter „Online“ die Spiel-Sichtbarkeit auf „LAN“ stehen. In der geprüften Fassung ist das voreingestellt.

Bei Keep Talking and Nobody Explodes entschärft eine Person am PC die Bombe, die anderen lesen das Handbuch von [bombmanual.com](https://www.bombmanual.com) vor. Verlangt wird Version 1 des Handbuchs.

Quake III läuft mit [ioquake3](https://ioquake3.org), der freien Weiterentwicklung der Engine. Die Flake lädt sie zusammen mit den offiziellen Patchdaten 1.32 selbst herunter, aus dem Spielordner kommt nur `baseq3/pak0.pk3`. Windows-Mitspieler brauchen ebenfalls ioquake3 und die Patchdaten 1.32, mit der alten Version 1.11 ist kein gemeinsames Spiel möglich.

Noch nicht getestet sind NVIDIA unter Arch und Partien mit einem zweiten Rechner.

## Server für Left 4 Dead 2

`nix run .#l4d2-server` öffnet den „Left 4 Dead 2 Launcher“ aus dem Spielordner. Dort Spielmodus, Kampagne und Kapitel wählen und auf „Create server“ klicken. Das Spiel startet dann direkt in der Partie. Mitspieler treten über „Join game“ im selben Launcher bei oder starten mit der IP-Adresse des Servers:

```bash
nix run .#l4d2 -- +connect 192.168.0.10:27015
```

## LAN mit Windows-Rechnern

Alle brauchen dieselbe Spielversion. Der Starter warnt, wenn die Startdatei von der vorgesehenen Version abweicht.

Die Firewall blockiert sonst fremde Mitspieler. Auf Omarchy zeigt `nix run .#doctor` die passenden `ufw`-Befehle für das aktuelle Netz an, also am besten erst auf der Party ausführen. Auf NixOS genügt das Modul:

```nix
{
  imports = [ inputs.lan-party.nixosModules.default ];
  programs.lan-party.enable = true;
  programs.lan-party.openFirewall = true;
}
```

Erscheint eine Partie nicht in der Liste, hilft oft der direkte Beitritt über die IP-Adresse. Docker, VPNs und virtuelle Maschinen legen zusätzliche Netzwerkadapter an, die manche alten Spiele verwirren. Im Zweifel VPN und Docker während der Party beenden.

## Hilfe bei Problemen

`lan-party config <Spiel>` öffnet die Wine-Einstellungen. Mit `PROTON_LOG=1 lan-party run <Spiel>` entsteht ein Protokoll im Home-Verzeichnis.

Läuft eine Spielfigur von selbst los, meldet sich meist ein angeschlossenes Gerät als Joystick. Tastaturen blendet der Starter deshalb aus. Bei anderen Geräten hilft es, sie testweise abzuziehen.

Die Programme laufen nicht abgeschottet und können auf die eigenen Dateien zugreifen. Deshalb nur Spieldateien aus vertrauenswürdiger Quelle verwenden.
