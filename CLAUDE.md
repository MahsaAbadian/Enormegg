# Enormegg — protect the giant egg (Muwa prototype)

A small standalone prototype that tests one idea before it goes into the full game Muwa:
a giant egg has fallen into a garden, and the player shelters it from the weather.
Keep it small and clean.

Audience: girls aged 10–12, on iPad, landscape, touch only.

## Project rules

- Godot 4 (currently 4.7.2 stable), GDScript, 2D only.
- iPad landscape, base viewport 2048x1536, stretch mode `canvas_items`, aspect `expand`.
- Work in the four steps below. After each step, STOP, explain how to test it, and wait
  for the OK before starting the next.
- Never add features beyond the current step. Ask before adding plugins or dependencies.
- All tuning lives in JSON data files, not in code: materials, weather, slot positions,
  thresholds, colours, timings.
- Art lives in `res://art/<set>/<name>.png` and is placed via `res://art/layout.json`.
  The active set is chosen by `"art_set"` in `res://data/settings.json`. Replacing a PNG
  must be enough to change the art, whatever its pixel size. Switching sets must change
  all the art without touching code. Only the `vector` set exists for now.
- Losing (approved change): 5 hearts. Unhappy too long = a mistake: the egg dozes off,
  a heart is lost; the progress bar keeps its place (it only pauses while the egg dozes). On the last heart the egg cracks apart
  (game over) and a picture-only play-again button starts a new round. No words.
- No text instructions on screen. The egg's reactions are the main guide, helped by
  picture-only signs: the needs bar and the progress bar's thought bubble (approved
  change). (The developer debug panel is the only exception.)

## Out of scope

Story, Mimu, a player character, AI, collecting materials around the garden, menus,
saving progress between sessions. (Exception, approved: the picture-only baby maker
after the hatch.)

## Steps

1. The garden and the egg's feelings (warmth, dryness, steadiness shown only through
   reactions; placeholder sounds; debug panel with sliders). Each value has an ideal
   range in egg.json: too low and too high are both unhappy, with different reactions.
   The egg is happy only when all three are in range. Approved change: there is no
   "too dry" either (dryness ranges go up to 100). There is no
   "too still" (steadiness ranges go up to 100; calm is never bad, since it can't be
   shown in a meaningful way). Only too wobbly counts.
2. The tray and building (materials.json, slots in layout.json, drag/snap/return).
   Slot kinds: roof, wall, bedding (stacks up to 3), anchor, tie, wedge, lantern. While dragging,
   every slot the item fits glows softly and the nearest glows brightly. Letting go
   anywhere other than a slot sends the item back to the tray. Placing things doesn't
   change the egg yet (that's Step 3). `tray_mode` in settings.json: "all" (default now, everything from the start) or "staged".
3. Weather and its effect on the egg (weather.json phases, shelter maths, blow-aways).
   Each value drifts toward a target: air value from the phase plus what's built.
   Wind comes from the left (left wall blocks it, right wall a little). The roof leaks
   when its waterproof is below the rain's strength, and drops fall onto the egg.
   Materials that soak get wet in rain and give no warmth while wet. Strong gusts blow
   loose items (needs_anchor, slot not anchored) back to the tray; bedding is sheltered.
   If a rain spell ends with the egg unhappy, a pause plays and the rain comes back.
   Phases loop. The debug panel's "rain reaching egg" toggle is gone; it has the phase,
   skip, pause, targets and leak instead.
4. Success, hints, staged tray mode, hidden reset, per-session JSON logs in user://.
   (Success has since changed: see "Progress bar" below.) Originally: happy through a whole rain spell (light + heavy; short dips under
   grace_seconds forgiven) -> gold glow, louder hum, sparkles, then clear_night
   (weather.json "success"). Hint: after hint_after_seconds idle, the tray item that
   fixes the egg's worst shortfall wiggles (build.json); nothing wiggles for too hot /
   too dry, since those are fixed by taking things away. Staged groups are in
   materials.json "staged" (crate comes with the wind, lantern at dusk). Reset: hold the
   faint corner button for reset_hold_seconds. Logs: user://logs/session_<time>.json,
   path shown in the debug panel.

After step 4 (approved change): things rest on each other. The roof needs both walls
(`rests_on` in layout.json) except the umbrella (`stands_alone` in materials.json), which
stands on its own pole. The rope goes in the `roof_tie` slot on top of a roof and holds
it against gusts. Take a wall away and the roof slides off; take the roof away and the
rope comes too ("fell_off" in the log). Hints follow: a wall before a tarp roof, the rope
for a loose roof, a stone for a loose wall.

Walls look like what they are (approved change): crates and straw bales are drawn as
stacks that stand on their own; a blanket or tarp wall is a sheet draped over a stick,
with two flat corners on the grass. Stones only go on those corners (`holds` in
layout.json: a stone spot only takes a stone while its wall needs holding down), and a
sheet wall needs both (`anchors_needed` 2). Take the wall away and its stones come back
too. `needs_anchor` can be a list of slot kinds: straw only needs tying as a roof.

Random weather (approved change, replaces the fixed day and the rain-spell success):
after the "chilly" opening (20 s, a bit cold so the egg wants bedding straight away,
start warmth 60 in egg.json) a random phase comes every seconds_min-seconds_max seconds
(now 20-32), by weight, never the same twice in a row ("order": "random" in weather.json;
"list" plays them in order). Phase names are weather only: chilly, hot_sun, breeze,
gusts, cold_snap, drizzle, storm, clear. The old rain repeat is gone.

Every weather change needs a change (approved change): with "needs_a_change" on, the next
phase is picked only from phases the shelter as it is can't handle (Climate.would_upset:
a value would end up more than "needs_change_margin" outside its range, gusts at full
strength). Climate.targets_for() is the one place the shelter maths lives. Sun: hot_sun
beats down on an open hollow ("open_sun_heat_per_point"); under a roof its "sun_heat"
counts instead (umbrella shade -3, tarp traps heat +8, materials.json), so the umbrella is
for sun and the tarp for storms. Checked for all three kinds: every phase has a shelter
that handles it, and no shelter handles every phase.

