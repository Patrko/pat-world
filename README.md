# Pat World

A pixel art survival game: gather, craft, build a base, fight, farm, do quests and explore,
alone or with up to 3 friends.

## [⬇️ Click here to download Pat World for Windows](https://github.com/Patrko/pat-world/releases/latest/download/PatWorld.exe)

It is one file (about 114 MB). There is nothing to install.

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

**Not in the same house?** Two ways to connect:

- The easier way: both install [Tailscale](https://tailscale.com/download) (free), and the host shares
  their computer with the friend in Tailscale. Then use the address marked "Tailscale" in the game.
- Or the host opens UDP port 24565 on their router and shares their public address.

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
