# V2 documentation checklist

Planning list for the 2.0 docs site. You write the copy; each item says what a page needs to cover and where the
facts are. Built 2026-11-24 from the V1 pages (now in `../docs`) and the 2.0 checkout at
`P:\FlyingNavSystem\FlyingNavSystemNav3D`. This file sits outside `docs/`, so it isn't published.

**Source shorthand:**

| Short name | File |
|---|---|
| MIG | `Plugins/FlyingNavSystem/Docs/MIGRATION_2_0.md` |
| STREAM | `Plugins/FlyingNavSystem/Docs/LEVEL_STREAMING.md` |
| VIS | `Plugins/FlyingNavSystem/Docs/OCTREE_VISUALIZATION.md` |
| BETA | `BETA_NOTES.md` (known limitations, bug-report checklist) |
| REL | `RELEASE_2.0.md` (release plan, deferred features, validation results) |
| RW | `REMAINING_WORK.md` (evidence, benchmarks in section 3) |
| NAMES | `NAME_AUDIT.md` (renames, Blueprint categories) |
| DYN | `DYNAMIC_RUNTIME_GENERATION_REPORT.md` (internal research, not for publishing) |

`QUERY_MIGRATION_GUIDE.md`, `WORLD_PARTITION_PLAN.md`, `OCTREE_RENDERER_PLAN.md`, `AGENTS.md` and
`MANUAL_TEST_CHECKLIST.md` are internal. Use them for background only.

---

## 0. Decisions to make before writing

Answered 2026-11-26 unless marked open.

**Release strategy (REL, revised 2026-11-24):** 1.x stays on Fab for 5.7 and 5.8. 2.0 goes on Fab in the 5.9 file once
5.9 is released (5.10 and later get 2.x only). Prebuilt 2.0 packages for 5.7 and 5.8 go to verified buyers on Discord.
Both versions compile from source on 5.7, 5.8 and 5.9. Fallback if 5.9 isn't out by Mon Dec 14: submit 2.0 for 5.8.
This replaces the "5.8 first, 5.7 in January" plan that some items below were first written against.

- [x] **V1 docs after release:** publish the V1 HTML unchanged at `/v1/`, with a banner on the 2.0 site linking to
      it. 1.x stays on Fab for 5.7 and 5.8 with no end date, so these docs stay up. Still to decide: what happens to
      old V1 URLs (`usage.html#runtime` and others), which will then land on the 2.0 site (section 5).
- [x] **Supported platforms:** claim Win64, Mac and Linux, as the `.uplugin` does. Ben is building and testing on
      Mac and Linux (2026-11-26).
- [x] **Supported engine versions:** one "Which version do I get?" table on Home, linked from other pages. Both 1.x
      and 2.0 compile from source on 5.7, 5.8 and 5.9, so the table is mainly about **where the prebuilt binaries
      are**: for each engine version, which version Fab has, and where to get prebuilt binaries of the other (Discord
      for verified buyers). Building from source is a footnote, not a column. Write it for the 5.9 plan, and edit it
      on Dec 14 if the fallback is taken.
- [x] **Store links:** Fab listing `https://www.fab.com/listings/343a9376-61f1-43ec-9bd3-6fe8370df064`. The Home
      Download button uses it (2026-11-26). Marketplace wording in page prose gets fixed as each page is written.
      The `.uplugin` `MarketplaceURL` now points at the Fab listing too (2026-11-26, uncommitted).
- [x] **Experimental features:** a warning-style "Experimental" callout at the top of each affected section, with a
      sentence on what may change.
- [x] **C++ reference:** one curated, hand-written page: the function library, query settings, the interface, the
      snapshot for custom queries and query reasons. Point at the source for the rest.
- [x] **Plugin `Docs/` folder:** no longer shipped (2026-11-24). The guides are site pages, and the editor popups link
      to `<DocsURL>/upgrading/`.
- [x] **Benchmarks:** remove the page from the 2.0 site until there are 2.0 numbers. The 1.x numbers stay in the V1
      docs at `/v1/`.

## 1. Proposed site map

Current pages are kept, and the 2.0 topics become new pages. Rename or merge as you like.

