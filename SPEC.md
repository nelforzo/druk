# druk — Game Specification

Status: Draft 1 (approved pillars, implementation not started)
Engine: Godot 4.8
Art pipeline: Blender 5.3.1 `bpy` scripts → glTF (`.glb`)
Targets: desktop (Windows/macOS/Linux keyboard+mouse) and mobile (iOS/Android touch)

---

## 1. Concept

A low-poly, PS1-era-inspired third-person survival-action puzzle game.

The player is an ordinary civilian living in a quiet Japanese residential neighborhood. The game opens inside the player's small Japanese home. After solving a short in-house puzzle chain and getting the front door open, the player steps out onto the street, where the neighborhood itself becomes the next space to explore.

There are no firearms in the setting and none in the game. The protagonist is not a fighter; combat is limited, improvised, and usually avoidable.

### Pillars

1. **Everyday place, uneasy mood** — mundane Japanese domestic and neighborhood spaces rendered low-poly with warm, limited palettes, darkness, and fog for tension.
2. **Look, collect, connect** — progression comes from observing the environment, finding items, and solving physical/environmental puzzles.
3. **Small person, small tools** — no guns, no superpowers. Improvised tools, stealth, and distance.
4. **Hand-authored place** — rooms and streets are deliberate, readable spaces, not procedural endless tracks.

---

## 2. Setting and tone

- **Location:** a regular Japanese residential neighborhood (houses, low walls, narrow streets, alleys, small shops/vending machines, utility poles, bicycle parking).
- **Opening space:** the protagonist's own small Japanese home.
- **Tone:** quiet, domestic, slightly oppressive; isolation and unease rather than gore or military action.
- **Time/atmosphere:** late evening / overcast; low light, fog and limited draw distance (also a performance win on mobile).

### Protagonist

- Ordinary civilian. No firearms training, no combat background.
- Standard human movement: walk, jog, interact, use improvised melee tools, brace/block, dodge or pull away.

---

## 3. Camera and controls

### Camera

- **First-person camera** at head height, free mouse-look with pitch clamping.
- Movement is relative to camera yaw; interaction is aimed with the camera forward direction.
- On mobile: drag on the right side of the screen to look around.

### Controls (simple by design)

| Action | Desktop | Touch |
|---|---|---|
| Move | WASD / arrow keys | left virtual stick (or tap-to-move) |
| Camera | Mouse | drag anywhere on the right side |
| Jump | Space | jump button |
| Crouch (toggle) | C | crouch button |
| Interact / pick up | E / Enter | context button |
| Use / attack with held tool | Left click / J | action button |
| Sprint | Shift | on stick edge / sprint button |
| Dodge / pull away | Left Ctrl (tap) | dodge button |
| Inventory / examine | Tab / I | menu button |
| Pause | Esc | pause button |

Contextual prompts appear near the character when something is interactable. Touch buttons are minimal and hide/show based on context.

---

## 4. Core loop

1. **Explore** a room or street segment.
2. **Observe and collect** items and clues.
3. **Unlock / inspect / combine / use** to solve a puzzle or open a path.
4. **Handle danger** — avoid, distract, distract-and-slip-past, or strike with an improvised tool.
5. **Advance** to the next space (e.g., home → street → neighboring area).

---

## 5. Systems

### 5.1 Inventory

- Small item list with icons, names, and descriptions.
- Examine items for clues; combine select items into tools.
- Use selected item on interactables (doors, locks, switches, containers).
- No weapon slots in the firearm sense; improvised tools have durability and break.

### 5.2 Interactables

- Doors (locked, jammed, blocked), windows, locks, switches, breakers, drawers/cabinets, notes/objects to inspect, keys.
- Data-driven: each interactable declares required item/state and resulting state change.

### 5.3 Puzzles

- Environmental and physical: find key, restore power, open a jammed door, align/sequence objects, use a tool on a blocked route.
- Every puzzle must be solvable from information and items available in the same space or earlier.
- State machines stored per level, persisted in save data.

### 5.4 Combat (limited)

- **No firearms.**
- Improvised melee tools only (e.g., umbrella, kitchen knife, frying pan, broom, chair leg). Low damage, limited durability.
- Enemies are threatening but avoidable; player can stagger, block/brace, and pull away.
- Stamina governs sprinting, dodging, and swinging; exhaustion is dangerous.
- Combat is intentionally not the primary verb. Most encounters should be survivable through observation, timing, distraction, or avoidance.

### 5.5 Enemies

- Small number of enemy types; slow, readable, low-poly.
- Basic perception (sight/hearing), patrol and investigate states, chase, attack.
- One enemy type in the first vertical slice.

### 5.6 Health, damage, healing

- Small health pool with a few healing items found in the environment.
- Damage feedback (screen flash, limp/slow briefly), no regenerating health.
- Death returns the player to the last checkpoint with a brief loading fade.

### 5.7 Save / checkpoints

