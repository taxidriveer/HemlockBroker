# Hemlock Broker

See your poisons on Titan Panel, ElvUI or any other DataBroker display, and craft what is missing with one click.

It is a companion for [Hemlock](https://www.curseforge.com/projects/350985) and uses its amounts, prices and options.

## You need

- Hemlock 2.3 or newer
- A DataBroker display, like Titan Panel or ElvUI

## How it works

1. If the bar says "click to scan your poisons", click it once.
2. Hover over it to see them all, with what is missing in red and what it costs.
3. Right-click a poison in the list to choose how many you want. Drag it to change the order.
4. Left-click the bar to restock:
   - **At a poison vendor:** buys what is missing, then crafts one kind of poison with each click.
   - **WoW Forever, with the Reagent Economy talent:** crafts them anywhere, no vendor needed. Not tested with the real talent yet, feedback is welcome.

Right-click the bar for all options, like how many icons it shows.

## Weapon poisons

Turn on "Weapon Poison Tracking" in the options to also:

- Put your poisons on your weapons: Shift + left-click the bar for the main hand, Shift + right-click for the off hand. Choose the poison of each hand in the right-click menu.
- Get an alert when a poison is about to expire, and when it has expired.

It is off by default. The game does not allow applying them from the bar in combat.

## Install

1. Download `HemlockBroker-<version>.zip` from the Releases page. Not "Source code": its folder has the wrong name, and the game would not find the addon.
2. Unzip it into the `Interface\AddOns` folder of your game, next to Hemlock.
3. Restart the game.

To add it to the bar:

- **Titan Panel:** right-click an empty part of the bar, then Profession > Hemlock.
- **ElvUI:** DataTexts > Panels, then choose "LDB: Hemlock".

## Supported games

WoW Forever, Burning Crusade Classic and Classic Era.

## Languages

English and French. The texts that come from Hemlock are also in German, Korean, and Simplified and Traditional Chinese.

## Something looks wrong?

Use "Reset Hemlock" in the game options to start over. It erases everything that Hemlock and Hemlock Broker saved for your character.

See [CHANGELOG.md](CHANGELOG.md) for what changed in each version.