```text
Home
Getting started
  Quick Start                      (existing, rewrite for UE5 / 2.0)
  Upgrading from 1.x               (new, from MIG)
Guides
  Agents: Flying and Recast        (new, from MIG "Flying and Recast agents")
  Async pathfinding                (new; V1 "Navigation System" section is obsolete)
  Runtime generation               (existing section in Usage, update)
  Level streaming                  (new, from STREAM)
  World Partition                  (new, from STREAM)
  Multiplayer and dedicated servers (existing "Network Replication", rewrite)
  Octree visualization             (new, from VIS + V1 Display section)
Reference
  Navigation data settings         (existing Usage: Generation/Pathfinding/Geometry/Display, update)
  Query settings (FSVOQuerySettings)
  Project settings                 (new)
  Blueprint nodes                  (existing, update categories)
  Console commands                 (new)
  Editor utilities: grid snapping  (new)
  C++ API                          (existing, mostly rewrite)
  Path results and query reasons   (new)
Help
  Limitations                      (split out of Troubleshooting)
  Troubleshooting                  (existing, update + many new entries)
  FAQ / Nav3D-style comparisons    (optional)
Benchmarks                         (removed until 2.0 numbers; 1.x numbers stay in /v1/)
Showcase                           (existing)
Release notes / changelog          (new)
License & Credits                  (existing)
```

---

## 2. Existing pages: what needs updating

### Home (`index.md`)

- [ ] Say that this is the 2.0 documentation and link to Upgrading from 1.x and to the 1.x docs.
- [ ] Change the Download button to the Fab listing.
- [ ] State the supported engine versions and platforms (from section 0).
- [ ] Add 2.0 highlights: chunked navigation, level streaming, World Partition, the async scheduler, packaged-build
      visualization.
- [ ] Add links to Discord and GitHub support (they're in `README.txt` but not on V1's home page).

### Quick Start (`start.md`)

- [ ] **Download:** Marketplace and launcher wording → Fab (section 0).
- [ ] **Step 1, "create a Flying template project":** UE5 doesn't appear to ship a Flying template (check this).
      Rewrite for whatever starting project you choose, and recapture `quickstart1.png`.
- [ ] **All screenshots** (`quickstart1`–`21`) are from UE4. Recapture them in 5.8. The text also says "UE4"
      (lines 41 and 120).
- [ ] **Step 2, agents:** keep the Default Agent Name warning. Add the agent-matching problem: by size alone, a ground
      character can get Flying navigation (MIG "Flying and Recast agents"). Link to the new Agents guide.
- [ ] **Step 2 callout, `Nav Data Class` vs `Preferred Nav Data`:** check it against 5.8.
- [ ] **Step 4 callout, "one Octree structure in the world, required to be a cube… centred on the bounds":** this is
      now **wrong**. 2.0 builds cubic chunks on a grid fixed to the world origin. Their size comes from World Settings
      **Navigation Data Chunk Grid Size**, or from the World Partition grid. Moving the bounds no longer moves the
      voxels (MIG "Voxel grid and clearance", STREAM).
- [ ] **Steps 5–7, build and inspect:** check the voxel screenshots against the new renderer. The colours and the
      node and sub-node options changed (MIG "Removed properties").
- [ ] **Part 2, pawn setup (step 9 callout on Can Crouch/Can Fly):** now partly wrong. From 5.8, **Can Fly** affects
      which agent a pawn matches (MIG). Rewrite it to match the Agents guide.
- [ ] **Pawns with a movement component added in Blueprint** (for example `FloatingPawnMovement`) log
      `Looking for NavData using invalid FNavAgentProperties`. Fix: set Preferred Nav Data (MIG). Worth a callout,
      since the quickstart pawn is exactly this case.
