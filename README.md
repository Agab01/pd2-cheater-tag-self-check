# Cheater Tag Self Check — PAYDAY 2

A lightweight **SuperBLT** diagnostic mod for **PAYDAY 2** that locally checks whether your current profile or loadout triggers the red **CHEATER** tag for other players in online lobbies — without sending any data over the network.

## Why use this mod?

In PAYDAY 2, the red **CHEATER** tag is only visible to other players, and many public lobbies have *Auto-Kick Cheaters* enabled. Even legitimate players can accidentally trigger the tag due to:

- Rebalance or QoL mods silently altering deployable/throwable caps or skill points.
- Old loadouts still referencing DLC items after losing access (Steam Family Sharing changes, platform switches, `pd2_clan` sync issues, etc.).
- Stale secondary deployable slots left equipped without *Jack of All Trades Aced*.
- Testing a new modpack before joining public lobbies.

This mod performs a private, local-only self-audit and tells you the exact reason(s) if anything in your build is out of bounds.

## Features

- **Skill Points Check**: Sums spent skill points across `Global.skilltree_manager.trees` and flags if they exceed the legitimate `120` point cap.
- **DLC Ownership Check** (`managers.dlc:is_dlc_unlocked` + real Steam verification via `Steam:is_product_owned` / `Steam:is_product_installed` / `Steam:is_user_in_source`): Audits your equipped primary weapon, secondary weapon, weapon mods/attachments (excluding free parts bundled with equipped skins), weapon skins/colors, mask and mask customizations (material, pattern, colors), melee weapon, throwable/grenade, character, and catches cases where local `is_dlc_unlocked` disagrees with real Steam ownership.
- **Hosted Contract / Heist Check** (mirrors `NetworkPeer:verify_job`): When you are the host (`Network:is_server()`), checks whether the active contract/heist requires an unowned DLC (automatically skipping Crime Spree and Holdout).
- **Deployable & Throwable Limits Check**:
  - Verifies that a secondary deployable is not equipped without *Jack of All Trades Aced*.
  - Checks packed `outfit_string` amounts, live in-game equipment counts, and `tweak_data` caps against your current skill upgrades and vanilla maximums.
  - Checks equipped, max, and synced grenade/throwable counts against vanilla limits.
- **100% Local & Private**: Output is displayed only to you via `managers.chat:_receive_message` (green when clean, red with PAYDAY 2-style trigger categories and exact offending items/DLCs when flagged). Includes a `QuickMenu` fallback if triggered manually from the main menu where no chat window is open.
- **Automatic + Manual Triggers**:
  - Automatically runs when joining or hosting an online lobby, switching hosted contracts, and whenever your outfit/loadout updates in a lobby.
  - Can also be triggered manually anytime (in menu or in game) via a configurable keybind.

## Example Output

When clean (green):
```text
[CheaterCheck] YOU DO NOT HAVE THE CHEATER TAG.
```

When one or more cheater triggers are detected (red):
```text
[CheaterCheck] YOU HAVE THE CHEATER TAG! Trigger(s) detected:
[CheaterCheck] [INVALID WEAPON] You are trying to use an invalid weapon (Primary weapon 'KSP' - unowned DLC: gage_pack_lmg - not owned on Steam)
[CheaterCheck] [INVALID JOB] You are trying to host an invalid contract (Contract 'The Big Bank' - unowned DLC: big_bank - not owned on Steam)
```

## Requirements

- [SuperBLT 64-bit](https://modworkshop.net/mod/58342) (`blt_version: 2`)

## Installation

1. Download the latest `CheaterTagSelfCheck-v1.2.zip` from [Releases](https://github.com/Agab01/pd2-cheater-tag-self-check/releases).
2. Extract the `CheaterTagSelfCheck` folder into your `PAYDAY 2/mods/` directory so the structure looks like:
   ```text
   PAYDAY 2/
   └── mods/
       └── CheaterTagSelfCheck/
           ├── mod.txt
           ├── check.lua
           └── hooks.lua
   ```
3. Launch PAYDAY 2 and verify **Cheater Tag Self Check** is enabled under **Options → BLT Mods**.
4. *(Optional)* Bind a manual check key under **Options → Mod Keybinds → Cheater Tag Self Check → Check Cheater Tag**.

## Limitations

- This mod is a **local diagnostic tool**, not an anti-cheat bypass.
- On Steam, real DLC ownership is cross-checked directly via Steamworks (`Steam:is_product_owned` / `Steam:is_product_installed` / `Steam:is_user_in_source`), catching mismatches even if another mod overrides `managers.dlc:is_dlc_unlocked` locally. On non-Steam distributions (e.g., Epic Games), it falls back to `managers.dlc:is_dlc_unlocked`.
- Covers profile/loadout checks (skills, DLC items, deployables, and throwables); it does not predict dynamic mid-heist anti-cheat triggers (such as illegal bag spawns) or third-party host anti-cheat mod blacklists.

## Author

- `Agab`

## License

This project is licensed under the [MIT License](LICENSE).
