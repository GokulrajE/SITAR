# SITAR: Assessment, Patient Login and Data Plan

Nov 30, 2026 · draft for discussion

## Purpose

SITAR needs to know **who** is playing, measure them in a **repeatable** way, keep **every** session's data, and turn it into **progress you can trust**. This plan covers five parts:

1. Patient login and the session flow
2. The assessment battery (what is measured and how)
3. What data is stored, and where
4. Which insights show real improvement, and how they are shown
5. Touch reliability (ghost touches, touch modes) and trunk control

It builds on what is already decided: the assessment tasks in *SITAR Tabletop Assessment and Progression* and *SITAR Readiness Assessment and Graded Practice*, and the profile, dials and trial log in *SITAR Training Game Implementation Plan*. Nothing here repeats the dial tables or the Marble Garden design.

**One principle runs through the whole plan:** *the assessment is fixed and the training adapts.* The assessment uses the same layouts, order and rules every time, so this week's numbers can be compared with last week's. Training games change difficulty freely, so their data shows practice dose and success, not ability.

## 1. Patient login and session flow

Patients are older adults at a touch table, often with one weak hand. **Patients never type or remember passwords:** each patient taps their own tile. The therapist has no daily sign-in.

```
Patient taps their tile ─┬─ no assessment yet ──▶ Reach check (therapist present) ──▶ Games
                         ├─ last one 7+ days old ─▶ Games, with "Reach check due" (optional)
                         └─ otherwise ───────────▶ Games
Games ──▶ "P001 · done" ──▶ back to the tiles (session saved)
```

| Step | Screen | What happens |
| --- | --- | --- |
| Start screen | Large tiles: patient number and colour dot; "First: assessment" or "Assessment due" | One tap starts the session |
| Therapist mode | Hold the SITAR logo for 1.5 s (no PIN) | Register a patient, tap a patient to edit their details, practise without saving |
| Assessment check-in | Inside the reach check, before the home spot | Touch mode (its own step), then arm tested, sitting or standing; when sitting also trunk strapped or free, seat distance and "same chair"; set-up checks. No pain scale. Asked only at assessment time, not every session |
| Play | The launcher, with the patient number in the top bar | Every game and the assessment write to this session |
| Done | "P001 · done" in the top bar | Ends the session and returns to the tiles. No check-out questions |

**Patient details (`configdata.csv`), filled in by the therapist once:** only what the device uses.

| Field | Why the device needs it |
| --- | --- |
| `patient_id`, typed by the therapist when registering (e.g. the hospital or study number; letters, numbers and "-", up to 20, stored in capitals, used once) | Folder name and tile label; no name in it |
| `tile_colour` | So the patient recognises their own tile |
| `affected_arm` (left / right / both) | Which arm the games and the assessment use |
| `seat_distance_cm` (chest to table edge) | The same set-up every time keeps reach numbers comparable |
| `birth_year`, `sex`, `dominant_hand_before` | Reading the results later (age and sex norms) |
| `consent`, `consent_date` | Required before any data is kept |
| `registered`, `updated`, `device` | When and on which table |

Stroke date and type, therapist and notes are not stored. Editing a patient adds a new row, so the last row is current and earlier rows are the history.

**Names:** none by default. The team should decide whether a first name may be shown, for example to greet the patient. If so, it stays only on this PC and is never exported.

## 2. Assessment battery

The battery is the nine tasks from the assessment decks, with a fixed layout and order. It takes about 15 minutes and can be split into a **motor** part and a **cognitive** part, done on different days if the patient tires.

| # | Task | Main measures | Notes |
| --- | --- | --- | --- |
| M1 | Reach map, 7 directions (every 30°) × 2 tries | Farthest valid reach per direction (mm); reach area (cm²). The workspace on the table, not scaled by arm length; clinical impairment comes from the FMA | Both arms in the baseline, then the affected arm weekly and the other arm monthly |
| M2 | Timed reach, near / middle / far | Reaction time (cue → leaving home) and movement time (leaving home → target), in ms | Two separate times: planning versus moving |
| M3 | Target accuracy, shrinking circles | Endpoint error (mm), scatter (mm), smallest circle hit on ≥ 80% of tries | |
| M4 | Pick and place a board | Lift-to-landing time; placement error (mm) | Uses the tracker's real leg-up and leg-down times. Layout (Dec 10, 2026): one target in each of the 7 directions at 70 % of the reach, in the reach check's order; the board stays where it was placed, the hand returns to the home spot, then the next target appears. Saved with `layout`; older 5-spot results are neither copied nor compared |
| M5 | Turn the board | Comfortable range clockwise and anticlockwise (°); angle error (°) | |
| M6 | Finger control, 5 pads | Correct-finger rate; extra lifts; taps per second; which fingers can take part | |
| C1 | ~~Visual search, fixed array~~ (removed Dec 11, 2026: C2 records the same measures plus squares touched) | Found and missed targets per zone (left / middle / right, near / far); time; repeated taps | Left–right difference = neglect indicator |
| C2 | Selective attention, circles among squares | Correct selections, omissions, distractors chosen | |
| C3 | Spatial sequence, lights in order | Longest sequence repeated reliably; order errors | |

