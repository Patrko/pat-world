# Pat World

A pixel art survival game: gather, craft, build a base, fight, farm, do quests and explore,
alone or with up to 3 friends.

## [⬇️ Click here to download Pat World for Windows](https://github.com/Patrko/pat-world/releases/latest/download/PatWorld.exe)

It is one file (about 114 MB). There is nothing to install. The game updates itself: when a new
version is out, the main menu offers it.

1. Click the link above and wait for **PatWorld.exe** to download.
2. Open your **Downloads** folder and double-click **PatWorld.exe**.
3. If Windows shows a blue "Windows protected your PC" window, click **More info**, then
   **Run anyway**. Windows shows this for small games that have not paid for a certificate.

If your browser says the file is not commonly downloaded, choose **Keep**.

![The main menu](docs/readme/menu.png)
![A new world](docs/readme/world.png)

## Play with friends

Everyone needs the same version of the game.

**One person hosts:**

1. Open your world, press **Esc** and choose **Open to friends**, then open the world.
2. If Windows asks for permission, choose **Allow**.
3. Send your friends the address the game shows. Only share it with people you trust.

**Everyone else:** choose **Join Game** in the main menu, then type your name and that address.

**Not in the same house?** You don't need the same Wi-Fi, but an address that starts with `192.168.`
or `10.` only works inside one house. Use Tailscale (free), which connects the two computers over the
internet:

1. Both of you: install [Tailscale](https://tailscale.com/download), open it and sign in, each with
   your own account. Keep it on while you play.
2. The host: open the [Machines page](https://console.tailscale.com/admin/machines), open the menu next
   to your computer, choose **Share**, copy the invite link and send it to your friend.
3. The friend: open the link and accept.
4. The host: open the world to friends and send the address marked **Tailscale** (it starts with `100.`).
   The friend joins with that one.

The computer that is shared must be the one that hosts.

## Controls

| Key | What it does |
|---|---|
| W A S D | Move |
| Mouse | Aim |
| Left click or Space | Attack, use the held item, place |
| Right click | Block with a shield |
| E | Interact, gather |
| Shift | Hold to sprint, tap to dodge |
| Q, R | Skills |
| 1 to 8 | Choose an item |
| Tab | Inventory |
| C | Crafting |
| K | Character |
| J | Quests |
| M | Map |
| Esc | Pause, close |

## For developers

Made with [Godot 4.7.2](https://godotengine.org). To run it from source, open `project.godot` in
Godot. Pat World uses the Godot Engine, see [its license](docs/GODOT_LICENSE.txt).