- [ ] **Move To step, "turn off Allow Partial Path":** check this against the 2.0 rules. The query's flag now overrides
      `bAllowPartialPaths`, and **Require Navigable End Location** fails a goal that is inside geometry (MIG "Partial
      paths").
- [ ] **"Where to next?":** link to the new guides.

### Usage (`usage.md`)

**Terminology**
- [ ] "Recast… UE4": update the engine name.
- [ ] Add terms 2.0 introduces: *chunk*, *chunk grid / cell*, *resident / loaded chunk*, *unloaded space*, *seam*,
      *snapshot* (C++ readers only), *World Partition runtime hash grid*.
- [ ] **Octree:** V1 says there is one octree. 2.0 builds one SVO per chunk. Rewrite.
- [ ] **Async Processes:** rewrite around `UFlyingNavPathfindingScheduler` (MIG "Async pathfinding API").

**Navigation System section** (select Flying Navigation System in World Settings, since 1.0.18)
- [ ] **Remove or replace it.** `UFlyingNavigationSystem` no longer exists. Async queries need no setting (MIG). The
      image `select_navigation_system.png` goes too.

**Generation**
- [ ] Clear Navigation Data, Rebuild Navigation Data, Stop Rebuild, Max Detail Size, Subdivisions, Actual Voxel Size,
      Currently Built, Multithreaded, Thread Subdivisions, Max Threads, Use Agent Radius: all still exist. Check each
      description, especially how Subdivisions and Thread Subdivisions behave per chunk.
- [ ] **Rebuild Navigation Data** now asks before rebuilding when streaming levels are hidden (STREAM).
- [ ] **Build on Begin Play:** deprecated and hidden. Document **Force Rebuild On Load** instead, including that the
      editor also rebuilds on map open with auto-update on (MIG "Dynamic runtime generation").
- [ ] **New:** Use Exclusive Bounds and Use Precise Exclusive Bounds (not in V1 at all). Cover what they do and how
      precise each is (MIG "Exclusive bounds").
- [ ] **New:** Project Point Extent (Pathfinding category, 1–5 voxels; not in V1). How it relates to Use Agent Radius
      and to floors that lie on voxel boundaries (MIG "Voxel grid and clearance").
- [ ] **New:** Streaming category: **World Partitioned** (`bWorldPartitioned`) and **Navigation Data Chunk Grid
      Size** (read-only, set in World Settings).
- [ ] **New:** a section on voxel grid alignment and clearance. Floors at z = 0 block both sides, free space starts a
      full voxel up, and lowering Max Detail Size lets agents get closer (MIG).
- [ ] **New:** that a change to generation settings marks the navigation as needing a rebuild in the editor (the
      build settings hash, RW section 2).

**Pathfinding (query settings)**
- [ ] Pathfinding Algorithm, Allow Partial Paths, Heuristic Scale, Use Unit Cost, Use Node Compensation, Debug Path
      Color: still exist.
- [ ] **Use Pawn Centre For Path Following** is now spelled **Center** (`bUsePawnCenterForPathFollowing`, redirected
      from 1.x; NAMES).
- [ ] **Allow Partial Paths:** the query's own flag overrides it now (MIG "Partial paths").
- [ ] **Missing from V1:** **Max Iterations** (default −1; the tooltip suggests trying 1,000,000), **Smooth Path**,
      and **Smooth Path Sample Length**. Smoothing is now checked against blocked space (MIG "Path smoothing").
- [ ] `CostLimit` is now honoured (MIG "Partial paths"), C++ only.

**Geometry**
- [ ] Clear Geometry Drawing and Draw Geometry are unchanged. Check the screenshots.

**Display**
- [ ] **Remove:** Colour By Connected, Draw Neighbour Connections, Draw Simplified Connections and Node Centre Radius
      (MIG "Removed properties"), with their images.
- [ ] Enable Drawing, Draw Octree Nodes, Draw Octree SubNodes, Draw Only Overlapped SubNodes, Node Margin, Wire
      Thickness, Draw Debug Paths, Allow Drawing In Game World: still exist. Allow Drawing In Game World now needs
      `WITH_FLYING_OCTREE_RENDERING=1` in packaged builds (VIS).
- [ ] The **Navigation show flag** (P key) hides the voxels again in the editor; packaged builds ignore it (REL, bugs).
- [ ] **New:** turning drawing on and off at runtime with `SetDrawingEnabled` and `FlyingNav.Draw` (VIS).

**UFlyingObjectInterface**
- [ ] `GetPathfindingQuerySettings` now runs on the game thread when the request is made, so Blueprint
      implementations are safe (MIG "Async pathfinding behavior changes").
- [ ] The engine's `UNavigationSystemV1::FindPathAsync` route **ignores** it (MIG).
- [ ] Its Blueprint category is now `Flying Navigation|Pathfinding` (NAMES).

**Runtime Generation**
- [ ] Update the three modes: Build on Begin Play → Force Rebuild On Load. The latent **Rebuild Flying Navigation**
      node finishes when the build does, which V1 says is not the case for the plain rebuild node (MIG).
- [ ] Keep the "moving objects aren't taken into account, use blocking volumes" advice, but say it more strongly:
      **geometry changes never rebuild Flying navigation**, in the editor (even with Update Navigation Automatically)
      or at runtime (MIG, BETA).
- [ ] Each rebuild rebuilds everything, and dirty areas aren't supported (REL "Not before beta").
- [ ] No completion log at runtime: bind **On Flying Nav Generation Finished** (BETA).
- [ ] If a chunk overflows (more than 4,194,304 nodes), the **whole** rebuild is discarded and the old data kept
      (REL, validation; BETA).
- [ ] `DynamicModifiersOnly` = `Static`: check this still holds.

**Network Replication**
- [ ] Rewrite this as "Multiplayer and dedicated servers". Add server streaming
      (`wp.Runtime.EnableServerStreaming`), streaming sources for server-side AI, and the `NavSys == nullptr` client
      warning (STREAM "Dedicated servers").
- [ ] V1 says Allow Client Side Navigation "will not work" because the SVO isn't replicated. Check that this is still
      true in 2.0 before repeating it.

**Checking Memory Usage**
- [ ] The Size Map advice ("in `*SELF*`") assumed one octree in the level. Navigation data now also lives in streaming
      sublevels and World Partition chunk actors. Update it, and mention `LogMemUsed` and `GetLoadedNavigationChunkCount`
      if they're useful.

**Turning off bCompileRecast**
- [ ] Check this is still true on UE5, or drop it.

**Blueprint Functions**
- [ ] **Categories moved:** the nodes are now under `Flying Navigation|Pathfinding`, `|Spline`, `|Generation`,
      `|Debug` instead of `AI|Navigation` (MIG, NAMES). Recapture the node screenshots (`usage6`–`25`).
- [ ] **Is Navigation Data Built:** deprecated in Blueprint → **Has Loaded Navigation Data**. With streaming it means
      at least one chunk is loaded, not all of them (MIG "Checking for loaded navigation").
- [ ] **New:** Get Loaded Navigation Chunk Count, Set Drawing Enabled.
- [ ] **Not in V1, already in the library:** Is Position A Valid Endpoint, Get Actor Feet Location, Get Actor Feet
      Offset, Smooth Path Points, the Catmull-Rom spline nodes (Generate Spline, Sample Spline By Parameter/Distance,
      Find Parameter For Distance, Equidistant Samples, Get Arc Length, Make Catmull Rom Spline). Check which of these
      V1 covered under "CatmullRomSpline Object".
- [ ] **Sample Spline By Parameter** now clamps T to [0, 1] instead of stopping the editor (REL, code quality).
- [ ] **Find Path To Location/Actor Asynchronously:** cover the 2.0 behaviour. Aborted requests never call back,
      results aren't delivered while paused (by default), results arrive at end of frame (MIG). The GC fix (RW issue 3)
      is worth one line in the release notes.
- [ ] **Get Pathfinding Result** / `EPathfindingResult`: check the values against 2.0.
- [ ] **Octree Raycast:** behaviour changed, link to the Raycasts reference (below).

**C++ API Reference**
- [ ] **Remove or replace:** `GetSVOData()`, `GetSyncPathfindingGraph()` and `FSVOPathfindingGraph` no longer exist
      in 2.0. The marketplace install path `UE_4.XX\...\Marketplace\...` is out of date (now Fab).
- [ ] **Gap in MIG:** its C++ table doesn't mention `GetSVOData` or `GetSyncPathfindingGraph`. Anyone with custom
      queries on 1.x will hit this. Add it to MIG and to the Upgrading page: use `CaptureNavigationSnapshot_ThreadSafe()`
      and `FFlyingNavigationSnapshot`.
- [ ] New public types worth a line each: `FFlyingNavigationSnapshot`, `FFlyingNavPathResult`, `EFlyingNavQueryReason`,
      `UFlyingNavPathfindingScheduler`, `UFlyingNavSystemSettings`, `FFlyingWorldNodeRef` (node references now encode
      the chunk), `AFlyingNavigationDataChunkActor`, `UFlyingNavigationDataChunk`.
- [ ] Explain that 1.x data is discarded on load and must be rebuilt (custom serialization versions, REL).

### Benchmarks (`benchmarks.md`)

**Decided 2026-11-26: removed from the 2.0 site until there are 2.0 numbers.** The items below are for when it comes
back.

- [ ] Label every number as **1.x** (1.x algorithm, i7 4930K, Windows 10) until it's re-run.
- [ ] Decide the 2.0 marketing benchmark (section 0) and plan its sections: build time and memory by world size and
      detail size, query time by distance and algorithm, queries per second with many agents, streaming attach cost
      (REL "Marketing benchmark").
- [ ] **Worth publishing even before then:** attaching a chunk gets slower the more chunks are loaded (RW, local seam
      rebuilds: 0.28 ms with 8 loaded, 2.1 ms with 64, 21.6 ms with 512, 238 ms with 4096). This is guidance for
      chunk size in large worlds. Check the numbers before publishing them.
- [ ] Mention `MaxConcurrentPathfindingQueries` (default 4) as the async throughput setting.
- [ ] The FlyingNavBenchmark project link (GitHub support repo): does it still build with 2.0?

### Troubleshooting (`troubleshooting.md`)

**Limitations section: update each one**
- [ ] *AI Implementation:* still true. Add "no async Behavior Tree or `AIMoveTo` path" (BETA).
- [ ] *Runtime Generation:* still partial. Link to the new Runtime generation section.
- [ ] *Navigation Areas and Modifier Volumes:* still unsupported. Add that query filters are ignored and
      `CalcPathCost` returns the path length (BETA).
- [ ] *Level Streaming:* **now supported.** Replace with a link to the Level streaming guide and its limits: identity
      transforms only, one owner per cell (STREAM).
- [ ] *Pathfinding Performance:* update for the scheduler and Max Concurrent Pathfinding Queries.
- [ ] *Viewport Drawing Performance:* the renderer is new in 2.0. Re-check the advice. Add that streaming any chunk
      redraws every loaded chunk, and that every chunk is drawn whether on screen or not (BETA).
- [ ] *One Octree per Level:* rewrite. It's now one navigation data per agent, built as chunks.
- [ ] **New limitations:** world origin rebasing isn't supported (MIG), streaming levels must have an identity
      transform (STREAM), World Partition needs a 3D grid (2D grids and Runtime Spatial Hash are refused; STREAM),
      Recast's World Partition builder deletes Flying chunk actors (STREAM, BETA), and World Partition streaming and
      chunk size are experimental.

**Existing entries: check each one**
- [ ] *My Actor Isn't Moving!*: add agent matching (Can Fly / Preferred Nav Data), MoveTo projection failing towards
      unloaded space, and Require Navigable End Location.
- [ ] *FlyingNavigationData Actor Not Spawning*: add the 1.x config section problem (MIG "Before you open any level").
- [ ] *Mesh is Blocking and Shouldn't Be*: add the "touching blocks" rule on voxel boundaries (MIG).
- [ ] *Assertion failed: `InNodeIndex < (1 << 22)`*: now a build **error** instead of a crash ("too much geometry at
      this detail size… more than 4194304 nodes"; REL). Rewrite the heading and the fix (Max Detail Size, smaller
      chunks).
- [ ] *Cannot open include file*: check this on UE5.
- [ ] *Goal Location in Blocked Volume*: check it against projection changes (MIG "Point projection").
- [ ] *Sphere Meshes Poke out of the Voxels*: probably unchanged; check it.
- [ ] *GetNavDataForActor returns nullptr*: add the agent-matching rules.
- [ ] *Some octants not rasterised (landscapes)*: check it against chunked builds.

**New entries (one per error or warning a user may see)**
- [ ] `RegistrationFailed_AgentNotValid` after upgrading (config not migrated) or after changing agent settings,
      including the External Actors leftover file on 5.7 and older (MIG).
- [ ] The editor notification / `LogFlyingNavSystem` error about the legacy `FlyingNavigationSystem` config section
      (MIG).
- [ ] The "1.x navigation data discarded" popup that links to the migration guide (REL, V2 update popup).
- [ ] `Failed to find object 'Class /Script/FlyingNavSystem.FlyingNavigationSystem'` at startup (MIG step 5).
- [ ] `Looking for NavData using invalid FNavAgentProperties` (MIG).
- [ ] A ground character walking Flying paths (MIG).
- [ ] The first `UNavigationSystemV1::FindPathAsync` call logs a warning that per-agent settings are ignored (MIG).
- [ ] "Map has built Flying navigation but no chunk actors" notification (World Partition; STREAM).
- [ ] A streamed level with a transform fails to load its navigation and logs an error (MIG "Removed properties",
      STREAM).
- [ ] Chunks rejected with a warning after the cell size or grid changed, and the unsaved-sublevel case (STREAM).
- [ ] The rebuild prompt when streaming levels are hidden (STREAM).
- [ ] A world origin shift logs an error and queries are off (MIG).
- [ ] `NavSys == nullptr` on clients (STREAM).
- [ ] Partial paths with `UnloadedGoalFrontier` / `LoadedDisconnected` reasons (MIG "Paths towards unloaded space").
- [ ] Agents can't fly close to floors at z = 0 (MIG "Voxel grid and clearance").
- [ ] A geometry change hasn't updated the navigation (MIG, BETA).
- [ ] **How to report a bug** (BETA "Reporting problems": engine version, editor/PIE/package, repro, logs, streaming
      or World Partition, crash folder).

### Showcase (`showcase.md`)

- [ ] V1 promised "a downloadable demo scene" (on the home page card) but the page has no download. Add one or drop
      the promise.
- [ ] Add 2.0 screenshots or a video: streaming chunks, World Partition, packaged-build drawing.
- [ ] The card titles came through under the images in the port; tidy them up.

### License & Credits (`license.md`)

- [ ] Change the EULA wording to Fab's current licence terms.
- [ ] **Remove the "PrettyDocs Credits" section**: that theme isn't used any more. Credit Zensical / Material instead,
      if you want to.
- [ ] Check the third-party credits against `Source/ThirdParty` (libmorton, the AABB–triangle intersection code).

---

## 3. New pages

### Upgrading from 1.x (from MIG; the most important new page)

- [ ] Put the warning first: **don't save levels before fixing the config**, because doing so deletes the navigation
      actor.
- [ ] The "Do I need to do anything?" table (MIG). It's already well structured, so reuse its rows.
- [ ] Config migration steps 1–6.
- [ ] Recovering a level that was saved without its navigation actor.
- [ ] Rebuild and resave every level (1.x data is discarded).
- [ ] The async API table (removed types and replacements), plus `GetSVOData` / `GetSyncPathfindingGraph` (missing from
      MIG, see above).
- [ ] Behaviour changes, one short subsection each: async delivery, partial paths, `CostLimit`, unloaded goals, loaded
      checks, point projection, smoothing, random points, raycasts, exclusive bounds, voxel grid, dynamic generation,
      world origin rebasing.
- [ ] Removed properties and moved Blueprint nodes.
- [ ] The rollback route: delete the plugin, revert levels and config, and don't open 2.0-saved levels in 1.x (BETA).
- [ ] Which version each engine gets, and how to get the other one: link to the Home table (section 0).
- [ ] **Upgrading a project to 5.9 means migrating to 2.0**, unless you compile 1.x for 5.9 yourself. REL says every
      announcement must say this.

### Agents: Flying and Recast in one project (from MIG)

- [ ] How Unreal matches a pawn to an agent (by size first; the radius-35 example).
- [ ] Setup A: Can Fly opt-in (**5.8+ only**). Setup B: Preferred Nav Data opt-out (any version).
- [ ] Can Fly is only ever set by hand, and the trap of 1.x projects that set it on pawns but not on the agent.
- [ ] Blueprint-added movement components and Preferred Nav Data.
- [ ] Several Flying agents in one project (RW tested a second agent; check the behaviour before documenting it).
- [ ] With World Partition, build Flying after Recast.

### Async pathfinding (new; replaces V1 "Navigation System")

- [ ] The scheduler is a world subsystem and needs no setup.
- [ ] The three routes and which one applies per-agent settings: `UFlyingNavFunctionLibrary::FindPathAsync` / the
      Blueprint nodes (yes), the engine's `FindPathAsync` (no), and sync / MoveTo / EQS (yes) (MIG).
- [ ] Project settings: Deliver Pathfinding Results While Paused, Max Concurrent Pathfinding Queries.
- [ ] Delivery timing, aborts, pause.
- [ ] Paths are re-found when navigation changes: observed paths are repathed when their chunks change, and partial
      paths are retried when chunks load (MIG, RW).
- [ ] Thread-safety note: don't edit Default Query Settings or Project Point Extent during play while engine-route
      queries run (MIG).

### Level streaming (from STREAM)

- [ ] Setup recipe: one persistent Flying navigation data actor, static generation, bounds in the owning levels, build
      with levels loaded and visible, save every changed sublevel.
- [ ] How chunks are assigned to levels: Navigation Data Chunk Grid Size (≥ 1000 cm), one owner per cell, and
      unclaimed chunks stay persistent.
- [ ] Rebuild rules: hidden levels are left out and their chunks cleared; unload a level to keep its bake.
- [ ] Constraints: identity transform, no rebasing, and two loaded levels can't share a cell.
- [ ] Migrating existing inline-only navigation.
- [ ] Changing cell size or geometry, and the unsaved-sublevel trap.
- [ ] Paths into unloaded space: partial paths, query reasons, and turning off goal projection on MoveTo (MIG "Paths
      towards unloaded space").
- [ ] A diagram of the chunk grid and level ownership would help a lot here.

### World Partition (from STREAM)

- [ ] Mark it as experimental.
- [ ] Grid requirements: a fixed 3D grid (3D LHGrid in a Runtime Hash Set); 2D grids and Runtime Spatial Hash are
      refused.
- [ ] The `bWorldPartitioned` ini default, what happens with it off (resident navigation), and that non-partitioned
      maps are unaffected.
- [ ] The builder commandlet command line, **always after Recast's builder**, and why.
- [ ] The missing-chunks notification, and that it's editor-only (a cooked map would silently have no Flying
      navigation).
- [ ] Data layers: RW "World Partition edge cases" tested `BaseNavmeshDataLayers`. Check the result before documenting
      it.
- [ ] `-CleanPackages`.
- [ ] Performance guidance: attach cost grows with the number of loaded chunks (see Benchmarks).
- [ ] Dedicated servers (or link to the multiplayer page).

### Octree visualization (from VIS + V1 Display)

- [ ] Editor drawing options (moved from Usage, or linked).
- [ ] Packaged builds: the `WITH_FLYING_OCTREE_RENDERING=1` opt-in, the same definition for the cooking editor, never
      on dedicated servers, and the actor settings to save.
- [ ] Runtime toggle: `SetDrawingEnabled`, `FlyingNav.Draw [0|1]`.
- [ ] Performance notes (BETA).
- [ ] README.txt said packaged-build drawing lived there before; now it's here (REL).

### Grid snapping utility (from STREAM)

- [ ] What problem it solves (neighbouring levels claiming the same cell).
- [ ] Console commands, the Blueprint/Python functions, and the three snap modes.
- [ ] Which grid it uses (the World Partition grid or the chunk grid size) and previewing other sizes.
- [ ] One example: checking two levels' bounds share no cell with `DoBoxesShareCells`.
- [ ] Naming mismatch: the function is `SnapAllVolumesInWorld` but the console command is `FlyingNav.SnapAllVolumes`
      (NAMES).

### Console commands (new; short reference)

- [ ] `FlyingNav.Draw [0|1]`
- [ ] `FlyingNav.SnapSelectedVolumes`, `FlyingNav.SnapAllVolumes` (editor)
- [ ] Engine commands users need: `ShowFlag.Navigation`, `wp.Runtime.EnableServerStreaming`,
      `wp.Runtime.EnableServerStreamingOut`.
- [ ] The World Partition builder commandlet command line.

### Project settings (new; short reference)

- [ ] **Project Settings > Plugins > Flying Navigation System:** Deliver Pathfinding Results While Paused, Max
      Concurrent Pathfinding Queries.
- [ ] **Project Settings > Navigation System > Agents:** what the Flying agent needs (Preferred Nav Data, Can Fly on
      5.8).
- [ ] **World Settings:** Navigation Data Chunk Grid Size.
- [ ] **Config:** `[/Script/FlyingNavSystem.FlyingNavigationData] bWorldPartitioned=True`.

### Path results and query reasons (new)

- [ ] `EFlyingNavQueryReason` values (`Success`, `UnloadedStart`, `UnloadedGoal`, `UnloadedGoalFrontier`,
      `LoadedDisconnected`, `BudgetExhausted`, `StaleSnapshot`, `Cancelled`, `BlockedStart`, `BlockedGoal`; NAMES).
      Say what each one means and what to do about it.
- [ ] `IsErrorStartLocationNonNavigable` / `IsErrorEndLocationNonNavigable` on failed paths (MIG).
- [ ] Raycast rules (MIG "Raycasts"): hits at the edge of navigation or loaded space, zero-length rays, misses report
      the end, and `BatchRaycast` node references.
- [ ] Random point rules (MIG "Random points"): uniform sampling, the cost in large worlds, negative radius.

### Release notes / changelog (new)

- [ ] 2.0.0 summary: breaking changes (link to Upgrading), new features, fixes users will notice (the 1.x streaming
      crash after an agent change, the latent-node GC result, smoothing through geometry, projection preferring
      unconnected space).
- [ ] Known limitations (BETA list).
- [ ] Optional: a 1.x version history if you have one.

### Limitations (split out of Troubleshooting)

- [ ] One list from BETA "Known limitations" + MIG + the V1 entries that still apply.
- [ ] "Planned / not in 2.0" items you're happy to make public (REL "Not before beta": dirty-area rebuilds, a path test
      actor, query settings on a filter class, parallel chunk builds, nav areas). Decide what to promise.