**Rules that keep the numbers comparable:**

- **Fixed protocol:** the same target layouts (fixed random seed), the same order and the same instructions every time, with no difficulty changes during the assessment.
- **One practice try** per task, not scored. The ghost hand shows the movement and no text is read.
- **No prompt count:** the reach check does not count the therapist's repeated instructions; there is no on-screen demonstration either.
- **Invalid trials** (a resting hand, a tracker doubt, an interruption) are repeated and marked invalid, not counted as failures.
- **"Not yet":** a task the patient clearly cannot do ends early and is marked "not yet", not "0".
- **Context saved with each assessment:** arm, touch mode, sitting or standing, trunk setting, seat setup, time of day, device.
- **Fixed table scale, no calibration:** the screen and IR frame are fixed, so pixels map to millimetres with a constant (measured screen width 920 mm ÷ screen pixels). The scale id is stored with every session and assessment.

**Schedule:**

| When | What |
| --- | --- |
| Week 0 | Full battery **twice**, 1–3 days apart. The difference between the two runs is the patient's own measurement noise (see Insights) |
| Every week | Motor part (M1–M6) with the affected arm |
| Every 2 weeks | Cognitive part (C1–C3) |
| Every month | Reach map (M1) with the other arm, as the reference |
| Discharge | Full battery and the clinical scales |

The app shows an "assessment due" badge on the patient tile. It never forces an assessment.

### From baseline to practice: reach steps (proposed, for the team to confirm)

The measured reach is **one best effort** (the farthest of three tries). Practice asks for many repetitions at 75–80% success with good movement, so it starts **below** that maximum. The challenge then comes from three places, not from distance alone:

1. **Reaching past the old maximum:** optional stretch targets beyond 100%.
2. **Weekly re-measurement:** every percentage is recalculated from the new reach, so the targets move outward as the patient improves.
3. **Harder at the same distance:** a time limit, a smaller target, a weak direction, carrying a pegboard, or turning it, one change at a time.

| Step | Reach (% of measured reach in that direction) | Notes |
| --- | --- | --- |
| Warm-up | 50% | Start of a session, or with pain or fatigue |
| Easy | 60–70% | Near comfortable reach (75% of maximum in the implementation plan) |
| Intermediate | 80–90% | |
| Harder | 95–100% | |
| Stretch (optional) | 105–110% | Only with the trunk strapped and leaning marked by the therapist, so the extra reach comes from the arm, not from leaning. Missing a stretch target never counts as a failure |

A patient who starts catching stretch targets reliably should show a larger reach map at the next weekly assessment, which is the progress measure.

These steps differ from the reach dial in the *SITAR Training Game Implementation Plan* (50% to 100%, with bonus targets at 105%); align the two once the team agrees.

## 3. What data is stored

There are three layers. **Raw events are always kept**, so any measure can be recalculated later, for example a smoothness measure added next year.

| Layer | What | Size per session | Used for |
| --- | --- | --- | --- |
| 1. Raw events | Every touch contact (down / move / up) and board event (placed / lifted / angle), with time in ms and position in mm | About 0.5–3 MB | Recalculating measures; research; checking errors |
| 2. Trials | One line per trial: task or game, target, times, error, success, valid flag, dial steps (the fields listed in the training plan) | About 50–200 KB | Session summaries, adaptation |
| 3. Summaries | One record per session and per assessment: the measures in the tables below | A few KB | Reports, trends, export |

### Folder layout (local, on the table PC): like PLUTO and MARS

Since Dec 7, 2026 SITAR stores data the way PLUTO and MARS do (`Documents/PLUTO/data/<ID>`): **a trial is one game played**, with one row in `sessions.csv` and one raw file.

```
<user>/Documents/SITAR/   (local, never the OneDrive Documents folder)
  device.csv                     device name, screen width (mm), screen pixels, app version
  patients.csv                   patient_id, tile colour, affected arm, registered, last session, last assessment
  data/P001/
    configdata.csv               patient details (one row per edit; last row = current)
    sessions/sessions.csv        one row per game played (PLUTO's columns, see below)
    rawdata/raw-sess03-trial002-DOSA-MASTER-RIGHT.csv        that game's raw data
    rawdata/assess-sess03-reach_map-2026-12-07T10-30-15.csv  an assessment's raw data
    assessment/reach_map.csv     one row per reach check (like PLUTO's rom/WFE-rom.csv); one file per kind
    assessment/tries/2026-12-07T10-30-15-reach_map-tries.csv  that assessment's tries
    applog/2026-12-07T10-15-00-sess03-application.log         what happened in the session, one line each
```

