# How to play co-op

Online co-op for 2–4 players over direct ENet connections, with no Steam yet. One player hosts and the others join.

## Host
1. Main menu, then **MULTIPLAYER**, then **HOST GAME**.
2. The lobby shows a **join code** (for example `60N00-H2R38`) and your address (`192.168.x.x : 24680`). Send either one to your friends.
3. Pick your wizard with **WIZARD** and the map with **MAP** (host only; the others see it in the lobby). When everyone shows **READY ✓**, press **START**.

## Join
1. Main menu, then **MULTIPLAYER**. Paste the join code or the host's IP into the box, then press **JOIN**.
   - You can type an IP on its own (`192.168.1.17`) or with a port (`192.168.1.17:24680`).
2. Pick a wizard, then press **READY**.

## Over the internet
- The join code only packs the host's **local** IP and port. On the same Wi-Fi or LAN it just works.
- Over the internet, the host must **forward UDP port 24680** on their router to their PC. Friends then join using the host's **public** IP (search "what is my ip"), not the code.
- A VPN LAN tool (Tailscale, ZeroTier, Radmin VPN) also works without port forwarding: join with the host's VPN IP.
- Steam lobbies and relay (no port forwarding at all) are planned for later in M2.

## During a run
- **Each player has a coloured ring and nameplate.** Teammates' HP bars sit on the left of the HUD.
- **XP is shared**: everyone levels together.
  - Each player gets their own 3 cards, with their own reroll, skip and banish.
  - The game stays paused until everyone has picked, and chips show who is still **Choosing…** and who is **Ready ✓**.
  - After **20 s** the highlighted card is picked for you.
- **Chests and shrines** belong to whoever touches them.
- **Objectives** are shared, and each player picks their own augment.
- **Second Wind** is per player.
- **Downed:** at 0 HP you go down instead of dying.
  - A teammate standing within about 2 m of you for **3 s** revives you at 40% HP.
  - If nobody revives you within **30 s**, you are dead for the rest of the run.
- The run ends when every player is down or dead (or when the boss falls).
- Pause (Esc) opens the menu for you only. The game keeps running for everyone else.

## Disconnects
- If a client drops mid-run, their wizard stays for **10 s**. After that, any pending pick is auto-answered and the wizard is removed.
- If the host leaves, everyone returns to the main menu with a message.
- There is no reconnect yet.

## End of run
The end screen shows a team scoreboard with kills and damage per player. The host's **PLAY AGAIN** takes everyone back to the lobby.

## Dev / testing flags
These go after `--` on the Godot command line. Always add `--position -10000,-10000` to rendered runs.

| flag | effect |
|---|---|
| `--host` / `--join=<code or ip[:port]>` | open the lobby and host or join right away |
| `--port=N` | port to host on (default 24680) |
| `--autostart=N` | host: start as soon as N players are ready |
| `--netbot` | a bot plays the local wizard (it also answers picks and revives teammates) |
| `--netstats` | print a NETSTATS line every 2 s (bandwidth, snapshot size, sim ms, fps, rtt) |
| `--wizard=<id>` | wizard to bring into the lobby (orbit, kiln, rime, clover, volt, dusk) |
| `--map=<park\|graveyard>` | map the host starts with (also the solo dev flag) |
| `--follow`, `--pick-delay=S`, `--down-at=S[:slot]`, `--netgod`, `--stress=N`, `--net-test=S`, `--netshots=<dir>`, `--lobbyshot=<png>` | test helpers (see the header of `scenes/main.gd`) |

Automated check: `bash godot/tools/net_test.sh` runs a headless host and client with bots for 90 s and prints `NET TEST PASS` or `NET TEST FAIL`.
