# SITAR Training Game: Implementation Plan

Nov 28, 2026 · @Homer\_1

## Purpose and scope

We will build one training game, **Marble Garden**, plus a shared assessment and difficulty system that every SITAR game can later use. The patient is assessed once at the start, gets a personal profile, and the game places every target and sets every time limit from that profile. Difficulty then adapts during play to keep success near 75–80%.

This follows the SITAR paper ([Hussain, Balasubramanian et al. 2017](https://pmc.ncbi.nlm.nih.gov/articles/PMC6453030/)): there, the pick-and-place target was set at 80% of the measured workspace, and the training games adapted their reach radius per direction.

**What the hardware gives us**

| Input | What we get | What we cannot get |
| --- | --- | --- |
| IR touch frame on a flat 43-inch screen (about 920 mm wide) | Position and time of each finger contact, multi-touch, sliding paths | Force, hand position above the glass, trunk movement |
| Three-legged pegboards (70 mm, up to 3 recorded: A, B, C, each with an object screwed on) | Which board, its centre, its rotation angle, when it is placed and lifted | Grip force, the moment the hand first touches the object |
| Screen and speakers | Visual and audio cues and feedback | — |

Out of scope: force or grip measures, tactile resolution (stays a manual clinical test), trunk compensation detection (the therapist records whether trunk movement was allowed).

&#91;embedded content: assessment and training loop · 7 steps\]

The profile sits in the middle: the assessment writes it, every level reads it, and training saves its dial steps back into it.

## Assessment

The first level, **Garden Walk**, is the assessment: about 15 minutes of play that measures the patient and writes their profile. It is repeated weekly, and the change between weeks is the progress measure.

Before it starts, the therapist enters what the table cannot measure: patient ID, trained arm, arm length (shoulder to middle fingertip, mm), whether trunk movement is allowed, and any pain limits.

### Baseline tests

| # | Test (in-game look) | Patient does | Measures | Sets in the profile |
| --- | --- | --- | --- | --- |
| 1 | Reach map (dandelion seeds drift outward) | From the home spot, follows a seed outward along one of 9 directions (0° to 180°, every 22.5°) and touches it as far out as possible; 3 tries per direction, per arm | Farthest touch per direction, normalised by arm length | Maximum reach per direction; comfortable reach = 75% of maximum |
| 2 | Speed (marbles pop up) | Taps marbles that appear near, middle and far | Reaction time (cue to touch) and movement time by distance | Time limits, marble speed |
| 3 | Target size (shrinking buds) | Taps buds that get smaller each round | Smallest size hit at least 80% of the time; endpoint scatter (mm) | Minimum target size, hit tolerance |
| 4 | Scan (fireflies across the table) | Taps every firefly spread over the whole screen | Missed targets per zone, left/right balance | Safe zones and weak-side zones |
| 5 | Hand check | (a) tap, (b) slide a finger, (c) place a board on a spot, (d) turn a board, (e) tap a cued finger | Which actions are possible at all | Which levels unlock |
| 6 | Rotation range | Turns a placed board to match an arrow, clockwise and anticlockwise | Largest angle reached comfortably each way (degrees) | Rotation limits |
| 7 | Finger pads | Rests five fingertips on pads, lifts and taps the lit one | Correct finger, unwanted lifts of other fingers, taps per second | Finger level, tapping tempo |
| 8 | Memory (glowing stones) | Repeats a sequence of lit stones | Longest sequence recalled | Number of items, sequence length |

Endurance is not a separate test: the game tracks the repetition at which movement time slows by more than 30% from the first five, and stores that as the rest point.

### Measurement rules

- All positions are stored in millimetres on the table, not pixels.
- Board events use the real moment the legs left or touched the glass, not the moment the tracker confirmed it (the tracker waits 0.3 s to confirm a placement and 0.45 s to confirm a lift).
- A hand or forearm resting on the screen marks the trial as invalid instead of counting as a miss.
- Each test ends early when the patient clearly cannot do it, and that ability is marked "not yet".

### Patient profile

Saved locally as `user://profiles/<patient_id>.json`, with no names:

```json
{
  "patient_id": "P014", "arm": "left", "arm_length_mm": 640, "trunk_free": false,
  "reach_mm":   [310, 380, 420, 450, 470, 440, 400, 330, 260],
  "min_target_mm": 45, "scatter_mm": 11,
  "reaction_ms": 620, "move_ms_per_100mm": 410,
  "weak_zones": ["far_left"],
  "abilities": {"tap": true, "slide": true, "board": true, "rotate": true, "finger": false},
  "rotation_deg": {"cw": 60, "ccw": 40},
  "finger_level": 0, "tap_hz": 2.1, "span": 4, "rest_after_reps": 14,
  "dials": {}, "assessed": "2026-11-28"
}
```

The numbers above are only an example of the format. `dials` holds the last difficulty step of every dial, so the next session continues from there.

## Difficulty system

Difficulty is a set of independent **dials**, each with six steps from easy (1) to hard (6). Every value is relative to the patient's own profile, so step 3 means a different distance for every patient. Only **one dial is active** (adapting) per level; the others stay one step below the patient's best, so a failure always has one known cause.

### Dial steps

| Dial | 1 (easy) | 2 | 3 | 4 | 5 | 6 (hard) |
| --- | --- | --- | --- | --- | --- | --- |
| Reach (% of max reach per direction) | 50% | 60% | 70% | 80% | 90% | 100%, plus bonus targets at 105% |
| Directions used | Front 3 | Front 5 | All 9 | All 9 | All 9, weak side 40% of targets | All 9, weak side 50% |
| Time window (× own movement time) | No limit | 3.0× | 2.5× | 2.0× | 1.5× | 1.2× |
| Marble speed (× own comfortable speed) | 0.5× | 0.65× | 0.8× | 1.0× | 1.15× | 1.3× |
| Target size (× own minimum size) | 3.0× | 2.4× | 1.9× | 1.5× | 1.2× | 1.0× |
| Board placement tolerance (radius, mm) | Anywhere in a 200 mm zone | 80 | 60 | 45 | 35 | 25 |
| Board transport (% of reach) | 30%, straight ahead | 45% | 60% | 70% | 80% | 80%, across the midline |
| Rotation (% of own range, tolerance) | None | 25%, ±20° | 50%, ±15° | 75%, ±12° | 90%, ±10° | 100% both ways, ±8° |
| Finger | Any finger | Cued finger | Cued finger, others must stay down | 2-finger sequence | 3–4 finger sequence | Sequence to a rhythm |
| Thinking load | 1 marble | 2 colours to sort | 3 colours | Plus thorn balls not to touch | Remember a 3-step order | Remember 4–5 steps |
| Aiming guide | Full path shown | Half path | First 15 cm | Arrow only | Arrow fades in after 3 s | None |
| Repetitions per level | 6 | 8 | 10 | 12 | 12 | 15 |

### Adaptation rules

1. **Staircase on the active dial:** 3 successes in a row move it up one step; 1 failure moves it down one step. This settles near 79% success, inside the target band.
2. **Reach adapts per direction**, as in the SITAR heap game: a success in a direction pushes that direction's reach out by 3% of max reach, a miss pulls it in by 5%. Limits: 40% to 105%.
3. **A trial is a success** when it is done inside the time window and inside the accuracy tolerance. Invalid trials (resting hand, tracker unsure) are repeated, not counted.
4. **Fatigue guard:** if movement time rises more than 30% above the first five repetitions, or 3 trials in a row fail, every dial drops one step and the game offers a rest.
5. **Session start** uses the saved dial step minus one (warm-up). **Session end** drops one step for the last 2 repetitions, so it ends on a success.
6. **Weak-side zones** from the scan stay empty until the scan shows at least 80% detection there, then targets enter them with an extra sound cue.
7. **The therapist can lock** any dial at a step, or reset it, from a hidden panel (long-press on the status pill).

## Reward system

Rewards measure the patient only against themselves, and nothing in the game ever takes progress away. The garden itself is the reward: every success plants something, and the garden is kept between sessions.

| Level | Reward | When |
| --- | --- | --- |
| Every success | A flower blooms where the marble landed, a chime and a short particle burst; the chime rises in pitch with each success in a row (up to 5) | Every trial |
| Stretch | Golden seeds placed in the 90–105% reach band; catching one plants a rare flower | Optional, about 1 in 5 trials once Reach is at step 3 or more |
| Surprise | A butterfly visits the garden at random moments (a variable reward keeps attention) | About once every 2–3 minutes |
| Level | 1 to 3 stars: 1 = finished, 2 = success 70% or more, 3 = success 85% or more or a personal best on the active dial | End of each level |
| Session | The garden grows a new bed; a one-line message about their own progress, such as "You reached 2 cm further to the left" | End of session |
| Weekly | The garden's outline is drawn from their reach map, so it visibly grows as their reach grows | After each Garden Walk |
| Collection | New seed types unlock with new levels (bouncy seed, heavy seed, glowing seed); each changes how marbles behave | First time a level earns 2 stars |

**What the game never does**

- No lives, no game over, no score that goes down.
- No red countdown timers. A time window shows as a soft glow that fades; when it runs out, the marble rolls gently back to the start and the trial repeats once at an easier step.
- No comparison with other patients and no leaderboard.
- No loud or negative sound on a miss: a soft neutral tone only.
- Stars never block the story: the next level opens after one play, whatever the result.

## The game: Marble Garden

The table is a sloping garden seen from above. Seed marbles roll down from a spring at the far edge, and the patient guides them into flower pots. Each of the four actions has a real job in the physics, so the movement is never an empty exercise:

| Action | In the game | Trains |
| --- | --- | --- |
| Hand touch: tap | Catch a rolling marble before it leaves the garden | Reach, speed, accuracy |
| Hand touch: slide | Flick a marble towards a pot; flick speed sets marble speed | Sliding control, aiming, smoothness |
| Pegboard placement | Place a board on a glowing spot; it becomes a garden stone that marbles bounce off | Reach with an object, transport, placement accuracy |
| Pegboard rotation | Turn the placed board; the stone's angle sets the bounce direction | Forearm and wrist rotation |
| Finger tapping | Five drum pads near the resting hand open gates in the stream | Finger individuation, sequencing, rhythm |

### Physics model

A small custom 2D solver written in GDScript, not Godot's built-in physics. Reason: we need millimetre units, the exact same result every run (for the aiming guide and for tests), and fewer than 12 moving bodies, so a custom solver is simple and fully controllable.

| Part | Model | Starting values (tuned in play tests) |
| --- | --- | --- |
| Units and step | Millimetres on the table; fixed time step, sub-stepped so a marble never moves more than half its radius per step (no passing through walls) | 120 steps per second |
| Marble | Circle; position, velocity, mass 1 | Radius 18 mm |
| Slope | Constant acceleration towards the patient, the garden's slope | 30–120 mm/s², set by the Marble speed dial |
| Rolling friction | Velocity decays each step: v = v × e^(−k·dt); a marble below 5 mm/s stops | k = 0.4 per second |
| Speed limit | Velocity clamped | 900 mm/s |
| Garden walls | Reflection with restitution | e = 0.55 |
| Stone (board) | Capsule centred on the board, along the board's angle; kinematic while placed; reflection v′ = v − (1 + e)(v·n)n, plus tangential friction | Length 90 mm, radius 12 mm, e = 0.8, tangential × 0.95 |
| Marble against marble | Equal-mass collision along the line of centres | e = 0.9 |
| Flick | Velocity = finger displacement over the last 100 ms of the slide; slides under 20 mm count as taps | Clamped to 150–900 mm/s |
| Catch | A tap within the hit radius stops the marble | Hit radius = target size ÷ 2 from the dial |
| Pot | Circular sensor; a marble inside it below the capture speed is scored and swirls in | Capture speed 400 mm/s |
| Aiming guide | The same solver run 2 s ahead, drawn as fading dots | Length set by the Aiming guide dial |

### Game logic

Each level is a run of **trials**, and each trial follows the same state machine:

1. **Spawn.** The difficulty system picks a target position inside the patient's reach map (a polygon test against the 9 reach directions), skipping weak zones unless the dial allows them. Positions come from a seeded random generator, so a level can be replayed exactly.
2. **Cue.** Visual (glow) and sound cue; the cue time is logged.
3. **Act.** The patient taps, flicks, places or turns a board, or taps a pad. Input comes from the existing pegboard tracker (peg\_tracker.gd): `tapped`, raw contacts for sliding, `placed` and `lifted` with board ID, centre and angle.
4. **Resolve.** The physics runs until the marble is potted, caught, stopped or out of the garden, or the time window ends.
5. **Feedback.** Reward or soft retry (see Reward system), and the trial record is written.
6. **Adapt.** The staircase updates the active dial, and the next trial spawns.

Edge cases:

- A board lifted mid-trial: its stone fades over 0.3 s and marbles keep moving.
- An unknown object on the screen (the tracker's `unsure` signal): the game pauses the trial and a small icon asks to clear the table.
- Two marbles in one pot: both count.
- A marble stuck against a stone for more than 3 s: it gets a small push towards the open side.

## Levels

Eight levels, each adding one new action. Each level gets harder on its own through its active dials, so a weaker patient plays the same story at lower steps rather than being blocked.

| # | Level | New action | What happens | Active dials (in turn) | Needs ability |
| --- | --- | --- | --- | --- | --- |
| 1 | Garden Walk | — | The assessment (see Assessment); the garden's shape is drawn from the reach map | None (measuring) | Tap |
| 2 | Rolling Seeds | Tap | Marbles roll down the slope; tap to catch each before it leaves | Reach, Time window, Target size | Tap |
| 3 | Into the Pot | Slide | Flick a resting marble into a pot; pots move further out and smaller | Reach, Target size, Aiming guide | Slide |
| 4 | Stepping Stones | Board placement | Place a board on the glowing spot to make a stone; the marble stream bounces off it into the pot | Board transport, Placement tolerance | Board |
| 5 | Turn the Stone | Board rotation | The stone is placed for you; turn it to aim the bounce at a pot that moves round the garden | Rotation, Aiming guide | Rotate |
| 6 | Drum Gates | Finger tapping | Gates across the stream open when the lit pad is tapped; marbles pass only through open gates | Finger, Time window | Finger |
| 7 | Sorting Streams | Combines 2–5 | Red, blue and yellow marbles must reach pots of their colour: place and turn stones, open gates | Thinking load, Reach | Two or more of the above |
| 8 | Storm Garden | All mixed | Wind gusts change the slope; thorn balls must not be touched; actions alternate every trial | One dial per round, chosen by the game | All the patient has |

**Order rules**

- A level whose ability is "not yet" in the profile is hidden, not locked with a padlock.
- Inside a session the game interleaves: never more than 2 trials of the same action in a row from level 7 on.
- Each level runs as warm-up (2 trials, dials minus one), main (the dial's repetition count), optional bonus (golden seeds), then 2 easy trials to finish.
- A session is about 20–30 minutes, about 3 levels, with the campfire-style rest scene at the patient's rest point.

## Game design strategies

Each strategy below is built into the plan above. Together they keep patients practising many repetitions while their data stays clean.

| Strategy | How Marble Garden applies it | Why |
| --- | --- | --- |
| Flow band | Staircase keeps success at about 79% | Too easy is boring, too hard is frustrating; both cut repetitions |
| One change at a time | Only one active dial per level | A failure has one cause, and the data stays readable |
| Personal scaling | Every value is a share of the patient's own profile | The same level fits a severe and a mild patient |
| Warm-up, peak, cool-down | Dials minus one at the start, push in the middle, easy finish | Safe start, and the session ends on a success |
| Interleaving | Actions alternate in later levels | Mixed practice transfers better than repeating one move, and spreads the fatigue |
| Soft failure | A missed marble rolls back; no lives | Older adults stop playing after punishment |
| Optional stretch | Golden seeds at the edge of reach | Pushing further is a choice, so it feels like play, not a test |
| Purpose for every movement | Rotation aims a bounce, finger taps open gates | A movement with a goal in the game is practised with more effort and care |
| Predictable physics | Fixed solver, seeded spawns, aiming guide on easy steps | The patient learns cause and effect; nothing feels unfair |
| Show, don't tell | A faded ghost hand shows the first move of a new action; no text paragraphs | Matches the shared shell rule of no big instructions |
| Sound plus sight | Every cue and result has both | Supports patients with low vision, neglect or low attention |
| Weak side as a goal | Weak-side targets are added once ready, with a sound cue | Trains the side that needs it without early frustration |
| Visible own progress | The garden grows with the reach map | Motivation comes from their own gain, not a score |
| Planned rests | Rest scene at the patient's rest point | Prevents fatigue and poor-quality movement |
| Therapist control | Hidden panel to lock or reset dials | The clinician stays in charge of the treatment |
| Large, calm screen | Shared shell (Home, Pause, Sound, one status pill), big targets, no clutter | Older adults on a flat TV, seen from above |

## Data logging and therapist report

Every trial writes one line to `user://logs/<patient_id>.jsonl`, so training sessions double as measurement.

### Per trial

| Field | Meaning |
| --- | --- |
| `t`, `session`, `level`, `trial` | When, and where in the session |
| `action` | tap, slide, place, rotate or finger |
| `dial`, `step`, `all_steps` | The active dial and the step of every dial |
| `target_mm`, `direction_deg`, `reach_pct` | Where the target was |
| `cue_s`, `start_s`, `end_s` | Cue time; movement start (first touch, or board lift); end (touch, or board landing) |
| `reaction_s`, `move_s` | Start minus cue; end minus start |
| `error_mm`, `angle_error_deg` | Distance from target centre; rotation error |
| `path_mm`, `speed_peaks` | Slides only: path length and number of speed peaks (smoothness) |
| `finger_ok`, `extra_lifts` | Finger trials: correct pad, other fingers lifted |
| `success`, `valid`, `hint` | Result; false `valid` for a resting hand or tracker doubt; ghost hand shown |

### Session summary (shown to the therapist)

- Success rate per action and per level
- Reach area per arm (cm², the polygon through the 9 directions) and reach per direction
- Median reaction and movement time; endpoint error and scatter
- Rotation range reached (degrees, each way) and rotation error
- Finger: correct-finger rate, extra lifts, taps per second
- Fatigue: repetition at which movement time slowed by 30%
- Dial steps at the end of the session

### Weekly report

Trend lines across Garden Walk sessions for reach area, movement time, endpoint error, rotation range and finger accuracy, with the dates of each session. The therapist can export it as CSV for comparison with Fugl-Meyer or ARAT scores done in the clinic.

## Implementation in the codebase

The game lives in its own folder and reuses the shared shell and the pegboard tracker. The profile, difficulty and log code go in `scripts/shared/` so Journey Home and other games can use them later.

### Files

| File | Job | New or reused |
| --- | --- | --- |
| `scripts/shared/game_shell.gd` | Start screen, level cards, Home, Pause, Sound, results with stars | Reused |
| `games/pegboard/scripts/peg_tracker.gd`, `peg_library.gd` | Board recognition, angle, taps, raw contacts | Reused; add the real leg-down and leg-up times to `placed` and `lifted` |
| `scripts/shared/patient_profile.gd` | Load, save and query the profile (reach at an angle, inside-reach test, weak zones) | New |
| `scripts/shared/difficulty.gd` | Dial step tables, staircase, per-direction reach, fatigue guard | New |
| `scripts/shared/trial_log.gd` | Writes trial lines and builds the session summary | New |
| `games/marble_garden/scenes/marble_garden.tscn` | The scene | New |
| `games/marble_garden/scripts/marble_garden.gd` | Owns the shell, tracker, physics, levels, saving | New |
| `games/marble_garden/scripts/garden_physics.gd` | The custom solver (marbles, walls, stones, pots, preview) | New |
| `games/marble_garden/scripts/level.gd` + `level_*.gd` | Level base class (same hooks as Journey's `level.gd`) and one script per level | New |
| `games/marble_garden/scripts/garden_art.gd` | Code-drawn art for the first version; swapped for generated art later | New |
| `scripts/shared/launcher.gd` | Adds the game card | Changed |

### Phases

1. **Core:** physics solver, level 2 (Rolling Seeds) with fixed values, trial log. Done when a marble can be caught and the log is correct.
2. **Profile and assessment:** patient profile, level 1 (Garden Walk), difficulty system on level 2. Done when level 2 adapts to two different test profiles.
3. **Boards:** tracker timing change, levels 4 and 5 (Stepping Stones, Turn the Stone).
4. **Slide and fingers:** levels 3 and 6 (Into the Pot, Drum Gates).
5. **Mixed and rewards:** levels 7 and 8, garden growth, collections, rest scene.
6. **Therapist report and pilot:** summary screen, CSV export, a play test with clinicians, then tuning of the starting values.

### Tests

- `tests/test_garden_physics.gd`: bounce angle off a stone at 0°, 45° and 90°; no passing through a wall at 900 mm/s; a marble at rest stays at rest; the same seed gives the same path.
- `tests/test_difficulty.gd`: the staircase settles between 70% and 85% success on a simulated patient; the fatigue guard drops every dial; per-direction reach stays within 40–105%.
- `tests/test_marble_levels.gd`: each level plays to the end with simulated taps, slides, boards and finger pads, and writes valid log lines.
- `tests/capture_marble.gd`: screenshots of each level for review.

## Open questions and risks

| Risk or question | Effect | What we do |
| --- | --- | --- |
| IR frame sampling rate and position accuracy are not yet measured | Limits how much we trust tapping rate, smoothness and small endpoint errors | Measure with a test pattern before phase 2; drop smoothness if accuracy is too low |
| Board angle accuracy is not yet measured | Sets the tightest rotation tolerance we can use (now ±8° at step 6) | Test rotation against a printed protractor; widen tolerances if needed |
| Only 3 boards can be recorded at once | Levels 7 and 8 can use at most 3 stones | Designed for 3 |
| Trunk leaning and compensation cannot be detected | Reach may include leaning | Therapist records the trunk setting each session; a camera or wrist sensor is a later option |
| A resting hand or forearm makes false contacts | Wrong touches or wrong board detection | Treat as an invalid trial; pause on the tracker's `unsure` signal |
| Measures are not yet validated against clinical scales | Results cannot yet be used as clinical outcomes | Pilot with clinicians comparing to Fugl-Meyer and ARAT |
| Patient data on the table PC | Privacy | Patient IDs only, no names; local files; who can export is to be decided |
| Art | Code-drawn first, then generated art | Write image-generator prompts once the levels are settled |

Decisions needed from the team:

- [ ] Confirm the starting values in the physics and dial tables after the first play test
- [ ] Confirm the 15-minute Garden Walk length with the clinical team
- [ ] Decide whether Journey Home should also read the shared profile
- [ ] Decide who can see and export patient logs
