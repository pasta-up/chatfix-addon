# Chat-Fix

A WoW Forever addon that un-registers and re-registers your community channels in chat every time the UI loads.

## Install

Copy the `ChatFix` folder into `World of Warcraft\_forever_\Interface\AddOns\`, then restart the game.

## Use

Open **Options > AddOns > Chat-Fix**, or type `/chatfix`. Each community you belong to (guilds are left out) has:

| Setting | Default | What it does |
|---|---|---|
| Auto-Reload | Off | Reloads this community whenever the UI loads |
| Delay (sec) | 0 | Seconds to wait after the UI loads: 0, 5, 10 or 15 |
| Chat Tab | General | The tab the community is registered in |

Changes apply the next time the UI loads (`/reload` or login).

## Good to know

- A reloaded community ends up only in the tab you chose; it is removed from any others.
- If several channels of a community are in your chat, all of them are reloaded. If none are, its General channel is added.
- Combat Log and Voice aren't offered as tabs, because the game doesn't allow community channels there.
- Settings are shared by all your characters. A character without the chosen tab uses General. If you rename a tab, choose it again.
