# SITAR assessment: step pictures

Pictures for the slides that show how a SITAR assessment is taken: one per step, no faces,
only the table and the patient's hand. Generated with Codex:

    python tools/codex_image.py docs/ASSESSMENT_ART_PROMPTS.md <file-stem> [reference.png] --out docs/images/assessment

Make `as_reach_map.png` first, then attach it to every other picture so the table, light and
style match.

## Shared block (added to every prompt)

```
STYLE: Soft 3D render, clean and calm, realistic proportions and materials, warm soft daylight from the top left, gentle shadows. Same soft 3D look as a high-quality animated film still. Not a photograph, not cartoonish, no neon.
THE TABLE: The SITAR table: a 43-inch flat screen lying horizontally as the table top, about 92 cm wide, with a slim matte-black infrared touch frame on all four edges, set into a simple light-wood table. Along the near edge, outside the frame, lies a padded grey forearm rest.
VIEW: Seen from above and slightly in front (about 65 degrees looking down), the table filling most of the frame; the patient's side is at the BOTTOM of the image.
PEOPLE: Only one hand and forearm of an older Indian adult, with a rolled-up plain sleeve, entering from the bottom edge. No faces, no heads, no full bodies, no other people. Five natural fingers.
SCREEN: A calm dark slate-blue screen (#1C2E3B) with simple flat graphics in cream, teal (#3FA7A3) and marigold (#F2A541). High contrast, large shapes.
FORMAT: Landscape 1536 x 1024.
AVOID: any text, letters, numbers or labels; logos, watermarks, buttons, menus; extra or missing fingers.
```

## 1. `as_reach_map.png`: reach map (make first)

```
On the screen: a small cream home circle near the bottom centre. Nine thin faint teal lines fan out from it like a half sun, evenly spaced from left to right across the half circle. The hand's index fingertip slides outward along the middle-left line, leaving a soft marigold trail; a small glowing marigold dot marks the farthest point reached on that line. Other lines show small faint cream dots where earlier reaches ended, at different distances.
```

## 2. `as_setup.png`: set-up before testing (attach `as_reach_map.png`)

```
Match the table and render style of the attached picture, but change the view: a three-quarter side view of the whole station, empty, ready for a patient. A sturdy chair with armrests sits at the near side of the SITAR table at a fixed distance; a soft grey chest strap hangs open from the chair back. The padded grey forearm rest lies along the table edge outside the black frame. On the screen: only the small cream home circle near the near edge. A folded white towel and three wooden pegboards wait on a small side table. Each pegboard is a smooth round flat light-wood plate (no holes) on three short legs. On top of the first sits a small open orange cup shaped like a simple straight-sided tumbler or flowerpot: it has NO HANDLE, no ear, no loop on its side; it must not look like a mug or a teacup. On the second sits a teal cone, on the third a coral cylinder. No people at all.
```

## 3. `as_timed_reach.png`: timed reach (attach `as_reach_map.png`)

```
On the screen: the cream home circle near the bottom centre, and three faint cream rings at near, middle and far distances in front of it. The middle ring has just lit up as a bright marigold dot with a soft glow. The hand's index fingertip has just lifted off the home circle and is moving towards the lit dot; a faint motion trail shows the path.
```

## 4. `as_target_accuracy.png`: target accuracy (attach `as_reach_map.png`)

```
On the screen: a row of five cream circles of decreasing size from left to right, from very large to small, at a comfortable distance from the cream home circle. The index fingertip touches the exact centre of the fourth, smaller circle; a small teal ripple spreads from the touch point. The first three circles show a small teal tick-like dot at their centres (earlier hits), no text.
```

## 5. `as_pick_place.png`: pick and place (attach `as_reach_map.png`)

```
On the screen: a dashed cream outline of a round board near the hand (the start) and a solid glowing marigold outline further away (the destination). The hand holds and carries a pegboard just above the glass between the two outlines: a round flat light-wood plate about 7 cm across on three short wooden legs, with a small open orange cup fixed on top (no handle). A faint teal arc shows the carry path from start to destination.
```

## 6. `as_turn_board.png`: turn the board (attach `as_reach_map.png`)

```
On the screen: one SMALL pegboard stands on the glass, a little left of centre. It is only 7 cm across: about one twelfth of the screen width, a little wider than the patient's palm, so the hand looks large next to it. The pegboard is a smooth round flat light-wood plate with NO holes and no pattern, on three short legs, with a small open orange cup fixed on top (straight sides, NO handle). A straight marigold line through the board's centre shows the target angle; a thin cream line shows the board's current angle. The hand grips the cup from above and turns the board; a curved teal arrow around the board shows the turning direction, clockwise.
```

## 7. `as_finger_control.png`: finger control (attach `as_reach_map.png`)

```
Closer view of the near edge of the table, so the hand is large in the picture (the hand and the pads fill about the lower half of the image). The palm and wrist rest on the padded grey forearm rest OUTSIDE the black frame; only the five fingertips reach onto the glass. Under the fingertips, five round pads are DRAWN ON THE SCREEN: perfectly flat circles of light in the screen surface, like printed dots, with no height, no thickness, no buttons, no knobs, no objects on the glass. They sit in a gentle arc that follows the fingertips. The pad under the middle finger glows marigold, and the middle finger is lifted slightly above it, about to tap; the other four fingertips rest flat on their cream pads.
```

## 8. `as_visual_search.png`: visual search (attach `as_reach_map.png`)

```
On the screen: about twelve cream circles spread across the left, middle and right of the screen at different distances. Five of them are already found and show a soft teal fill. The index fingertip touches one more circle on the left side, with a small teal ripple.
```

## 9. `as_selective_attention.png`: selective attention (attach `as_reach_map.png`)

```
On the screen: a mix of cream circles and marigold squares scattered over the screen, about six of each. The index fingertip touches one cream circle, which shows a small teal ripple; the squares are left untouched.
```

## 10. `as_spatial_sequence.png`: spatial sequence (attach `as_reach_map.png`)

```
On the screen: five round cream stones placed in a loose pattern. Three of them glow marigold in turn, linked by a faint dotted marigold path that shows the order in which they lit up (the path gets brighter towards the last one). The hand waits just above the home circle, index finger ready, about to repeat the order.
```
