# Neuro Gym welcome screen: stations, background and wordmark

Third round (2026-12-11): PLUTO, NOARK and MARS redone with the monitor across the table, facing the patient's seat (the user's choice). Second round, after the user's review on 2026-12-11: no people; each device stands as a station
with its own monitor running a calm game (SITAR's screen is its monitor); an empty gym behind;
a designed NEURO TECH wordmark. Godot puts each station on a card with its name, revolves the
cards one by one, and plays the opening: the BioRehab logo, then NEURO TECH arrives, then each
device comes out of the logo.

    python tools/codex_image.py docs/NEURO_GYM_STATION_PROMPTS.md station_pluto docs/images/neuro_gym/raw/pluto.png docs/images/neuro_gym/ref/pluto.png --out assets/images/neuro_gym

| File | Attach | Removal colour |
|---|---|---|
| `station_pluto.png` | `docs/images/neuro_gym/raw/pluto.png`, `ref/pluto.png` | magenta #FF00FF |
| `station_mars.png` | `docs/images/neuro_gym/raw/mars.png`, `ref/mars.jpg` | magenta #FF00FF |
| `station_sitar.png` | `docs/images/neuro_gym/raw/sitar.png` | magenta #FF00FF |
| `station_noark.png` | `docs/images/neuro_gym/raw/noark.png`, `ref/noark.png` | green #00FF00 |
| `station_mobbo.png` | `docs/images/neuro_gym/raw/mobbo.png`, `ref/mobbo.png` | magenta #FF00FF |
| `station_hypercube.png` | `docs/images/neuro_gym/raw/hypercube.png`, `ref/hypercube_a.png` | green #00FF00 |
| `gym_empty.png` | none (prompt in `NEURO_GYM_EMPTY_PROMPTS.md`) | none |
| `wordmark.png` | none (prompt in `NEURO_GYM_EMPTY_PROMPTS.md`) | magenta #FF00FF |

## 1. `station_pluto.png`: PLUTO station

```
The PLUTO hand and wrist rehabilitation robot from the attached pictures, exactly as it is (glossy sky-blue top, white-grey shell, brushed-silver upright, round black hand wheel, black padded forearm rest with straps), standing in the middle of a light-grey therapy table, set up the way it is used: the patient sits on the near side of the table, closest to the viewer, so the forearm rest points towards the viewer. Its own slim modern monitor stands on the FAR edge of the table, beyond the device, raised on a tall slim stand so the whole screen shows above the device. The screen faces the viewer and the patient's seat directly (we see the screen, never the back of the monitor). The device stays fully visible in front of the monitor and does not overlap the screen. The monitor shows a calm, colourful game: a sunny underwater scene with a small friendly fish to steer between soft coral and bubbles.
View: from the patient's side of the table, slightly to the left, camera a little above seated eye height, looking over the device at the screen.
Removal colour for this picture: one perfectly flat pure magenta #FF00FF.
```

## 2. `station_mars.png`: MARS station

```
The MARS arm support robot from the attached pictures, exactly as it is (white rounded motor housing, white upper box, black square column, tall white column base on a white wheeled frame with grey corner caps and white casters, long white two-part arm with the black forearm cuff), with no blue arrows. Set up the way it is used, with nobody in it: a simple empty wooden chair stands right beside the robot, close to the column, facing forward; the robot's long arm reaches forward over the chair's side so the black forearm cuff hangs in front of the chair at a seated person's forearm height. There is no table. Its own slim modern monitor stands on a slim floor stand a short way in front of the chair, at seated eye height, its screen facing the chair and the viewer directly (we see the screen, never the back of the monitor); it does not hide any part of the robot or the chair. The monitor shows a calm, colourful game: a soft blue sky over green hills with a few balloons to reach.
View: from behind the chair and a little to the left, camera slightly above, looking past the chair and the robot at the screen; the whole robot, the chair and the monitor in frame.
Removal colour for this picture: one perfectly flat pure magenta #FF00FF.
```

## 3. `station_sitar.png`: SITAR station

```
The SITAR touch table from the attached picture, exactly as it is: a light natural-wood table with four straight legs and a large flat touch screen set into the top in a thin black frame, two small round light-wood pegboards on three short legs on the table (one with an orange cylinder, one with a teal cone). The screen is its monitor: it shows a calm, colourful game, a green meadow with a few soft golden target rings. No extra monitor.
View: three-quarter view from the front left, camera fairly high so the screen is clearly visible.
Removal colour for this picture: one perfectly flat pure magenta #FF00FF.
```

## 4. `station_noark.png`: NOARK station

```
The NOARK mobile forearm-support robot from the attached pictures, exactly as it is (long low black base with grey panels, four black omni-wheels, purple forearm trough with a honeycomb of hexagon holes, black hand rest, light-grey upright plates with square black-and-white block patterns that are never letters or numbers), standing in the middle of a wide light-grey therapy table, set up the way it is used: the patient sits on the near side of the table, closest to the viewer, so the open forearm trough points towards the viewer. Its own slim modern monitor stands on the FAR edge of the table, beyond the robot, raised on a tall slim stand so the whole screen shows above the robot. The screen faces the viewer and the patient's seat directly (we see the screen, never the back of the monitor). The robot stays fully visible in front of the monitor and does not overlap the screen. The monitor shows a calm, colourful game: a top-down garden with a winding path to follow and a few flowers to collect.
View: from the patient's side of the table, slightly to the left, camera a little above seated eye height, looking over the robot at the screen.
Removal colour for this picture: one perfectly flat pure green #00FF00.
```

## 5. `station_mobbo.png`: MOBBO station

```
The MOBBO floor plates from the attached pictures, exactly as they are: four rectangular plates in a 2 by 2 arrangement on a thin dark base, each with a fine dotted dark-green surface and a bright green border, blue lines along the outer edges and between the plates, small feet under the base; keep the darker green of the photo, not lime. Behind the plates, a tall slim modern monitor on a floor stand, facing the viewer at standing eye height. The monitor shows a calm, colourful game: stepping stones across a gentle river with lily pads.
View: three-quarter view from the front, camera fairly high, the plates and the monitor fully in frame.
Removal colour for this picture: one perfectly flat pure magenta #FF00FF.
```

## 6. `station_hypercube.png`: HyperCube station

```
The HyperCube hand-function training cube from the attached pictures, exactly as it is (a white cube with bevelled corners and small dark screws; a purple frame with two white grip pads on top; a front face with a green ring-lit button and a small red light; a side face with a large white knurled knob and small levers), standing on a small light-grey therapy table top. Behind it, to the right, its own slim modern monitor on a stand, angled towards the viewer. The monitor shows a calm, colourful game: a simple garden puzzle with a watering can tilting over a flower bed.
View: three-quarter view from the front left, camera slightly above.
Removal colour for this picture: one perfectly flat pure green #00FF00.
```

## Shared rules for the stations

```
Style: clean, high-end studio product render, like a medical device catalogue: true-to-life materials (glossy and matte plastic, brushed metal, rubber, foam, wood), soft even studio light from the top left, gentle soft shadows on the objects themselves, crisp sharp edges. All six stations use the same light, the same camera height and the same slim black monitor with a thin bezel, so they look like one family. The game on each monitor is bright, soft and friendly, painted like a calm children's picture book, with no text, numbers, score or buttons on it.
No people, no hands. No chairs, except the one empty chair at the MARS station.
Size: exactly 1024 x 1024. The station is centred and fills about 80 percent of the picture, with at least 60 px free on every side; nothing is cut off.
Background: one perfectly flat colour, the removal colour named above, with no gradient, no checkerboard, no floor, no ground shadow, no reflection, no colour spill, no glow or haze. Crisp closed edge all round.
No text, letters, numbers, labels, logos, brand names or watermark anywhere, also not on the devices or the monitors.
```
