# SITAR launcher: skill page pictures

Six pictures, one per skill, shown in the header of each skill page.
Style: soft 3D render of fictional people using SITAR in a rehabilitation clinic.
Generated with Codex (built-in image tool). Make `skill_movement.png` first, then attach it
to each of the others so the room, table, light and style match.

| File | Skill | Scene |
|---|---|---|
| `skill_movement.png` | Movement | reaching across the table, physiotherapist supports the elbow |
| `skill_attention.png` | Attention | finding one apple among leaves, in a wheelchair |
| `skill_memory.png` | Memory | turning matching cards |
| `skill_perception.png` | Perception | tracing a drawn line with a finger |
| `skill_numbers.png` | Numbers | tapping the answer to a sum |
| `skill_pegboard.png` | Pegboard | placing a pegboard with the weaker hand |

All files go in `assets/images/launcher/`. The game crops each to a wide banner and fades its left
edge into the panel, so faces, hands and the screen must sit in the middle band and right part.

## Shared block (added to every prompt)

```
STYLE: Soft 3D animated-film render with realistic human proportions and anatomy, gentle subsurface skin, soft global illumination, warm daylight from a large window on the left, shallow depth of field. Friendly, hopeful and dignified. Not a photograph, not cartoonish, not plastic or toy-like.
SETTING: A bright, calm rehabilitation clinic room in India: pale warm-grey walls, one potted plant, a window with soft daylight, all softly blurred.
DEVICE: The SITAR table: a 43-inch flat screen lying horizontally as the table top, about 92 cm wide, with a slim matte-black infrared touch frame on all four edges, set into a simple light-wood table at seated height (about 75 cm). The screen shows bright, simple game graphics. No keyboard, no mouse, no cables.
COLOURS: Calm palette of slate blue, teal, warm wood and soft marigold accents. No neon, no purple, no harsh saturated colours.
COMPOSITION: Landscape 1536 x 1024. Wide cinematic medium shot from the front-side, camera slightly above table height. All important content (faces, both hands, the screen) sits inside the horizontal band from 25% to 72% of the image height and in the right two-thirds of the image. The left third and the top and bottom edges hold only softly blurred room, so the picture can be cropped to a wide banner.
AVOID: text, letters, logos, watermarks or UI overlays; extra or missing fingers (five natural fingers on each hand); hospital beds, drips or a sad mood. All people are fictional.
```

## 1. `skill_movement.png`: Movement (make first, attach nothing)

```
A woman of about 58 with grey-streaked hair in a low bun, wearing a teal cotton kurta, sits on a chair at the SITAR table. She is a stroke survivor practising reaching: her weaker right arm stretches forward and to the side, elbow slightly bent, effortful but determined, index finger about to touch a glowing golden seed near the far edge of the screen. Her left hand rests flat on the table frame. A male physiotherapist in teal scrubs stands just behind her shoulder and gently supports her right elbow with one hand, smiling encouragement. The screen shows a soft green meadow with a few golden seeds.
```

## 2. `skill_attention.png`: Attention (attach `skill_movement.png`)

```
Match the room, table, light and render style of the attached picture.
A man of about 65 with short white hair and round glasses, wearing a light checked shirt, sits in a wheelchair pulled up to the SITAR table. He is a stroke survivor: his left forearm rests in his lap in a soft navy wrist splint. With his right index finger he taps one small red apple hidden among many green leaves spread over the screen, eyes focused and searching. A female therapist in teal scrubs sits beside him and watches with a warm smile.
```

## 3. `skill_memory.png`: Memory (attach `skill_movement.png`)

```
Match the room, table, light and render style of the attached picture.
A woman of about 62 with silver hair in a plait, wearing a mustard-yellow cotton saree, sits on a chair at the SITAR table; a walking stick leans against the table edge. The screen shows two rows of six large face-down cards with a leaf pattern; two cards are turned face up, both showing the same pink lotus. She touches a third card with her right fingertip, with a thoughtful, pleased smile. Her left hand rests on the table frame.
```

## 4. `skill_perception.png`: Perception (attach `skill_movement.png`)

```
Match the room, table, light and render style of the attached picture.
A man of about 55 with a short grey beard, wearing a navy kurta, sits on a chair at the SITAR table. The screen shows five large dots joined by a glowing blue line in the shape of a simple house. He slowly traces the line with his right index finger, concentrating. His weaker left hand rests on a rolled white towel on the table edge. A female therapist in teal scrubs sits across the corner of the table, nodding.
```

## 5. `skill_numbers.png`: Numbers (attach `skill_movement.png`)

```
Match the room, table, light and render style of the attached picture.
A man of about 70, bald with a neat white moustache, wearing a beige sweater vest over a shirt, sits in a wheelchair at the SITAR table. The screen shows a chalkboard-green panel with a large simple sum and three big round answer buttons below it. He presses one answer button with his index finger and smiles proudly. His weaker left hand rests on a cushion in his lap. A young female therapist in teal scrubs gives a small thumbs-up beside him.
```

## 6. `skill_pegboard.png`: Pegboard (attach `skill_movement.png`)

```
Match the room, table, light and render style of the attached picture.
A woman of about 60 with short grey hair, wearing a light-green salwar kameez, sits on a chair at the SITAR table. With her weaker left hand, steadied at the wrist by her right hand, she sets a pegboard down on the screen: a round flat light-wood plate 7 cm across standing on three short legs, with a small orange cup fixed on top. A soft glowing ring on the screen marks where it goes. Two more pegboards, one with a teal cone and one with a coral cylinder on top, wait at the side of the screen. A male physiotherapist in teal scrubs crouches beside the table, encouraging her.
```
