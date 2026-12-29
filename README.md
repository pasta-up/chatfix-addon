# jimmys-chatfix

A WoW Forever addon that reloads selected Battle.net communities in chat for you, due to a bug I keep seeing where the community chat does not show up in in-game chat.

## Install

1. Download `jimmys-chatfix-vX.Y.Z.zip` from the [latest release](https://github.com/pasta-up/chatfix-addon/releases/latest).
2. Extract the `jimmys-chatfix` folder into `World of Warcraft\_forever_\Interface\AddOns\`.
3. Restart the game.

## Use

1. Type `/jcf`, or open **Options > AddOns > jimmys-chatfix**. General, Trade and every channel of every community you're in are listed.
2. Tick **Auto-Reload** next to each channel you want reloaded.
3. Optionally pick a **Delay** (0, 5, 10 or 15 seconds) and one or more **Chat Tabs** (General by default).
4. Optionally pick a **Number** for a channel, so it is always `/1`, `/2` and so on. Each number can be used by one channel only: numbers already taken are greyed out, so set the other channel to **Auto** first to free one. Whatever was on that number swaps places with it. This works with Auto-Reload off, and is the only setting for General and Trade.

Type `/jcf status` to list the channels set to reload.

Selected channels reload after every loading screen: login, `/reload` and zoning. Each one ends up only in the tabs you chose.

Say, emote, yell, whisper, party, raid and instance chat are also re-registered on your General tab after every loading screen, always. Guild and officer chat are left alone.
