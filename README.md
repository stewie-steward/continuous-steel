# Continuous Steel

A factory game about supplying a war: you never command a soldier, you decide what they hold in their hands.

**Play in the browser:** https://stewie-steward.github.io/continuous-steel/ (test version; keyboard and mouse, or touch)

You own the forges behind three mountain passes. Every three minutes the wagons take what lies in the docks at the top of the map. Without arrows and repair kits the passes fall back; if the enemy reaches the end of one line, the war is lost. Letters from the front tell you exactly what your deliveries changed.

Touch controls are built into the browser version. The menu has a leaderboard and replay codes; `?demo` shows every picture of the game.

- **New valley:** empty, hints lead to the first full wagon.
- **Minute 30:** a small factory that sends too little to hold the line.
- **Minute 60:** two factories, shieldbreakers and rockets, and an enemy who changes what he sends.

| | |
|---|---|
| Left mouse | drag the ground: move the map; click a machine: look into it |
| Wheel | zoom to the pointer |
| 1 | belt: drag from start to end, the corner comes by itself (R flips it) |
| 2, E, F | arm, splitter, tunnel |
| 3 4 5 6 7 8 9 0 | rig, harvester, kiln, tatara, workshop, charge works, assembly hall, water wheel |
| G, H | academy, reactor (after research) |
| R, Q | turn, pick what is under the pointer |
| X, or drag with the right button | remove, everything is paid back |
| Ctrl+C, Ctrl+X, Ctrl+V, Ctrl+Z, Ctrl+Y | copy, cut, paste, undo, redo |
| V, T, P, L | what does it wait for, research, numbers, letters |
| Space, +, - | pause, faster, slower |

## Multiplayer
Two to four players share one valley through a play hub (Join and Host in the menu). Whoever opens the room chooses the start (new valley, minute 30, minute 60), the strength of the enemy and the land.

- The factory, the jewel steel, research and letters belong to everybody. Undo takes back only your own steps.
- You see where the others work and what they hold. A touch on a name takes you there.
- There is no pause. 2x and 4x begin when everybody has asked for them and end when one takes it back.
- The enemy grows faster with every player who is there.
- Whoever leaves can come back while the others play on.

## Build
Open the folder with Godot 4.8 (standard edition). Rules are in `rules/`, everything you see is in `view/`, tests are in `test/`.

Made with Godot Engine; licences of the engine and its parts: `THIRD-PARTY.txt`.

## Development

This repository is a mirror: the game is developed elsewhere and published here as full source, so changes made directly here are not kept.

Godot 4.8, standard edition (GDScript). The browser version on the `gh-pages` branch is the `Web` export preset:

```sh
godot --headless --export-release Web build/web/index.html
```
