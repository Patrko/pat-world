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

You don't need the same Wi-Fi, an account or anything else, only the same version of the game.

**One person hosts:**

1. Open your world, press **Esc**, choose **Open to friends** and then **Open world**.
2. If Windows asks for permission, choose **Allow**.
3. Wait for your **friend code**. It takes from a few seconds to a few minutes. You can play on: the
   game tells you when it is ready.
4. Press **Copy code** and send it to your friends. Only share it with people you trust.

**Everyone else:** choose **Join Game** in the main menu, type your name, paste the code and press
**Join**.

The code is a new one every time you open your world. It works until you close it.

**In the same house?** The addresses next to **Same Wi-Fi** work too, even without internet, and at once.

<details>
<summary>How does the code work?</summary>

While your world is open, the game runs a small program by Cloudflare,
[cloudflared](https://github.com/cloudflare/cloudflared), that comes with the game. It connects your game to
Cloudflare's network, and your friends reach it through there. It ends when you close your world.
Cloudflare's [terms](https://www.cloudflare.com/website-terms/) and
[privacy policy](https://www.cloudflare.com/privacypolicy/) apply to it. If your antivirus stops it, allow it in there
and press **Try again**.

</details>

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
