# Neuro Gym welcome screen: the gym scene

The welcome screen is one picture of the NEURO TECH neuro gym at work: patients training on
all six devices with their therapists. The devices are not buttons. Godot writes "NEURO TECH",
places the BioRehab logo and adds calm motion. Two style options, to choose from:

    python tools/codex_image.py docs/NEURO_GYM_SCENE_PROMPTS.md gym_scene_soft <the six device pictures> assets/images/launcher/skill_pegboard.png --out assets/images/neuro_gym
    python tools/codex_image.py docs/NEURO_GYM_SCENE_PROMPTS.md gym_scene_real <the six device pictures> --out assets/images/neuro_gym

Attach, in this order: `assets/images/neuro_gym/pluto.png`, `mars.png`, `sitar.png`, `noark.png`,
`mobbo.png`, `hypercube.png` (and for the soft version the style picture `skill_pegboard.png`).

## 1. `gym_scene_soft.png`: soft-3D, like SITAR's art

```
Wide picture of a calm, bright, modern neuro-rehabilitation gym in India at work, in the same soft 3D animated-film style, light and colours as the last attached picture (the SITAR clinic scene). Fictional Indian adult and older stroke patients in simple everyday clothes (kurta, saree, shirt and trousers) train on six different devices, each with a therapist in teal scrubs beside them, smiling, calm and encouraging.
The six devices are exactly the ones in the first six attached pictures; keep each one's shape and colours exactly, at a believable size next to the people:
1. PLUTO (blue and white hand robot with a black hand wheel): on a table, a seated patient's forearm rests in its padded rest, the hand turning the wheel.
2. MARS (white robot arm on a wheeled stand): stands beside a seated patient; its arm supports the patient's forearm in the black cuff over a table.
3. SITAR (wooden table with a touch screen and small pegboards): a seated patient places a small pegboard on the glowing screen.
4. NOARK (low black base on omni-wheels with a purple forearm trough and black-and-white marker plates): on a table, a seated patient's forearm lies in the purple trough, sliding it across the table.
5. MOBBO (four green floor plates with blue lines): on the floor, a patient stands on the plates and steps, a therapist close by.
6. HyperCube (white cube with purple faces and grips): on a small table, a seated patient grips and turns it with one hand.
Layout: the stations spread across the room in a gentle arc from left to right, all clearly visible, none hidden behind another, people and devices in the middle and lower part of the picture. The top quarter is calm: the soft white wall and large windows with daylight and green trees, with clear empty space in the upper middle for a title.
Light: soft warm morning daylight from large windows on the left, gentle shadows, clean pale floor, a few green plants. Calm, hopeful, uncluttered.
Size: exactly 1536 x 1024, landscape.
No text, letters, numbers, labels, logos, signs, posters or brand names anywhere, also not on the devices, clothes or screens. The marker plates on NOARK are simple black-and-white block patterns, never letters. No resemblance to real people.
```

## 2. `gym_scene_real.png`: clean and realistic

```
Wide picture of a calm, bright, modern neuro-rehabilitation gym in India at work, clean and realistic like a high-end architectural and healthcare photograph with soft natural light. Fictional Indian adult and older stroke patients in simple everyday clothes (kurta, saree, shirt and trousers) train on six different devices, each with a therapist in teal scrubs beside them, calm and encouraging.
The six devices are exactly the ones in the attached pictures; keep each one's shape and colours exactly, at a believable size next to the people:
1. PLUTO (blue and white hand robot with a black hand wheel): on a table, a seated patient's forearm rests in its padded rest, the hand turning the wheel.
2. MARS (white robot arm on a wheeled stand): stands beside a seated patient; its arm supports the patient's forearm in the black cuff over a table.
3. SITAR (wooden table with a touch screen and small pegboards): a seated patient places a small pegboard on the glowing screen.
4. NOARK (low black base on omni-wheels with a purple forearm trough and black-and-white marker plates): on a table, a seated patient's forearm lies in the purple trough, sliding it across the table.
5. MOBBO (four green floor plates with blue lines): on the floor, a patient stands on the plates and steps, a therapist close by.
6. HyperCube (white cube with purple faces and grips): on a small table, a seated patient grips and turns it with one hand.
Layout: the stations spread across the room in a gentle arc from left to right, all clearly visible, none hidden behind another, people and devices in the middle and lower part of the picture. The top quarter is calm: the soft white wall and large windows with daylight and green trees, with clear empty space in the upper middle for a title.
Light: soft warm morning daylight from large windows on the left, gentle shadows, clean pale floor, a few green plants, slight depth of field. Calm, hopeful, uncluttered.
Size: exactly 1536 x 1024, landscape.
No text, letters, numbers, labels, logos, signs, posters or brand names anywhere, also not on the devices, clothes or screens. The marker plates on NOARK are simple black-and-white block patterns, never letters. No resemblance to real people.
```