- **Session number** (`sess03`) counts every session of the patient; it is in every file name of that session.
- **`sessions.csv`** columns: `SessionNumber, DateTime, TrialNumberDay, TrialNumberSession, TrialType (TRAIN), TrialStartTime, TrialStopTime, TrialRawDataFile, Arm, TouchMode, GameName, GameLevel, GameParameter, GameDuration, ActiveSeconds (pauses left out), EndedBy, SuccessRate, ReactionTime, MoveTime (medians, ms), CurrentTargets/Hits/Misses, CummulativeTargets/Hits/Misses (this game, this session), CurrentStar, CummulativeStars, Device, AppVersion, MmPerPx`.
- **Raw files** start with PLUTO's `:Key: value` lines (`:Device: SITAR`, `:User:`, `:Game:`, `:TrialType:`, `:TrialStartTime:`, `:Arm:`, `:Table:`, `:Units: mm, s`, ...), then one row per event: `DeviceRunTime, RowNumber, Event, TouchId, TouchX, TouchY, Contacts, GamePlayerX, GamePlayerY, GameTargetX, GameTargetY, GameTargetR, GameState, TargetNumber, HitNumber, MissNumber, Annotation, Misc`. `Event` is `TOUCH_DOWN / TOUCH_MOVE / TOUCH_UP`, `TARGET`, `HIT`, `MISS`, `STATE`, `PAUSE`, `RESUME`, `START`, `END`, `TRY` (an assessment try) or `EVENT`. Moving games (Ocean Rescue, Seed Quest) add a `STATE` row 20 times a second with the player's position. All positions in table mm.
- **Who writes what:** the shared game shell opens a trial when a level starts and closes it when the level ends, is ended or left; each game only reports `target_shown / target_hit / target_missed` (`scripts/core/session.gd`).
- **Older data** (folders beside `patients.csv`) moves to `data/<ID>` the first time the app lists the patients, and its assessments go into the new files.

CSV files open in Excel and load straight into Python or R (skip the lines starting with `:`). Every file is written through a temporary file or appended row by row, so a crash never leaves half a file. The device name is a column, so data from several tables can be merged.

### Session summary (layer 3, every session, games included)

| Measure | Why |
| --- | --- |
| Active minutes; number of repetitions per action (tap, slide, place, rotate, finger) | **Dose**: the amount of practice is the strongest known driver of motor recovery |
| Success rate per action; dial steps at the end | Shows whether training is pitched right (aim 75–80%) |
| Median movement time and endpoint error over the session | Shows progress between assessments |
| Fatigue point (repetition where movement time slowed by more than 30%) | Endurance |
| Pain and tiredness before and after | Safety; separates bad days from real decline |
| Games played and minutes per game | Engagement |

### Assessment record (layer 3)

All measures in the battery table, plus the context and table scale, and a `valid` flag per task.

### Privacy and safety

- Patient codes only; names only if the team allows them, and never exported.
- **Documents may be synced to OneDrive** on Windows: check this on the SITAR PC, so patient data does not go to the cloud.
- Backup: copy `Documents/SITAR/` to a USB drive. Cloud sync is out of scope for now.
- Follow India's Digital Personal Data Protection Act 2023 and the hospital's ethics approval: consent, purpose, and deletion on request (delete a patient = delete their folder).

## 4. Insights that show real improvement

A number only means progress if it changed **more than it varies by chance**. So every insight uses three ideas:

1. **Own baseline:** compare the patient only with themselves.
2. **Real-change threshold:** from the two week-0 runs, compute each measure's measurement noise. The *minimal detectable change*, MDC95 = 1.96 × √2 × SEM, is the smallest change that is unlikely to be noise. Until enough patients are pooled, use the patient's own test–retest difference. A change smaller than the MDC is shown as "steady", never as better or worse.
3. **Context:** a change is only interpreted alongside the dose, the pain, the trunk setting and the time since stroke.

### Core insights

| Insight | Measure | Shows |
| --- | --- | --- |
| Reach grows | Reach area (cm²) and reach per direction (mm) | Workspace of the arm; which directions improve or stay weak |
| Affected arm vs other arm | Affected ÷ other-arm ratio for reach area, movement time and accuracy (100% = equal) | Recovery towards the patient's own normal; adjusts for age and body size |
| Faster to start, faster to move | Reaction time and movement time, separately | Separates slow planning (cognitive) from slow movement (motor) |
| More precise | Endpoint error and scatter; smallest reliable target | Fine control |
| Handles real objects | Pick-and-place time and error; rotation range | Function closer to daily tasks |
| Fingers work separately | Correct-finger rate; extra lifts | Finger individuation, a key marker of hand recovery |
| Smoother sliding | Number of speed peaks per slide (fewer = smoother) | Movement quality; only used if the frame's sampling rate is good enough |
| Looks at both sides | Left vs right misses in visual search | Neglect improving |
| Attention and memory | Omissions, distractors chosen; longest sequence | Cognitive gains |
| Practice dose | Repetitions and active minutes per week | Whether enough practice happened, and the dose–response link |
| Endurance | Fatigue point (repetitions before slowing) | Stamina for daily tasks |
| Comparison with clinical scales | SITAR measures plotted against FMA-UE, ARAT and Box and Block at intake and discharge | Whether SITAR's numbers track the standard scales (validation) |

