# NEURO TECH GYM welcome screen

A self-contained Godot 4 welcome screen for the lab's devices (PLUTO, MARS, SITAR, NOARK,
MOBBO, HyperCube). Copy this whole folder into another Godot 4 project as `res://neuro_gym/`
and it works there unchanged: it needs nothing outside this folder.

## Use

```gdscript
var welcome = load("res://neuro_gym/neuro_gym.tscn").instantiate()
welcome.closed.connect(func(): print("tapped, back to the app"))
add_child(welcome)   # covers the window until a tap, then fades out and frees itself
```

Or run `neuro_gym.tscn` on its own (F6 in the editor) to watch it.

Options on the node: `instant` (no motion: everything shown at once), `tap_after`
(seconds before a tap can close it, default 0.6) and `room_picture` (show the empty-gym photo
`images/gym_empty.png` instead of the soft drawn background).

## What it shows

1. The Biological Learning & Rehabilitation Group logo appears in the middle and glides to the
   top left.
2. NEURO TECH is uncovered from left to right, then GYM.
3. The six stations fly out of the logo, one by one, into a ring on the floor.
4. The ring turns one step every 4 seconds; the front station is spotlit (larger, warm halo)
   and named, the others paler and slightly blurred behind.

Behind it all: a soft cream-to-teal wash with a faint, slowly drifting net of hexagons like the
"O" in NEURO TECH (drawn in code, no picture).
5. "Tap anywhere to start": a touch, click or key fades it out and emits `closed`.

Designed at 1920 x 1080; it scales to any window and keeps 16:9.

## Files

| File | What |
|---|---|
| `neuro_gym.tscn`, `neuro_gym.gd` | the screen |
| `card_blur.gdshader` | soft blur for the cards at the back |
| `images/` | background, logo, wordmarks and the six stations (transparent PNG) |
| `fonts/` | Nunito SemiBold (SIL Open Font License, see `Nunito-OFL.txt`) |

To change a device, its name or how much of its card it fills, edit `STATIONS` at the top of `neuro_gym.gd` and put its
picture in `images/`. The pictures were made with Codex from the lab's photos; prompts and
sources are in the SITAR repo: `docs/NEURO_GYM_*PROMPTS.md`, `docs/images/neuro_gym/`.

## Other software (not Godot)

Unity, Python or web apps cannot load this scene directly. Two ways to share it:
- export this folder as a tiny Godot app (`neuro_gym.tscn` as the main scene) and start it
  from the other program; it closes on a tap;
- or record it once as a looping video and play that.
