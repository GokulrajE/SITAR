# Neuro Gym welcome screen: art prompts

The NEURO TECH welcome screen shows every device of the gym. It appears when the app starts, and again
when Home has been left untouched for a while. Codex makes one still picture per device
and one background. Godot adds the motion (a slow float, a soft light passing over) and writes
all the text: "NEURO TECH", the device names and "Tap anywhere to start". The BioRehab logo
is used exactly as supplied; it is never sent through image generation.

Run each one with its reference photos (in `docs/images/neuro_gym/ref/`):

    python tools/codex_image.py docs/NEURO_GYM_ART_PROMPTS.md pluto docs/images/neuro_gym/ref/pluto.png --out assets/images/neuro_gym

| File | Device | Attach | Removal colour |
|---|---|---|---|
| `pluto.png` | PLUTO, hand and wrist robot | `ref/pluto.png` | magenta #FF00FF |
| `mars.png` | MARS, arm support robot on a stand | `ref/mars.jpg` | magenta #FF00FF |
| `hypercube.png` | HyperCube, hand-function cube | `ref/hypercube_a.png`, `_b`, `_c` | green #00FF00 |
| `noark.png` | NOARK, mobile arm-rest robot | `ref/noark.png` | green #00FF00 |
| `mobbo.png` | MOBBO, floor plates | `ref/mobbo.png` | magenta #FF00FF |
| `sitar.png` | SITAR, touch table | `assets/images/launcher/skill_pegboard.png` | magenta #FF00FF |
| `gym_bg.png` | background | none (prompt in `docs/NEURO_GYM_BG_PROMPT.md`) | none |

Check every device picture: the shape and colours match the photo; nothing cut off; flat removal
colour all round; no text, no shadow on the ground.

## 1. `pluto.png`: PLUTO

```
Clean studio product render of the device in the attached photo: PLUTO, a compact hand and wrist rehabilitation robot. Keep its exact shape, proportions, parts and colours: the long rounded body with a glossy sky-blue top and a matte white-grey lower shell, the brushed-silver upright with the round black hand wheel on a blue hub, the black padded forearm rest with black straps on a silver slide, the black knob and the small speaker grille on the side.
View: three-quarter view from the front left, camera slightly above, the whole device in frame, the same angle as the photo.
Removal colour for this picture: one perfectly flat pure magenta #FF00FF.
```

## 2. `mars.png`: MARS

```
Clean studio product render of the device in the attached photo: MARS, an arm support rehabilitation robot. Keep its exact shape, proportions, parts and colours: the white rounded motor housing on top, the white upper box below it, the black square column, the tall white column base on a white wheeled base frame with grey corner caps and four white caster wheels, the long white two-part arm hanging down at the front with small black joints, and the black forearm cuff at the end of the arm.
Leave out the two blue curved arrows drawn on the photo: they are notes, not part of the device.
View: three-quarter view from the front left, camera slightly above, the whole device in frame from the top of the housing to the wheels.
Removal colour for this picture: one perfectly flat pure magenta #FF00FF.
```

## 3. `hypercube.png`: HyperCube

```
Clean studio product render of the device in the three attached photos: HyperCube, a hand-function training cube. The three photos show different faces of ONE cube; draw that single cube. Keep its exact shape, proportions and colours: a white cube with bevelled (cut-off) corners and small dark screws at the corners; one face has a purple frame around an opening with two white grip pads inside; one face is purple with five round holes in a cross; one face has a grey frame with a grey ridged grip; one face is purple with a rounded pocket holding two small white knobs; one white face has a green ring-lit button, a small slot and switches; one white face has a large white knurled knob and two small white levers.
View: three-quarter view from slightly above, showing three faces: the purple frame with the two grips on top, the face with the green ring button at the front, and the face with the large knurled knob at the side.
Removal colour for this picture: one perfectly flat pure green #00FF00.
```

## 4. `noark.png`: NOARK

```
Clean studio product render of the device in the attached image: NOARK, a mobile forearm-support robot that rolls on the table. Keep its exact shape, proportions and colours: the long low black base with grey panels, the four black omni-wheels with small rollers, the purple forearm trough with a honeycomb pattern of hexagon holes at the back, the black hand rest at the front, and the light-grey upright plates around it carrying square black-and-white marker patterns.
Draw the marker squares as simple black-and-white block patterns like in the image; they must not form letters, numbers or readable text.
View: three-quarter view from the front left, camera above, the whole device in frame, the same angle as the image.
Removal colour for this picture: one perfectly flat pure green #00FF00.
```

## 5. `mobbo.png`: MOBBO

```
Clean studio product render of the device in the attached image: MOBBO, a set of flat floor plates for standing and stepping training. Keep its exact layout and colours: four rectangular green plates in a 2 by 2 arrangement on a thin dark base, each plate with a fine dotted green surface and a bright green border, with blue lines along the outer edges and between the plates, small feet under the base.
View: three-quarter view from the front, camera fairly high above, the whole set in frame and filling the width.
Removal colour for this picture: one perfectly flat pure magenta #FF00FF.
```

## 6. `sitar.png`: SITAR

```
Clean studio product render of SITAR, a touch table for arm and hand rehabilitation, as seen on the table in the attached picture: a light natural-wood table with four straight legs and a large flat touch screen set into the top, in a thin black frame. The screen shows a calm green meadow scene with a few soft golden targets. On the table beside the screen stand two small round light-wood pegboards on three short legs, one with an orange cylinder on top and one with a teal cone on top.
Draw only the table, the screen and the two pegboards: no people, no chair, no room. Ignore the attached picture's people and soft-3D film style; match the clean product look of the other devices.
View: three-quarter view from the front left, camera fairly high above so the screen surface is clearly visible, the whole table in frame.
Removal colour for this picture: one perfectly flat pure magenta #FF00FF.
```

## Shared rules for the device pictures

```
Style: clean, high-end studio product render, like a medical device catalogue photo: true-to-life materials (glossy and matte plastic, brushed metal, rubber, foam), soft even studio light from the top left, gentle soft shadows on the device itself, crisp sharp edges. Every device in this set uses the same light and the same camera height, so they look like one family.
Size: exactly 1024 x 1024. The device is centred and fills about 80 percent of the picture, with at least 60 px free on every side; nothing is cut off.
Background: one perfectly flat colour, the removal colour named above, with no gradient, no checkerboard, no floor, no ground shadow, no reflection, no colour spill on the device, no glow or haze. Crisp closed edge all round the device.
No text, letters, numbers, labels, logos, brand names or watermark anywhere, also not on the device. No people, no hands, no props that are not part of the device.
```