### How the insights are shown

| For | Where | What |
| --- | --- | --- |
| Patient | End of the session and the assessment, one sentence and one picture | Only good news that is real (above the MDC), in plain words: "You reached 3 cm further to the left this week." Nothing negative is shown to the patient |
| Therapist | A "Progress" screen per patient | Reach map overlay (week 0 vs now); trend line per measure, with the MDC band shaded; affected/other arm ratios; dose per week; pain and tiredness |
| Research team | CSV export | One row per assessment and one per session, with codes only, ready to compare with clinical scales |

**Flags for the therapist (never shown to the patient):**

- A real drop larger than the MDC in two assessments in a row
- Pain up 3 or more points during a session
- Less than half the planned dose in a week
- Trunk setting or seat setup changed since the last assessment, so the numbers may not compare

## 5. Touch reliability, touch modes and trunk control

### Why ghost touches happen

The IR frame does not feel the glass. It sends rows of light beams a few millimetres above the screen and reports a touch wherever beams are blocked, so **anything** in that layer counts:

| Cause | How common in stroke |
| --- | --- |
| Palm, wrist or forearm resting on the glass | Very common (fatigue, weak shoulder, leaning for support) |
| Curled fingers or knuckles near the glass | Flexor tone: the knuckles block beams before the fingertip arrives |
| Sleeve, dupatta or saree pallu over the screen | Common |
| Several touches at once | Two touches can look like four: two real points plus two "ghost" points where their beams cross, especially when the points share a beam row or column |
| A pegboard plus the hand holding it | Fingers around the board add contacts |

The frame also reports **at most 10 contacts** at once. The thresholds in `touch_guard.gd` were written for a 23-inch display; they must be measured again on the 43-inch table, in millimetres.

### Three layers against ghost touches

1. **Physical setup**
   - A padded forearm rest along the patient's edge of the table, outside the frame.
   - Sleeves rolled up and dupatta tucked away; this becomes a check-in item.
   - A marked home spot where the hand may rest between trials. Fixed (Dec 10, 2026): in the middle of the table, 90 mm from the patient's edge, the same in every assessment; it is no longer dragged. The patient sits centred in front of it.
2. **Task-aware filter**
   - **Intentional touch:** a new contact counts only if it starts after the cue, has no other contact within about 60 mm, lasts about 40 ms to 1.5 s, and lands near the target.
   - **Resting contact:** a contact that does not move for more than about 2 s is a resting hand, not a touch.
   - **Hand cluster:** several close contacts, or one wide contact, form one "hand" and are handled by the patient's touch mode.
   - **Ignore zones:** fixed areas (home pad, fixtures) never count.
3. **Kind response**
   - A resting hand during a trial pauses it, and a small hand icon asks the patient to lift.
   - The trial is marked invalid, not failed.

All numbers above are starting guesses. The **touch lab** (below) measures the real values.

### Touch modes: not every patient can point with one finger

The hand check in the assessment sets the patient's touch mode in their profile. Every trial records the mode, and results are compared only within the same mode. A change of mode (for example from "any part of the hand" to "finger") is itself a recovery milestone.

| Mode | What counts as a touch | For |
| --- | --- | --- |
| Finger | One fingertip | Good hand control |
| Any part of the hand | Fist, knuckles, side of hand or palm, grouped as one contact; its centre is the touch point | Flexor tone, no finger isolation |
| Slide | The hand slides along the glass to the target without lifting | Cannot lift the arm against gravity |
| Object | Moves a pegboard with a large knob | Can grasp but not point |

### Finger assessment set-up

With five fingertips on pads, the palm and wrist tend to drop onto the glass, and five tips in a straight line can create crossing-point ghosts.

- **Option A (try first):** the palm and wrist rest on the padded table edge **outside** the frame, and only the fingertips reach onto the glass. The pads sit at the near edge. Needs no new hardware.
- **Option B:** a small 3D-printed **palm bridge** holds the palm above the beams. Its feet touch the glass at known points, like pegboard legs, so the tracker recognises the bridge as a fixture, ignores its feet, and places the pads relative to it.
- **In both cases:** the pads sit in an **arc** that follows the natural fingertip curve, staggered so no two tips share a beam row or column. A trial starts only when exactly five steady contacts are seen.

### Trunk compensation

Leaning forward lets a patient reach far targets without better arm movement, so reach would look better than it is.

| Situation | Rule |
| --- | --- |
| **Assessment** | Sitting or standing, recorded at the check-in, and compared only like with like. When seated: same chair, same distance to the table, trunk held with a chest strap to the chair back. If the strap is not tolerated, record "trunk free" and compare only like with like |
| **Seated training** | Therapist's choice per patient, recorded each session. Trunk restraint during reaching practice has been shown to improve elbow and shoulder movement in chronic stroke (Michaelsen, Levin and colleagues), but some patients need the trunk for balance |
| **Standing training** | No restraint by default, because of balance risk. Leaning is **detected and recorded** instead. Standing sessions are never compared with seated ones |

