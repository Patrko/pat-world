# Pat World

A pixel art survival game: gather, craft, build a base, tame animals, farm, fight and explore an
island, alone or with up to 3 friends.

## [⬇️ Click here to download Pat World for Windows](https://github.com/Patrko/pat-world/releases/latest/download/PatWorld.exe)

It is one file (about 140 MB). There is nothing to install.

1. Click the link above and wait for **PatWorld.exe** to download.
2. Open your **Downloads** folder and double-click **PatWorld.exe**.
3. If Windows shows a blue "Windows protected your PC" window, click **More info**, then
   **Run anyway**. Windows shows this for small games that have not paid for a certificate.

If your browser says the file is not commonly downloaded, choose **Keep**.

![The main menu](docs/readme/menu.png)
![A base with animals, a field and a cannon](docs/readme/world.png)
![The dragon in the Ember Wastes](docs/readme/dragon.png)

## Updates

When a new version is out, the main menu offers it. Click it and the game updates itself.

**You still have version 1.0.0?** That one can't update itself. Download the game once more with the
link above and use the new file from now on. After that, updates come by themselves.

## New in 2.0

- **Play with a friend anywhere.** Send a code, no shared Wi-Fi needed.
- **Animals.** Hunt them for meat, or feed them: chickens, cows, sheep, pigs, a horse to ride, a wolf
  or a penguin that comes along.
- **A build menu** with more than 50 things: roofs, windows, paths, lamps, cannons, a teleporter and more.
- **Blood moons.** Every few nights the monsters come for your base. Build walls and traps before that.
- **The Ember Wastes** in the south, with lava, new monsters and a dragon that comes back some days
  after you beat it.
- **Weather, meteors and elite monsters,** and new weapons: bombs, magic staffs, a boomerang, a grappling hook.
- **People with a life of their own.** They work, go home at night, like presents, have small jobs for
  you and stand still while you trade. Two new ones: the Alchemist and the Fisher.
- **Fishing, potions, treasure maps,** and tree stumps you can dig out.
- **New settings:** your own keys, bigger text, camera zoom, less flashing and more.

## Your first day

The game gives you tips as you go. The short version:

1. Hold **E** at trees and grass for wood and fiber.
2. Press **C** and make a workbench. Stand next to it and make an axe and a pickaxe.
3. Press **B** and build a small house before the first night, with a bed in it.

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
| Right click | Block with a shield, take down a building with a hammer in hand |
| E | Gather, open, talk, feed and ride animals |
| Shift | Hold to sprint, tap to dodge |
| Q, R | Skills |
| 1 to 8, mouse wheel | Choose an item |
| Tab | Inventory |
| B | Build menu |
| C | Crafting |
| K | Character |
| J | Quests |
| M | Map |
| Middle mouse button | Mark a place for your friends |
| Esc | Pause, close |

You can change every key in **Settings**, **Controls**.

## For developers

Made with [Godot 4.7.2](https://godotengine.org). To run it from source, open `project.godot` in
Godot. Pat World uses the Godot Engine, see [its license](docs/GODOT_LICENSE.txt).