---

## 4. What each kind of user needs

Check that every row has an obvious path from the home page.

| Reader | Needs | Covered by |
|---|---|---|
| New user, first flying AI | Install from Fab, one agent, bounds, build, a pawn that moves | Quick Start |
| New user with walking and flying AI | Agent matching that works | Agents guide |
| 1.x user upgrading | What breaks, the config fix before opening levels, rebuild, rollback | Upgrading from 1.x |
| 1.x user who stays on 1.x | The V1 docs, and which engine versions keep 1.x | V1 archive and banner |
| Blueprint user | Node reference with the new categories and async behaviour | Blueprint nodes, Async pathfinding |
| C++ user with custom queries | Snapshot API, removed types, thread rules | C++ API, Upgrading |
| Open-world / streaming user | Chunk grid, level ownership, World Partition builder order, unloaded-space paths | Level streaming, World Partition, Grid snapping |
| Multiplayer user | Server-only navigation, server streaming, client queries | Multiplayer and dedicated servers |
| User shipping a packaged build | Drawing opt-in, what's editor-only | Octree visualization |
| User evaluating a purchase | What it does, how fast it is, the limits | Home, Benchmarks, Limitations, Showcase |
| User with a problem | Every warning and error message, how to report a bug | Troubleshooting |

## 5. Site and plugin housekeeping

- [ ] `README.txt` in the plugin: check it for 2.0 and point it at the site and the `Docs/` folder (REL, docs).
- [ ] The `.uplugin` `DocsURL` already points at this site. Make sure the root URL lands on the 2.0 home page.
- [ ] Old V1 URLs (`usage.html#runtime` and others) are linked from forums and the store. Decide whether to redirect
      them to the new pages or keep V1 at those paths.
- [ ] Screenshots: list every image you'll recapture in 5.8 (most of `../docs/images`). Remove unused ones.
- [ ] Site config: add a version banner, the GitHub support repo link, and the Discord link to `../mkdocs.yml`
      (`extra.social` or the header).
- [ ] Switch GitHub Pages to deploy from GitHub Actions and merge `v2.0` to `main` (setup steps from the site port).
- [ ] Spelling: V1 mixes British and American spelling ("Centre"/"Center", "Colour"/"Color"). 2.0 property names use
      American spelling (`bUsePawnCenterForPathFollowing`). Pick one for the prose.
- [ ] Follow the release timeline: REL puts the docs site work in the beta (Nov 16 – Dec 4), with the public
      announcement linking to the migration guide on **Nov 30**. **Upgrading from 1.x** is the page that needs to be
      live by then.