Ways to detect leaning:

| Method | Cost | Gives |
| --- | --- | --- |
| **Geometry check** (software) | None | Dropped: arm length is no longer recorded. Leaning is marked by the therapist ("Leaned") |
| Chair-back switch (seated) | Very low | When the back leaves the chair |
| Webcam side view with pose tracking | Low | Forward shoulder movement, seated and standing; can cue "sit back" |
| Chest motion sensor | Low–medium | Trunk tilt angle, seated and standing |

If a standing restraint is wanted later: a padded chest bar or strap fixed to the table or a standing frame at chest height.

### Touch lab (built)

A recorder for raw frame contacts, used to tune the filter from real data. It opens from **Settings → touch lab**.

- **Scenarios** (each draws a fixed guide in millimetres, so recordings compare across days):
  - finger taps (the reference for real touches)
  - resting palm, fist / knuckles, side of hand, forearm resting, sleeve / cloth
  - five fingers in a line, in an arc, and with the palm on the edge (option A)
  - board + holding hand, slide paths, free
- **Output:** every contact event (down / move / up, time in ms, position in mm), saved to `user://touch_lab/<date>_<time>_<scenario>.jsonl`, plus an on-screen summary:
  - ghosts (contacts under 50 ms) and resting contacts (over 2 s)
  - most contacts at once, and whether the 10-contact limit was hit
  - median contact time and report rate
  - contacts that started in a cluster, and jitter while still
- **Report:** `python tools/touch_lab_report.py` turns all recordings into a CSV and suggests the ghost time, merge radius and resting time.
- **Files:** `games/pegboard/scenes/touch_lab.tscn`, `games/pegboard/scripts/touch_lab.gd`, tests in `tests/test_touch_lab.gd`.

### Touch lab results: first round (Nov 30, 2026)

13 recordings by one healthy adult on the SITAR table (920 mm wide, full screen). These are first values only; repeat with more people, and with patients once consent is in place.

| Finding | Data | Consequence |
| --- | --- | --- |
| **Every tap arrives twice.** Windows also sends each touch as a mouse click, and the project setting `emulate_touch_from_mouse` turns it back into a touch (index 0) at the moment of lifting | 10 copies for 12 real taps | **Bug affecting every game:** a tap can count twice. Ignore emulated touches (`event.device == InputEvent.DEVICE_ID_EMULATION`) whenever a touchscreen is present. The touch lab already does |
| The frame reports at about **58–60 Hz** (one frame every 17 ms), not 125 Hz as `touch_guard.gd` assumes | Median gap between moves | Time rules must be counted in frames of 17 ms |
| Real finger taps last **68–102 ms** | 10 real taps | A real tap is at least 4 frames long |
| **Ghost doubles** last 33–35 ms (2 frames), start 1 frame after a real contact, 22–47 mm away | 2 of 12 taps | **Ghost rule:** a contact shorter than 50 ms that starts within 40 ms of another contact, closer than 50 mm, is dropped |
| A fixed 33 mm merge radius (the current 70 px) would **merge neighbouring fingers**: the finger pads are 22 mm apart | Five-finger recordings | Replace distance-only merging with the ghost rule; never merge on finger-pad tasks |
| A **resting palm** appears as up to 9–10 contacts that flicker on and off (median 367 ms each) | Resting palm: 49 contacts in 25 s | Detect a hand as a **cluster** (3 or more contacts within about 100 mm), not by time |
| A **forearm** on the glass fills the frame's **10-contact limit** | Forearm: 83 contacts, 10 at once | Real touches can be lost. A forearm rest outside the frame is essential. At 8 or more contacts, pause the trial ("clear the table") |
| A **sleeve** is detected as up to 9 contacts | Sleeve | Sleeves rolled up stays a check-in item |
| **Five fingers:** palm on the glass gives 8–9 contacts at once (line, arc); **palm outside the frame gives exactly 5** | five_line 8, five_arc 9, five_edge 5 | **Use option A** (palm on the table edge outside the frame) for the finger test |
| Fingertips held still wobble by about **1–4 mm** | five_edge 1.3 mm, five_arc 4 mm | Endpoint errors below about 4 mm are noise |
| Board plus holding hand: up to 6 contacts (3 legs + fingers) | Board + hand | The tracker must allow the holding fingers next to a board, as it does now |

**Filter values to use** (to replace the guesses in `touch_guard.gd`):

| Rule | Value |
| --- | --- |
| Ignore emulated touches | Always, when a touchscreen is present |
| Confirm a touch | After 2 frames (35–40 ms) |
| Ghost | Shorter than 50 ms, and started within 40 ms of a contact less than 50 mm away |
| Hand cluster | 3 or more contacts within 100 mm |
| Table not clear | 8 or more contacts: pause the trial |
| Merge by distance | Off on finger-pad tasks; elsewhere only through the ghost rule |

