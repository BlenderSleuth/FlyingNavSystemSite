# Quick Start 2.0: outline and shot list

Planning notes for rewriting `../docs/start.md`. You write the copy. Git ignores this file locally (through
`.git/info/exclude`), as it does `V2_DOCS_CHECKLIST.md`.

## What changes from V1, and why

| V1 | 2.0 plan | Why |
|---|---|---|
| Starts from the Flying template | Start from the **Third Person** template | UE5 doesn't appear to ship a Flying template (**check this**). A walking player is also easier to watch than V1's spaceship, so V1's step 13 (swap to a `DefaultPawn`) is no longer needed. |
| Creates a Recast agent, then says "we won't use it" | **Uses** the Recast agent for the player character | Real projects mix walking and flying. In 2.0, a template character can get Flying navigation by mistake (MIG, "Flying and Recast agents"). The tutorial should teach the fix. |
| "One octree… must be a cube… centred on the bounds" callout | Callout on the **chunk grid** | The V1 statement is now wrong. |
| Turns off **Allow Partial Path** on Move To | Keep, and explain it with 2.0's rules | The query's flag now overrides the navigation data's setting, and a goal inside geometry fails rather than returning a partial path (MIG, "Partial paths"). |
| Ends after the AI follows you | Adds a short **Part 4: going further** | It's the "slightly further" you asked for: path smoothing and a first look at query settings. Each item is one or two steps. |

Length target: V1 had 13 steps over two parts. The plan below has 14 steps over four parts. Parts 1–3 are a little
shorter than V1's equivalent, which leaves room for Part 4.

---

## Outline

### Before you start (short, not a numbered step)

- Engine versions and platforms (whatever section 0 of the checklist decides).
- Install from **Fab** (Library → Install to Engine). Replaces V1's "Download" section and its Marketplace button.
- 1.x users: link to **Upgrading from 1.x**, because this tutorial assumes a fresh project.

### Part 1: Set up the project

**Step 1. Create a project and enable the plugin**
- Third Person template, Blueprint.
- Edit → Plugins → search "Flying" → enable → restart.
- 📷 `01-new-project.png`: the project browser with Third Person selected.
- 📷 `02-enable-plugin.png`: the Plugins window showing Flying Navigation System **2.0.0**. The version number matters
  for people who also have 1.x installed.

**Step 2. Add a Flying agent alongside the default Recast agent**
- Project Settings → Navigation System → Agents → Supported Agents.
- Agent 0: Recast (for the character). Agent 1: Flying, with **Preferred Nav Data** = `FlyingNavigationData`. Name it
  `FlyingAgent`.
- Keep the V1 warning about **Default Agent Name** (valid name or None).
- Keep the V1 `Nav Data Class` vs `Preferred Nav Data` callout if it still holds in 5.8.
- 📷 `03-agents.png`: both agents expanded, with Preferred Nav Data visible.

**Step 3. Keep the player character on Recast**
- The new step. Without it, Unreal picks the agent by size, and the character can end up walking Flying paths (MIG).
- Pick one setup to teach. Suggestion: **Preferred Nav Data = `RecastNavMesh`** on the character's **Character
  Movement → Nav Movement → Nav Agent Props**, because it works on every engine version.
- Callout: on 5.8 and later, **Can Fly** on the Flying agent and the flying pawns is the alternative. Link to the
  Agents guide.
- 📷 `04-character-nav-props.png`: `BP_ThirdPersonCharacter`'s Character Movement, Nav Agent Props expanded.

### Part 2: Build the navigation

**Step 4. Add a Nav Mesh Bounds Volume**
- Place it from the Place Actors panel. A `FlyingNavigationData-FlyingAgent` actor and a `RecastNavMesh-…` actor appear.
- Keep the V1 "If you can't find it" callout: reload the level, check the Supported Agents masks.
- 📷 `05-bounds-and-actors.png`: the Outliner showing both navigation data actors.

**Step 5. Size the bounds**
- Scale the volume to cover the level, with plenty of height for flying.
- **Replace the V1 callout** with one on the chunk grid: navigation is built in cubes on a grid fixed to the world
  origin. Their size comes from **World Settings → Navigation Data Chunk Grid Size**. Moving or resizing the bounds
  doesn't shift the voxels. Only geometry inside the bounds counts. Link to Level streaming for the details.
- 📷 `06-bounds-sized.png`: the template level with the volume covering it.

**Step 6. Build and look at the octree**
- Build → Build Paths, or **Rebuild Navigation Data** on the `FlyingNavigationData` actor.
- Show and hide the voxels with **P** (the Navigation show flag).
- Mention **Max Detail Size**: smaller means more detail and a slower build. Say what the default is.
- Callout: geometry changes don't rebuild Flying navigation automatically. Rebuild after editing the level (MIG,
  BETA). People will hit this in their first five minutes.
- 📷 `07-octree-built.png`: blocked voxels over the template level.
- 📷 `08-max-detail-size.png`: the Details panel, Generation category.

