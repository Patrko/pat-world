# extras

What the exported game brings along but git does not keep. Friend codes need one file here:

`cloudflared-windows-amd64.exe`, version **2026.12.2**, 56006800 bytes, SHA-256
`6957105acaf646bd45a85f651057bde93738a7124dc41d6324f8abfe530a7264`

from <https://github.com/cloudflare/cloudflared/releases/tag/2026.12.2>. The game and the export
only take exactly this file (`src/game/net/tunnel_program.gd`). Without it the game works, but offers only addresses for
the same Wi-Fi, and the export fails. More: `docs/BUILD.md`.