**Implemented (Nov 30, 2026):** `scripts/shared/touch_buttons.gd` (`is_noise`, `is_finger_down`) for every game that reads touches, and `scripts/shared/touch_guard.gd` (confirm, ghost, hand cluster, busy table). `tests/test_touch_filter.gd` replays these recordings: the finger-tap recording goes from 22 touch-downs (12 real, 10 copies) to exactly 10 taps. Finger-pad tasks need their own rule: the ghost rule lets only 3 of 5 fingers through when they land together.

## 6. Implementation

All code goes in `scripts/shared/`, so every game uses the same patient, session and logging.

| File | Job |
| --- | --- |
| `session.gd` (autoload) | Current therapist, patient and session; starts and ends sessions; auto-lock |
| `patient_store.gd` | Reads and writes `patients.json`, `patient.json` and `profile.json`; creates new patients |
| `event_log.gd` | Layer 1: buffers raw touch and board events, writes `events.jsonl.gz` |
| `trial_log.gd` | Layer 2: `log_trial(dict)` for every game and assessment task |
| `summary.gd` | Layer 3: builds session and assessment summaries; computes MDC and trends |
| `table.gd` | Fixed pixel-to-mm scale |
| `scenes/ui/login.tscn`, `patient_select.tscn`, `check_in.tscn` | Login and session screens, in the calm launcher style |
| `games/assessment/` | The 9 assessment tasks as fixed-protocol scenes |
| `scenes/ui/progress.tscn` | Therapist progress screen and CSV export |

Existing games (Journey Home, Peg Match, Ocean Rescue and the others) switch from their own log files to `trial_log.gd`, so their practice counts towards the dose.

### Built so far (Dec 1, 2026)

| File | Job |
| --- | --- |
| `scripts/shared/data/store.gd` | CSV files under the local `<user>\Documents\SITAR` (not the OneDrive Documents folder) (safe writes through a temporary file, appends), `device.csv` |
| `scripts/shared/data/patient_store.gd` | Patients by ID: `configdata.csv` with history, `patients.csv` index, assessment state (needed / due / ok) |
| `scripts/shared/data/session.gd` (autoload `Session`) | Practice mode, session start and end (`sessions.csv`), raw touch log in mm (`events.csv`, flushed every second), `log_trial` (`trials.csv`), `log_event`, `save_assessment` (one results file + one tries file per assessment), minutes per game |
| `scripts/shared/data/table.gd` | Fixed mm per pixel (920 mm screen width) and scale id |
| `scripts/ui/ui_kit.gd` | Large touch controls: buttons, choices, steppers, 0–10 scale |
| `scenes/ui/launcher.tscn` + `scripts/ui/home.gd` (the main scene, **Home**) | Welcome card, patient tiles (log in by tap), **Register a patient**, the patient's menu (Play games / Assessments / Done); therapist mode (hold the logo): edit patient, practice, mm grid |
| `scenes/ui/choose_game.tscn` + `scripts/ui/choose_game.gd` | **Choose game**: the six skill cards and their game shelves (moved out of the old launcher). Back: shelf → skill cards → Home menu |
| `scenes/ui/assessments.tscn` + `scripts/ui/assessments.gd` | **Assessments**: a 3 × 3 grid of picture cards, one per assessment: name and one status line ("Last done 1 Dec 2026", "Not done yet · do this first", "· due again"). Tap a card to start it; the one that needs doing has a marigold edge; tasks not built yet are dimmed. A new patient arrives here first |
| `assets/shaders/glass_bg.gdshader` | The glass background: still slate-to-teal gradient with soft glows; panels, buttons and cards are frosted glass (`launcher_theme.tres`, `UiKit.card`) |
| `games/assessment/scenes/reach_map.tscn` + `reach_logic.gd` | Reach map (M1): touch mode, check-in, home spot, 1 practice try, 7 directions (0°, 30° … 180°) × 2 valid tries. All 14 tries in a shuffled order (saved as `order`). Each try: hold home until the line and its ±10° light beam light up, lift, touch as far out as is comfortable inside the beam and hold 1 s (a ring fills; lifting earlier = "Hold a little longer", repeated); the touch is the reach, with reaction time, movement time and hold time. Guide animations, never a target to chase: while waiting only the white circle shows, with rings shrinking into it; a finger or hand down beside it gets soft arrows leading to it, a glow on the circle and "Lift, then put your finger on the white circle" (sliding onto it does not count); once the finger rests there the line and beam sweep out once and then stay still; afterwards arrows lead back home and the try number (1, 2) shows on a gold badge. A touch outside the beam is not a wrong try and does not send the patient home: the beam glows and its edges light up until a finger rests inside (sliding in counts; sliding out while holding restarts the hold). These touches are counted per try (`outside_touches`) and do not time out the try. After the last touch a card asks the therapist "Leaned", "Redo" or "Results" (results by themselves after 6 s), and the asked touch pulses on the map. Therapist marks give feedback: "Invalid"/"Redo" shows the point being removed and says the direction will be done again (always redone, no repeat limit); "Leaned" rings the point. Hand and object mode: the centre of the hand decides "inside the beam" (judged once the hand has been down 150 ms), the home spot is 6 cm instead of 2.5 cm, the hold circle is twice as big, and the try number shows beyond the fingertips. The instruction sits at the top; the therapist's tools fan out from one gear icon (top left). Validity rules (ghost tap, table busy, resting hand, no touch in 15 s), therapist buttons (Leaned, last try invalid, skip direction, end), results with a mm table, and save. Leaning is marked by the therapist ("Leaned"); a leaned touch still counts but is left out of "arm only". No calculated trunk check |