**Step 7. Stop the player blocking navigation**
- Same idea as V1 step 6. Here it's the character's capsule and mesh, not the spaceship. **Check** whether the Third
  Person character actually blocks Flying voxels (pawns usually don't affect navigation by default). Keep or drop the
  step depending on what you see.
- If it applies: turn off **Can Ever Affect Navigation** and rebuild.

### Part 3: Build a flying AI

Asset list, same as V1 but named for 2.0: `AIC_Follower`, `BB_Follower`, `BT_Follower`, `BP_FlyingFollower`.

**Step 8. Create the assets**
- 📷 `09-assets.png`: the content folder with the four assets.

**Step 9. Make the pawn**
- A Pawn with a few static meshes, each with **Can Ever Affect Navigation** off.
- Add **FloatingPawnMovement**. Set **Nav Movement → Nav Agent Props → Preferred Nav Data** = `FlyingNavigationData`.
- Callout (new in 2.0): this is also what stops the `Looking for NavData using invalid FNavAgentProperties` warning,
  because a movement component added in Blueprint has no agent size when the controller possesses the pawn (MIG).
- Set **AI Controller Class**, **Auto Possess AI** = Placed in World or Spawned, and the Use Controller Rotation
  options (V1 step 10).
- 📷 `10-pawn-components.png`: the components panel.
- 📷 `11-pawn-nav-props.png`: FloatingPawnMovement's Nav Agent Props.

**Step 10. Blackboard and controller**
- `TargetActor` key (Object, base class Actor).
- On Begin Play in the controller: Use Blackboard, set TargetActor to the player pawn, Run Behavior Tree. Keep V1's
  copy-pasteable Blueprint text, regenerated from 5.8 (the V1 node text is from UE4 and may not paste cleanly).
- 📷 `12-blackboard.png`, 📷 `13-controller-graph.png`

**Step 11. Behavior tree**
- Sequence → Wait → Move To (TargetActor).
- The V1 "same Move To node as walking AI" callout still works and is a good selling point.
- **Allow Partial Path** off, with the 2.0 explanation (see the table above). The player stands on the floor. Mention
  that the goal is moved to the free voxel above the floor automatically (MIG "Voxel grid and clearance"), so this
  works without extra setup.
- 📷 `14-behavior-tree.png`, 📷 `15-move-to-details.png`

**Step 12. Play**
- Place the pawn and press Play. It follows you around and over obstacles.
- Keep the debug path drawing callout: **Draw Debug Paths** on the navigation data (editor only).
- 📷 `16-playing.png`: the drone chasing the character, with a debug path visible. A short GIF or video would be
  better if you want one on the page.

### Part 4: Going further (new; keep it short)

**Step 13. Smooth the path**
- On the `FlyingNavigationData` actor: **Default Query Settings → Smooth Path**, then **Smooth Path Sample Length**.
- 2.0 detail worth one sentence: where the curve would hit geometry, that stretch stays straight.
- 📷 `17-smooth-before-after.png`: one image, the same path unsmoothed and smoothed.

**Step 14. Try the pathfinding algorithms**
- **Pathfinding Algorithm**: A*, Theta*, Lazy Theta* (the default). One line on each, then link to Benchmarks.
- Optional third item: per-pawn settings with the **Flying Object Interface** (implement `GetPathfindingQuerySettings`
  on `BP_FlyingFollower`). This is the natural next idea, but it adds a Blueprint interface step. **Your call** whether
  it's here or in Usage.

### Where to next?

Link to the pages users need next. These are the 2.0 site-map pages:

- Agents: Flying and Recast
- Async pathfinding (the Blueprint path nodes, for when you don't want a behavior tree)
- Level streaming and World Partition
- Navigation data settings
- Troubleshooting

---

## Shot list summary

Put new images in `docs/images/quickstart/` so they don't mix with V1's `quickstart*.png`. Delete the old ones once
the page no longer uses them.

| # | File | Shows |
|---|---|---|
| 1 | `01-new-project.png` | Project browser, Third Person |
| 2 | `02-enable-plugin.png` | Plugins window, FNS 2.0.0 enabled |
| 3 | `03-agents.png` | Supported Agents: Recast + Flying |
| 4 | `04-character-nav-props.png` | Character Movement → Nav Agent Props, Preferred Nav Data = RecastNavMesh |
| 5 | `05-bounds-and-actors.png` | Outliner with both navigation data actors |
| 6 | `06-bounds-sized.png` | Bounds volume covering the level |
| 7 | `07-octree-built.png` | Built octree drawn over the level |
| 8 | `08-max-detail-size.png` | Details panel, Generation category |
| 9 | `09-assets.png` | The four AI assets |
| 10 | `10-pawn-components.png` | Pawn components |
| 11 | `11-pawn-nav-props.png` | FloatingPawnMovement Nav Agent Props |
| 12 | `12-blackboard.png` | TargetActor key |
| 13 | `13-controller-graph.png` | Controller Begin Play graph |
| 14 | `14-behavior-tree.png` | Sequence / Wait / Move To |
| 15 | `15-move-to-details.png` | Move To with Allow Partial Path off |
| 16 | `16-playing.png` (or a GIF) | Drone following the character, with a debug path |
| 17 | `17-smooth-before-after.png` | Unsmoothed and smoothed path |

**Capture tips:** use the same editor theme, window size and DPI for every shot. Crop to the relevant panel. Keep
the Details panel's property names readable at the docs' content width (about 800 px). The site's image lightbox from
V1 is gone, so small text won't be zoomable.

## Check before writing

- [ ] There's no Flying template in 5.8 (Step 1).
- [ ] The Third Person character's capsule radius versus your Flying agent's radius. Use the real numbers if you
      explain the matching problem (Step 3).
- [ ] Whether the player character blocks Flying voxels (Step 7).
- [ ] The default Max Detail Size a new project gets (Step 6). The header default is 256 cm.
- [ ] The `Nav Data Class` vs `Preferred Nav Data` callout in 5.8 (Step 2).
- [ ] That the V1 copy-paste Blueprint text, regenerated, pastes into 5.7 and 5.8 (Step 10).
