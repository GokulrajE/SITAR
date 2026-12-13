# Neuro Gym welcome screen: empty gym and wordmark

See `NEURO_GYM_STATION_PROMPTS.md`. Kept apart because the station rules do not apply.

    python tools/codex_image.py docs/NEURO_GYM_EMPTY_PROMPTS.md gym_empty --out assets/images/neuro_gym
    python tools/codex_image.py docs/NEURO_GYM_EMPTY_PROMPTS.md wordmark --out assets/images/neuro_gym

Check the wordmark letter by letter: exactly "NEURO TECH", nothing else.

## 1. `gym_empty.png`: the empty gym

```
Wide background for the welcome screen of a modern neuro-rehabilitation gym: a bright, calm, spacious hall, completely empty: no people, no machines, no furniture, no exercise equipment. Pale warm-grey polished floor with a soft, faint circular platform of slightly lighter floor in the lower middle, like a quiet stage where objects could stand in a ring. Soft white walls with gentle vertical wood slats on the back wall, large windows on the left with soft green trees outside, warm morning daylight falling across the floor, two or three green plants at the edges.
The upper third is calm and plain, with room for a logo and a title; the middle and lower parts are open and uncluttered.
Style: clean, soft and realistic like a high-end architectural photograph, gentle colours (warm white, pale grey, light oak, soft sage green), slight depth of field, no strong contrast, no light rays.
Size: exactly 1536 x 1024, landscape.
No text, letters, numbers, signs, logos, posters or screens.
```

## 2. `wordmark.png`: NEURO TECH

```
A wordmark that reads exactly NEURO TECH (two words, capital letters, spelled N-E-U-R-O then T-E-C-H), and nothing else.
Design: modern, calm and trustworthy, for a neuro-rehabilitation technology lab. Clean geometric sans-serif capitals with generous letter spacing, deep slate blue-grey (#263642). A single small accent: the O of NEURO is drawn as a ring made of a few soft teal (#3FA7A3) dots connected by thin lines, like a tiny neural network, and a thin marigold (#F2A541) underline sweeps under TECH. Flat colours with a very soft depth, crisp edges, no glow, no 3D bevel, no shadow.
Layout: one line, centred, the words filling about 85 percent of the width.
Size: exactly 1536 x 512.
Background: one perfectly flat pure magenta #FF00FF, with no gradient, no shadow and no colour spill on the letters.
No other words, letters, tagline, symbols or watermark.
```

## 3. `wordmark_gym.png`: GYM

*Attach: `assets/images/neuro_gym/wordmark.png` (the NEURO TECH wordmark), as the style to match.*

```
A wordmark that reads exactly GYM (three capital letters, G-Y-M), and nothing else, made to sit under the attached NEURO TECH wordmark as its second line.
Match the attached wordmark exactly: the same clean geometric sans-serif capitals, the same letter weight, the same generous letter spacing and the same deep slate blue-grey (#263642). One small accent in the same family: a short thin marigold (#F2A541) line on each side of the word, like this: — GYM —, and a single small soft teal (#3FA7A3) dot with a thin line, like one node of the network in the O, sitting just after the M. Flat colours, crisp edges, no glow, no 3D bevel, no shadow.
Layout: one line, centred; the letters about the same height as the letters in the attached wordmark would be at this size, filling about 45 percent of the width.
Size: exactly 1536 x 512.
Background: one perfectly flat pure magenta #FF00FF, with no gradient, no shadow and no colour spill on the letters.
No other words, letters, tagline, symbols or watermark.
```