Flow: **Home** (tap your tile) → patient menu → **Choose game** or **Assessments**. Every screen has a top-left "‹ back". In Choose game the **Assess** button (clipboard) opens Assessments and is highlighted when a reach check is due; Settings has **end session** and **mm grid**; "P001 · done" ends the session.

**Games are locked until the first reach check:** a new patient goes from their tile straight to Assessments, and the menu's Play games card stays closed until the reach check is saved. Practice mode shows the games, for demonstrations.

Tests: `tests/test_reach_assessment.gd` (CSV data files, table scale, reach measures, a full simulated reach map, "due" after 7 days) and `tests/test_login.gd` (patient tiles, long press, patient form, assessment gate, launcher link). Screenshots: `tests/capture_assessment.gd`.

Not yet: finger control (M6), the progress screen, and moving the existing games' logs into `Session.log_trial`.

### Patient profile: games set from the assessments (Dec 7, 2026)

`scripts/core/profile.gd` turns the patient's latest assessments into game settings. Games
never read assessment files; they ask the profile. Practice mode, or a patient with no
assessment yet: no change at all.

Later, the pegboard games could use the pick and place results instead of the finger reach
(carrying a board is harder than reaching).

Which games use which assessment (decided Dec 8, 2026):

| Games | Use | Not |
| --- | --- | --- |
| Memory Meadow, Melody Steps, Focus Finder (memory, attention) | Target accuracy, as below. Reach check (Dec 10): every card inside 80 % of the reach; a board that is not moves to just in front of the home spot, cards shrinking to no less than 50 mm (or the target accuracy size). Levels lock by reach, see below | |
| Quick Sums, Market Basket (numbers) | Reach check (Dec 10): the answers are round bubbles at random places between 40 % and 80 % of the reach in their direction, at every level (the level is the sum, not the arm); the right answer comes from each of five 36° sectors in turn, so every side is practised. The question is drawn smaller at the top. Bubbles 75 mm, or the target accuracy size / 90 mm whole hand if larger. Each answer's direction, distance and share of the reach are recorded with the target. No return to the home spot between questions. The bubbles float gently (at most 12 mm from their place, under 1 cm/s; placed so they still keep every rule while floating), stop once solved and while paused; a touch counts where the bubble is then. Short reach with no room to float: that question's bubbles stay still. Developer settings: "Number games: bubbles float" On/Off | |
| Listen & Discover, Connect & Draw (perception) | Target accuracy: no tap target smaller than the size the patient hits reliably; whole hand: at least 90 mm | The reach check. Their layout is part of the task |
| Ocean Rescue, Seed Quest (movement) | Reach check: litter and seeds inside a share of the reach (Easy 60 %, Medium 75 %, Hard 90 %). Timed reach: longer time limit, slower drones, longer dash warning (time to touch ÷ 1 s, ×1 to ×2) | |
| Dosa Master | Timed reach: longer cooking and serving windows | The reach check (the pans are fixed art) |
| Shape Spots (pegboard) | Reach check: spots inside the reach share | |
| Pick and place assessment | Reach check: one target per direction at 70 % of the reach | |

Cognitive games and the reach (decided Dec 10, 2026). A card the patient cannot reach would
be scored as a memory or attention error, so the levels open with the arm-only reach straight
ahead; lower levels always stay open:

| Reach ahead (arm only) | Memory Meadow | Melody Steps, Focus Finder |
| --- | --- | --- |
| under 200 mm | none by arm: "Reach under 20 cm · your therapist will decide" | none by arm |
| 200–300 mm | Discover (8 cards) | each level whose board fits inside 80 % of the reach |
| 300–385 mm | Discover, Develop (8, 12) | as above |
| 385 mm or more | all (8, 12, 16) | as above |

The bands come from the board sizes (60 mm cards, 20 % gaps, 40 mm in front of the home
spot, 80 % share); check them against real reach maps. A locked level reads "Needs more
reach"; the lock is logged (`levels_locked`). No reach check or practice mode: every level.

What the profile set is written to `GameParameter` (only what that game uses) and
`TouchMode` in `sessions.csv`. Test: `tests/test_profile.gd`.