- Automatic checkpoints at area transitions and major puzzle completions.
- Single save slot (plus "new game").
- Persisted: current area, player position, inventory, puzzle/interactable states, health.

---

## 6. Vertical slice (first playable)

The goal is a small, complete proof of the concept, not a full game.

### 6.1 Spaces

1. **Small Japanese home** (indoor, several compact connected spaces):
   - genkan (entryway with shoe cabinet)
   - short hallway / stairs
   - living-dining room with kitchen counter
   - small bedroom
   - bathroom / toilet / storage closet
2. **Neighborhood street** (outdoor segment immediately outside the home):
   - narrow residential street, low walls/fences, neighboring façades, utility poles, bicycles, vending machine, alley opening.

### 6.2 Slice content

- **One puzzle chain** in the home that ends with opening the front door:
  - e.g., find a key/tool → regain something needed (flashlight or breaker/fuse) → open a jammed/locked interior path → unlock front door.
- **One item combination or tool use.**
- **One enemy encounter** in the home or at the transition to the street, teachable and avoidable or beatable with one improvised tool.
- **One checkpoint** at the home→street transition.
- **End of slice:** player steps onto the street; short mood beat and "to be continued" / slice end screen.
- Target playtime: 10–15 minutes.

### 6.3 Explicitly out of scope for the slice

- Full neighborhood, multiple streets, shops, story arcs, multiple enemy types, bosses, cutscenes/cinematics, dialogue system, multiple saves, localization, controller remapping, app-store packaging.

---

## 7. Art direction

- **Low-poly, PS1/classic survival-horror flavor:** low poly counts, chunky silhouettes, small tiled textures (64–256 px), nearest-neighbor filtering, limited warm/desaturated palette, fog and limited draw distance.
- **Consistent scale/axes:** metric units, 1 unit = 1 m, Y-up in Godot; Blender export with +Y up and correct scale.
- **Modular kit:** floors, walls, doorframes, doors, windows, stairs, basic furniture and street props built as reusable glTF pieces.
- **Blender pipeline:** procedural `bpy` scripts in `tools/blender/` generate models and export `.glb` into `assets/models/`. Scripts are version-controlled; generated binaries are regenerable.
- Hero character and any charm-critical props can be refined manually in Blender and re-exported.

---

## 8. Technical specification

### 8.1 Engine and project layout

```
druk/
  project.godot
  README.md
  SPEC.md
  scenes/
    main.tscn
    player/player.tscn
    levels/home.tscn
    levels/street.tscn
    enemies/
    ui/
  scripts/
    player/
    systems/        # inventory, interactables, puzzles, save, combat
    enemies/
    ui/
  assets/
    models/         # generated .glb from Blender
    textures/
    audio/
  tools/
    blender/        # bpy generation scripts
  tests/
```

### 8.2 Implementation notes

- Godot 4.8, GDScript (typed where practical), GL Compatibility or Mobile renderer chosen per target; Forward+ acceptable for desktop testing.
- Character: `CharacterBody3D` with a follow camera rig (`SpringArm3D` or equivalent collision-aware boom).
- Interaction: area/raycast detection with a centralized interaction prompt and context action.
- Data-driven levels: interactable/puzzle definitions in scene nodes with exported properties or small resource files.
- Save system: JSON save file in `user://`, versioned schema.
- Input: Godot input actions for desktop; on-screen touch controls layer that only appears on touch devices.
- Performance targets: 60 fps on desktop, 30+ fps on recent phones; keep draw calls, texture sizes, poly counts and shadow usage modest; fog/limited draw distance are part of the look and budget.

---

## 9. Milestones

- **M0 — Spec & skeleton:** repo docs committed, Godot project boots to an empty test scene, input map and folder layout in place.
- **M1 — Player & camera:** first-person character controller (walk/jog/sprint/dodge/interact), mouse/touch look, works with keyboard/mouse and touch.
- **M2 — Home greybox & interaction:** greyboxed home spaces, interactables (doors, containers, pickups), inventory and examine UI, save/checkpoint.
- **M3 — Puzzle chain & enemy:** full home puzzle chain, one enemy with patrol/investigate/chase/attack, improvised melee tool and stamina/health.
- **M4 — Street & slice polish:** street segment, home→street transition checkpoint, art pass (Blender kit + textures), audio, slice end screen.
- **M5 — Mobile pass:** touch controls polish, performance profiling, export check.

---

## 10. Decisions locked

- Engine: **Godot 4.8**; modeling: **Blender 5.3.1 via scripted `bpy`**, manual refinement allowed.
- Camera: **first-person**.
- Combat: **limited, improvised melee only; no firearms**.
- Setting: **regular Japanese residential neighborhood**; protagonist is an ordinary civilian.
- Opening: **small Japanese home**, then **out to the street**.
- Art: **low-poly PS1/classic survival-horror inspired**.
- First deliverable: **vertical slice** as described above.