Clear feedback (approved change): one big sign per problem (egg.json "feelings"): cold =
shivers, snowflakes, frost, blue; hot = sweat drops fly off, red, heat lines, panting;
wet = drips and a puddle on the lawn in front of the hollow; wobbly = rocking hard. The
needs bar (scripts/needs_bar.gd, layout.json "needs") in the top-right shows warm / dry /
steady as tracks with a green comfy zone (the kind's ideal range) and a dot; out of the
zone the dot turns red and the picture wiggles. When the progress bar stops, a round
thought bubble pops out under its little egg with the worst problem's picture
(Egg.problem(); bubble_cold / _hot / _wet / _wobbly; layout.json "timeline_bubble").

Time passing (approved change): no clock on screen; the sun crosses the sky, sets, and a
crescent moon rises (scripts/sky_clock.gd, "clock" in weather.json, "sky_path"/"sun"/
"moon" in layout.json). Time runs on its own (from 10:00, 0.04 hours a second) and tints
the sky for dusk and night on top of the weather's tint. At the hatch it hurries to a
sunrise (the hatch phase's "hours"). The debug panel shows the time.

Progress bar (approved change): a plain bar along the top, no weather pictures
(scripts/timeline.gd, "timeline" in weather.json, "timeline_*" in layout.json). It fills
while the egg is happy (happiness at least 0.6) and holds still when it isn't; 120 s of
happy time fill it. A little egg rides the front (bobbing while it fills) toward a
cracked egg at the end. Full bar = success: the egg celebrates, the weather clears, and
the egg hatches. As soon as the hatch starts the stage clears: the shelter lifts away
(Builder.sweep_away), the tray, hearts, needs bar and progress bar fade, so only the egg
and then the baby are left.

Baby maker tabs (approved change): colour, pattern, eyes, hat. The head piece tab
(ears / tuft / fin...) was removed: the shell hat hid it, so changes didn't show.

Wind you can see (approved change): wind lines that reach the left wall stop and puff out
there (only the share that gets past it, climate.wind_inside, carries on; lines above the
wall blow over). The egg leans away from the wind that reaches it and sways, harder in
gusts ("wind_push" in egg.json); behind a good wall it stands still.

Baby maker (approved change): 2.5 s after the baby is out, a picture-only maker slides up
where the tray was (scripts/baby_maker.gd, data/baby.json, layout.json "maker_*"). The
baby climbs onto the shell's rim; tabs for colour, head piece, pattern, eyes and hat show
little copies of the baby wearing each option; tapping one puts it on the baby (it hops),
the big tick closes the maker. Logged as "baby_look". The tray now starts with everything
(tray_mode "all").

Mistakes, hearts and game over (approved change): if happiness stays under 0.2 for 30 s
the egg dozes off (dims, z's float up, sigh, sky fades) (scripts/try_again.gd,
"try_again" in egg.json). A heart pops and goes grey (the progress bar keeps its place;
it was emptied before, but that was confusing: `setback` 0)
(scripts/lives.gd, layout.json "lives"), the weather turns clear, the egg wakes with a
stretch at its start values, the shelter stays, and a hint wiggles soon after. When the
5th heart goes the egg doesn't wake: it shakes, cracks three times and falls apart
(hatching.break_egg) and a big play-again button (its own CanvasLayer, so the dark sky
doesn't dim it) reloads the round with the same kind of egg. Debug panel has "doze off".
Logged as "try_again" and "game_over".

Cuter baby (approved change): the baby is rounder and fluffier, with bigger sparkly eyes,
a smaller beak, bigger cheeks and little feet (baby_feet.png). The hatch: the top lifts
like a lid, the baby peeks out, blinks twice, peeps and looks around, then wiggles free
while the top flies up and lands as a hat, stretches its wings and does a happy wiggle
("peek_*", "look_degrees", "wiggle_degrees", "peep_pitch" in egg.json hatch).

Egg kinds and the next-egg picker (approved change): each round is one creature's egg
(egg.json "kinds"): fluffle (cream egg, lilac baby, the original needs),
puddle (blue egg with drops, sky-blue baby: copes with wet, hates wind,
likes it cooler) and ember (peach egg, peach baby: wants it warm, minds the
wet more, doesn't mind wind). A kind
sets the egg art, the ideal ranges and the baby's starting look (Data.set_egg_kind;
Data.egg_kind survives reloads). After the baby maker closes, the whole screen becomes the
pick-your-next-egg page (scripts/egg_picker.gd, layout.json "picker"): a soft sky, the
three big eggs dropping into nests, a picture under each of what it copes with best
("picker_icon" per kind), and a ring that pings round each egg in turn; tapping one fades to
white and the next round starts with that egg falling from the sky (egg.json
"fall_seconds"). Frost is measured from each kind's comfy range ("frost_below_ideal").
Logged as "next_egg"; "session_start" has the egg kind.

Stones always have a job (approved change): two "wedge" spots at the egg's foot take
stones; each adds steadiness ("wedge_steadiness_each" in weather.json) and together they
make the wind lean the egg less ("wedges_hold" in egg.json). Hints suggest a stone for a
wobbly egg when no wall is missing. Tray items with nowhere to go right now are faded
("tray_no_place_alpha" in build.json), e.g. the rope before there's a roof. Frost now
starts just under the comfortable warmth (below 50, full at 25) so a cold egg shows it.

The ending (approved change): `start_after_success` seconds after success (the bar is full) the egg hatches
("hatch" in egg.json, scripts/hatching.gd). The egg calms, wobbles and cracks three
times, the top pops off and lands on the baby's head as a hat, and the weather moves to
a calm sunrise and stays (weather.json "hatch_phase"). The baby (an original lilac
fluff-ball, not Mimu) bobs, blinks, flaps, hops now and then and hops when tapped.
Debug panel has "hatch now". Logged as "hatch_start" and "hatched".

## Layout of the project

```
data/settings.json      art set, debug toggle key, tray_mode (all/staged), log interval
data/egg.json           every number behind the egg's reactions
data/materials.json     tray materials: start count, slot kinds, properties
data/build.json         drag/snap timings, glow colours, tray badge font
data/weather.json       phases, rain repeat, shelter maths numbers, rain/wind visuals
art/layout.json         where each art piece goes, in 2048x1536 space
art/<set>/*.png         art for one set (vector = generated placeholders)
audio/*.wav             placeholder sounds (chirp, hum, wind, rain, creak, sigh, crack, pop, tweet); .ogg/.mp3 also work
scripts/data.gd         autoload "Data": loads JSON, finds art and sounds
scripts/egg_state.gd    the three hidden values (0–100), owned by code
scripts/egg.gd          turns the values into reactions
scripts/shelter.gd      what sits in each slot (bookkeeping only)
scripts/tray.gd         the tray: icons, counts left
scripts/builder.gd      drag, glow, snap, return to tray; wet tint, wobble, blow-aways
scripts/weather.gd      phase timeline, gusts, sky tint, rain, wind lines, ambience
scripts/climate.gd      the shelter maths: targets, leaks, wetness, which items blow away
scripts/hints.gd        idle timer and choosing the most helpful tray item
scripts/reset_button.gd hidden long-press reset in the corner
scripts/session_log.gd  per-session JSON log in user://logs/
scripts/hatching.gd     the ending: cracks, shell pops, the baby and its idle moves
scripts/sky_clock.gd    the sun and moon crossing the sky to show time passing
scripts/timeline.gd     the progress bar along the top
scripts/baby_look.gd    the baby built from layers, so its look can change
scripts/baby_maker.gd   the picture-only maker that slides up after the hatch
scripts/try_again.gd    mistakes (the egg dozes off), lives and game over
scripts/lives.gd        the hearts in the top-left corner
scripts/egg_picker.gd   the full-screen next-egg picker after a round
scripts/needs_bar.gd    the egg's needs (warm / dry / steady) in the top-right corner
data/baby.json          the baby's colours and options, maker timings
scripts/debug_panel.gd  developer panel (F1 or three-finger tap)
shaders/egg.gdshader    shell tint and creeping frost
tools/make_art.py       draws the vector art set (python3 + Pillow, dev only)
tools/make_sounds.py    makes the placeholder sounds (python3 stdlib, dev only)
```

## Art conventions

- `layout.json` entries: `pos` (centre point in 2048x1536 space), `height` or `width`
  (target size in base pixels), `anchor` (which point of the image sits on `pos`,
  0–1 in each axis). The code scales by target size, so PNG pixel size doesn't matter.
- Crop replacement art tightly; the target size applies to the whole PNG.
- Slots in `layout.json` use a box instead: `pos`, `size` [w, h], `anchor`, plus `kind`,
  `z` (drawing order), for bedding `capacity`, `stack_step` and `sheltered`, for
  roof/walls `anchored_by` (the slots that hold them: the rope tie for the roof, anchor
  points for walls) with `anchors_needed` (default 1), and `rests_on` (slots that must be
  filled first). `holds` (on a stone spot) names the wall it holds: it only takes a stone
  while that wall has something needing it. `drop_box` sets where you drop, see the glow and tap, when the art is
  bigger than that (the rope's guy lines); `art_box` gives one material its own art box
  (the umbrella's pole reaches the ground, sheet walls are wider). A material is fitted inside the box keeping its shape.
- Each material has `<id>.png` (tray icon and drag image). Optional `<id>_<slot kind>.png`
  (e.g. `tarp_roof.png`, `blanket_wall.png`) is used when it sits in that kind of slot;
  otherwise `<id>.png` is used there too.
- The background is scaled to cover the whole visible screen, so make it wider than
  4:3 (the vector one is 2732x1536) and keep important things in the middle 2048px.
- `egg_top.png`, `egg_bottom.png` and `crack_1..3.png` are drawn on the same canvas
  as `egg.png` (same shape, any size) so they line up with it. The baby is layers on
  one shared canvas: `baby_body.png` (white, tinted by the chosen colour), `baby_belly`,
  `baby_face`, `baby_eyes_<id>` + `baby_eyes_blink`, `baby_pattern_<id>` (white, tinted darker); hats
  `baby_hat_<id>.png` on their own canvas; `hatchling_wing.png` (white, left wing,
  mirrored), `baby_feet.png`. Maker art: `maker_panel`, `maker_tab_<category>`,
  `maker_select`, `maker_done`. Egg kinds: `egg_<art>.png`, `egg_top_<art>.png`,
  `egg_bottom_<art>.png` (same canvas as egg.png; the cracks are shared). Hearts:
  `life_heart.png`, `life_heart_empty.png`; `play_again.png`; `zzz.png`.
- Regenerate the vector set with `python3 tools/make_art.py` from the project root.