To confirm with the team: the 1 s reference time, at most ×2 slower, the level shares.

### Cognitive assessments C1–C3 (built Dec 9, 2026)

Shared base `assessments/scripts/cognitive_task.gd`; layouts and scores in `cognitive_logic.gd`.
Scenes `visual_search.tscn`, `selective_attention.tscn`, `spatial_sequence.tscn`; test
`tests/test_cognitive_assessments.gd`; screenshots `tests/capture_cognitive.gd`.

- **Check-in:** hand used (default: the patient's better hand, since these tasks measure searching, attention and memory, not the arm), single finger or whole hand, sitting or standing. Saved as `arm` and `touch_mode`; the results go under the timepoint limb "both".
- **Fixed field:** a 640 mm wide rectangle centred across the table, 150–440 mm from the far edge, the same for every patient. Zones: left / middle / right × far / near. Items 40 mm, stones 56 mm, all from fixed seeds.
- **Touches:** contacts within 100 ms and 100 mm are one touch (finger: where the first landed; whole hand: their centre); a ghost under 50 ms beside another contact is dropped; 3+ contacts with a single finger are a resting hand (not counted); contacts beside a touch still held down belong to it; 8+ contacts: "Please clear the table". A touch counts within the item's radius + 10 mm (finger) or + 25 mm (hand).
- **No right/wrong feedback** while scored: a found item turns teal, nothing else.
- **Therapist gear:** Prompt given (counted as `prompts`), Not yet (saved as "not yet", not 0), End (the patient says they are finished).

| Task | Practice | Test | Ends | Saved |
| --- | --- | --- | --- | --- |
| C1 Visual search | one circle in the middle | 24 circles, 4 per zone | all found, 120 s, or End | found / missed per zone and side, right − left, centre of cancellation, time to the last find, repeats, strays, zone searched first |
| C2 Selective attention | one circle + one square; a square shows "Only the circles" and is tried again | 12 cream circles + 12 marigold squares, 2 + 2 per zone | all circles found, 120 s, or End | circles found, omissions, squares touched (and repeats), per zone, centre of cancellation, time, prompts, practice errors |
| C3 Spatial sequence | 2 stones, again until right (at most 3) | 9 stones; lengths 2 → 9, two fixed sequences each; stones light 1 s, 0.5 s apart | both tries wrong at one length, or 9 done | span, correct tries, total score (span × correct), order errors, incomplete tries, touches while watching, time per stone |

Choices made in building, still to confirm with the team: the field size and place, the 120 s limit,
squares in a different colour from circles (as in the assessment picture; same colour would make C2
harder), 9 stones (Corsi) rather than the picture's 5, and the better hand by default.


### Phases

| Phase | Delivers | Done when |
| --- | --- | --- |
| 0. Touch lab recordings | All scenarios recorded on the real table with 2–3 people (and later with patients, with consent); filter values chosen from the report | The touch filter values are set from data; the finger set-up (option A or B) is chosen |
| 1. Data foundation | Session autoload, patient store, therapist PIN, patient select, check-in and check-out, trial log; existing games write to it | A session with two games creates a correct patient folder |
| 2. Raw events | Raw event log in mm (fixed table scale) | Positions are in mm |
| 3. Motor assessment (M1–M6) | Fixed-protocol scenes and an assessment record | Two runs on a test user give results within the expected noise |
| 4. Cognitive assessment (C1–C3) | The three cognitive tasks | Same check |
| 5. Insights | Progress screen, MDC bands, flags, patient sentences, CSV export | The therapist can read a 4-week trend for a test patient |
| 6. Pilot | Use with clinicians on a few patients; compare with FMA-UE and ARAT | Agreed measures and thresholds |

### Tests

- `test_session.gd`: login, patient creation, check-in and check-out write the right files; practice mode writes nothing.
- `test_trial_log.gd`: every game writes valid trial lines tagged with patient and session.
- `test_assessment.gd`: each task runs to the end with simulated touches; the same seed gives the same layout.
- `test_summary.gd`: MDC and trend maths on known data; a change below the MDC is reported as "steady".

## Decisions needed from the team

- [x] Patient codes only (patient taps their tile; no names stored)
- [x] Therapist mode: hold the logo, no PIN. First assessment mandatory; after 7 days shown as due, optional
- [ ] Which clinical scales are recorded (FMA-UE, ARAT, Box and Block, MoCA)?
- [ ] Assessment schedule: is weekly motor and fortnightly cognitive right?
- [ ] Is the week-0 repeat baseline (two runs) acceptable to the clinical team?
- [ ] Who may export data, and where exports go (USB, hospital server)?
- [ ] Ethics approval and consent wording for storing data
- [ ] Trunk: chest strap for every seated assessment? For standing, no restraint (detect and record), or a chest bar?
- [ ] Finger set-up: palm outside the frame (option A) is recommended. The first touch lab round gave exactly 5 contacts this way, against 8–9 with the palm on the glass
