# Building the Windows game

```
tools/godot.sh --headless --path . --import
tools/godot.sh --headless --path . --export-release Windows build/PatWorld.exe
```

## The program for friend codes

Friend codes (SPEC 11.1) need Cloudflare's `cloudflared`. It is 56 MB, so it is not in git. Before you
export, put this file into `extras/`:

| | |
|---|---|
| File | `extras/cloudflared-windows-amd64.exe` |
| Version | 2026.12.2 |
| From | <https://github.com/cloudflare/cloudflared/releases/tag/2026.12.2> |
| Size | 56006800 bytes |
| SHA-256 | `6957105acaf646bd45a85f651057bde93738a7124dc41d6324f8abfe530a7264` |

Check it with `sha256sum extras/cloudflared-windows-amd64.exe`.

- The export plugin `addons/extras_export/` packs it (compressed) and its license
  (`docs/CLOUDFLARED_LICENSE.txt`, Apache-2.0) into the game. Without exactly this file the export
  prints an error, deletes the exported game and ends with exit code 1.
- The game unpacks it to `user://bin/` when a world is opened, and checks size and SHA-256 before
  every start (`src/game/net/tunnel_program.gd`). A program cannot run from inside the game's own file.
- Run from the project without the file, the game works, but opened worlds only have addresses for the
  same Wi-Fi.

A new version: change `VERSION`, `SIZE` and `SHA256` in `tunnel_program.gd`, this page and
`extras/README.md`, look at its new options (`FOREIGN_SETTINGS` in `tunnel_process.gd`), then run
the check below.

## Trying a real friend code

`tests/net/run_internet.gd` (see its header) opens a world, waits for a real code, joins through
it with a second process and prints delays and traffic. It is not part of the test suite. Run it before
a release, with `APPDATA` set to an empty folder, and not often: the relay limits new names.

New codes can take minutes: Cloudflare publishes the names of quick tunnels late since December 2026
(<https://github.com/cloudflare/cloudflared/issues/1835>). The game waits up to 30 minutes and shows
the code when it works.
