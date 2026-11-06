# Dusk Fighters

A small 3D one-on-one fighting game made with **Godot 4**, inspired by mid-90s arcade fighters. Two fighters, one courtyard at dusk, best of three rounds.

![Fight](docs/screenshots/fight.png)

## Features

- **Two original fighters**
  - **Sora**: quick, in a red gi and headband.
  - **Bruno**: bigger and slower, but hits harder.
- **Four limb buttons**: left punch, right punch, left kick, right kick. Each does something different standing, crouching or in the air.
- **High, mid and low attacks**
  - Crouching ducks high attacks.
  - Low attacks have to be blocked crouching.
  - Mid attacks hit crouching blockers.
- **Blocking** by holding back, away from your opponent.
- **Launchers and juggles**: uppercuts and rising kicks pop your opponent into the air for follow-up hits.
- **Two throws** that can't be blocked, each with its own escape.
- **Named combo strings** that show their name on screen when the finisher lands.
- **CPU opponent** that blocks, throws, escapes throws and finishes its combos.
- **1 player vs CPU or 2 players** on one keyboard (gamepads also work).
- **Round flow**: best of 3, 60-second timer, K.O. slow motion, "PERFECT" call.
- **Free camera**: drag with the mouse to orbit around the fight.
- **Music and hit sounds**: separate menu and fight music, punch and kick sound effects.

| Title menu | Throw |
|---|---|
| ![Menu](docs/screenshots/menu.png) | ![Throw](docs/screenshots/throw.png) |

| Rotated camera | K.O. |
|---|---|
| ![Camera](docs/screenshots/camera.png) | ![K.O.](docs/screenshots/ko.png) |

## How to run

1. Install [Godot 4](https://godotengine.org/download). Made with 4.7.
2. Open this folder in Godot (**Import** → select `project.godot`).
3. Press **F5** (Play). The game starts on the title menu.

## Controls

| Action | Player 1 | Player 2 |
|---|---|---|
| Move / block | A / D (hold back to block) | ← / → |
| Jump / crouch | W / S | ↑ / ↓ |
| Left punch / right punch | U / I | Numpad 4 / 5 |
| Left kick / right kick | J / K | Numpad 1 / 2 |
| Shoulder toss throw | U + J | Numpad 4 + 1 |
| Knee-strike throw | I + K | Numpad 5 + 2 |

**Gamepad:** D-pad to move. X / Y punch, A / B kick. Pad 1 is Player 1 and pad 2 is Player 2.

**Other keys**
- **Mouse**: drag with the left button to rotate the camera, right-click to reset it.
- **F1 / F2**: switch Player 2 / Player 1 between human and CPU.
- **Esc**: back to the menu.
- **Enter**: rematch after a match ends.

## Move list

| Input | Move | Hits |
|---|---|---|
| Left punch | Jab | high |
| Right punch | Straight | high |
| Left kick | Low kick | low |
| Right kick | High kick | mid |
| Crouch + left punch | Crouch jab | mid |
| Crouch + right punch | Uppercut (launches) | mid |
| Crouch + right kick | Sweep (knocks down) | low |
| Any kick in the air | Jump kick | mid |

### Throws

Throws can't be blocked, but they miss crouching or jumping opponents. To escape, press the matching punch the moment you're grabbed: **left punch** for the toss, **right punch** for the knees.

| Input | Throw | Damage |
|---|---|---|
| Left punch + left kick | Shoulder toss: over the head and slammed down behind you | 20 |
| Right punch + right kick | Knee strikes: three knees, then a knockdown | 22 |

### Combo strings

Each follow-up comes out even if the earlier hits were blocked. Any attack that hits can also flow into another one, up to 4 hits in a row.

| Input | Name |
|---|---|
| LP, LP, RP | Rush Combo |
| LP, RP, RK | Twin Fang |
| LK, RK | Low-High Launcher |
| Crouch LP, RP | Snap Uppercut |
| RP, LK, RK | Three-Step Sweep |

## Project layout

```
scenes/
  menu.tscn        Title menu (the main scene)
  main.tscn        The fight
scripts/
  fighter.gd       Fighter body, move set, frame data, throws, combos and CPU behaviour
  game.gd          Rounds, timer, camera, HUD, hit effects and sounds, input setup
  stage.gd         Builds the courtyard arena
  menu.gd          Title menu
  game_state.gd    Autoload: 1P/2P choice and music player
assets/
  music/           menu.wav, game.mp3
  sfx/             Punch and kick sounds
docs/screenshots/  Images used in this README
```

The fighters and the arena are built from simple shapes in code, so there are no 3D model files. You can tweak each fighter's colours, size, speed and power in the Inspector, and the move list and frame data live in the `ATTACKS` and `COMBO_STRINGS` tables in `scripts/fighter.gd`.
