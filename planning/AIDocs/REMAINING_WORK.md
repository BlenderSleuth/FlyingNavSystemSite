# FlyingNavSystem 2.0 Remaining Work

Status as of 2026-10-30, on the `world-partition` branch after c65f744 ("Fix crash on drawing octree in packaged build"). First written 2026-10-23 after a405892.

Sources: `WORLD_PARTITION_PLAN.md` (implementation order and test plan), `MANUAL_TEST_CHECKLIST.md`,
`QUERY_MIGRATION_GUIDE.md` (project root since 2026-11-08), the plugin's `Docs/MIGRATION_2_0.md` and
`Docs/LEVEL_STREAMING.md`, `OCTREE_RENDERER_PLAN.md`,
`DYNAMIC_RUNTIME_GENERATION_REPORT.md`, `TODO` comments in the source, the in-editor and packaged test sessions of
2026-10-22, and the builder and PIE sessions of 2026-10-23 to 2026-10-30.

## Done since 2026-10-23

| Commit | Change |
|---|---|
| 79c4449 | Late-result invalidation: each ready path is checked once per snapshot (`Scheduler.LateResultInvalidation`). |
| 2eaac28 | Issue 1: `FindPath` applies results under `ActivePathsLock`. |
| 90c0b40 | Issue 2: persisted `bHasBeenBuilt` marker, set by `SetChunks` and the World Partition builder (`Streaming.StreamedOutNeedsRebuild`). |
| c1d46d7 | The builder removes Flying chunk actors outside its passes. Chunks left by a grid origin change had made `AttachChunks` fire its lattice `ensure` in `Lvl_FlyingWP`. |
| 58a4f9b | A streamed chunk on another grid logs an actionable warning and is rejected (`Streaming.IncompatibleChunkWarning`). |
| 58fe359 | The `BuildSeams` and inline-load lattice `ensure`s stay (they guard invariants) with messages that print both grids. |
| 93ef4c5 | The Runtime Spatial Hash is rejected explicitly (`WorldPartition.SpatialHashRejected`). |
| 1e936ec | Issue 4 mitigation: opening a map whose built World Partition Flying data has no Flying chunk actors logs a warning and shows a notification (`WorldPartition.MissingChunksWarning`). |
| a61c038 | Issue 3: Blueprint async path queries survive a garbage collection (`Scheduler.LatentPathSurvivesGarbageCollection`). |

Validated in the MCP project:
- **The World Partition builder:** saves the marker in the nav data actor's own package, only when it changes.
  `-CleanPackages` (first run 2026-10-30) deletes every Flying chunk actor and clears the marker. Both leave Recast's
  packages untouched.
- **Recast and Flying agents together:**
  - Builder ordering with both agents.
  - Loading all 72 chunk actors in the editor.
  - PIE path queries on both navmeshes.
  - The `invalid FNavAgentProperties` warning: traced to Blueprint pawns that are possessed on spawn before their agent
    size is set. Fixed on `BP_FNSFlyer` with Preferred Nav Data, and documented in `MIGRATION_2_0.md`.

## 1. Known correctness issues

| # | Issue | Evidence | Status |
|---|---|---|---|
| 1 | **Unsynchronized engine-route path data.** `UNavigationSystemV1::FindPathAsync` registered a path on its task before writing its points and used chunks, while `InvalidateAffectedPaths` read them on the game thread. | Code reading; not observed. | **Fixed** in 2eaac28. No deterministic test. |
| 2 | **`NeedsRebuild` misread streaming.** It was true whenever no chunk was resident. | `AFlyingNavigationData::NeedsRebuild`. | **Fixed** in 90c0b40. The builder and `-CleanPackages` paths are validated. **Decided 2026-10-30:** `NeedsRebuild` stays cheap and persisted only; it never looks for chunk actors. So chunks removed after a build (by Recast's builder, deleted packages, or sublevels resaved without navigation) still read as built, with the editor map-open warning as the only signal, and settings changes didn't clear the marker (now detected in the editor by the build settings hash, section 2). Recorded in `QUERY_MIGRATION_GUIDE.md`. |
| 3 | **`result=Null` from `FindPathToLocationAsynchronously` after a garbage collection.** Any GC while a Blueprint async path query is pending collects its `UNavigationPath`; the latent node then completes with the path None ("Accessed None ... `CallFunc_FindPathToLocationAsynchronously_ReturnValue`"). Not specific to stopping PIE: the original run's Nulls followed the GC that came with the stop. | **Confirmed 2026-10-30**, S3 with LogGarbage verbose. Stopping PIE mid-search: one GC collected 200 objects; 192 queries before it succeeded, the 4 after it were Null. Forcing a GC mid-search without stopping PIE: 124 before Success, all 76 after Null. No refused requests. `FPathFindAction` holds the path only weakly (`FDelegateHelper::WeakPath`); the Blueprint frame's return value did not keep it alive either. | **Fixed** in a61c038: the latent action holds the path with a `TStrongObjectPtr` until it finishes. Test `Scheduler.LatentPathSurvivesGarbageCollection` failed first. In PIE, S3 with a forced GC mid-search: 120 before and all 80 after it succeeded, no "Accessed None". |
| 4 | **Recast's World Partition builder deletes Flying chunk actors.** `AFlyingNavigationDataChunkActor` derives from `ANavigationDataChunkActor`, so Recast's builder destroys them and reports success. | **Confirmed 2026-10-23**, with and without a Recast agent: Recast deleted all 32 Flying chunk actors; the Flying builder restored them and left Recast's 40 packages unwritten. | **Mitigated; root cause not fixed in 2.0 (decided 2026-10-30).** Editor warning in 1e936ec. `LEVEL_STREAMING.md` documents the ordering, the cause, the recovery, and that the warning is editor-only (the data still reads as built, and a cooked map has no Flying navigation); `MIGRATION_2_0.md` links to it from the Recast section. The fix would be to stop deriving from `ANavigationDataChunkActor`, which means replacing the engine's streaming hooks. |
| 5 | **The octree renderer crashes on a chunk with nothing to draw.** `FFlyingOctreeSceneProxy::CreateRenderThreadResources` creates one instance buffer per chunk from its `Boxes`, with no empty check. A chunk of empty space gives no boxes with the default settings (sub-nodes drawn, nodes not), and any chunk gives none with both off (`BuildFlyingOctreeRenderData`). The RHI treats a zero-sized buffer as fatal: "Attempt to create zero-sized buffer 'FFlyingOctreeInstanceBuffer'". `GetDynamicMeshElements` would also submit a batch with zero instances. | **Confirmed 2026-10-30** in the MCP editor: `Lvl_FlyingOrdinary` with drawing on; moving the wall wholly into the second chunk and rebuilding left the first chunk empty, and the editor crashed on the render thread. Introduced in 7b3bc16 (2.0 renderer; `main` has a different renderer). Likely to affect any World Partition map with empty chunks. | **Fixed** in 7933afc. The scene proxy's per-chunk data now comes from `BuildFlyingOctreeRenderData` over the snapshot's chunks, which leaves out chunks with no boxes; buffers, SRVs and mesh batches follow that list. `RenderData.SkipsEmptyChunks` failed first (2 chunks instead of 1, and 2 instead of 0 with both categories off). All 100 tests pass on 5.8 and 5.7. In the MCP editor and in an opted-in Shipping package (fix applied to its clone temporarily), a map with one empty chunk draws the other chunk's octree without crashing. |
| 6 | **The octree rendering component sets a material parameter in its constructor, off the game thread when loading.** `UFlyingOctreeRenderingComponent`'s constructor creates its `UMaterialInstanceDynamic` and calls `SetWireThickness`, which calls `SetScalarParameterValue`. When a map loads in a packaged build, the navigation data actor and its component are constructed on the async loading thread, and the parameter update asserts `IsInGameThread()`. Only builds with `WITH_FLYING_OCTREE_RENDERING=1` have the component. | **Confirmed 2026-10-30:** an opted-in Development package of `Lvl_FlyingWP` crashed while loading the map ("Assertion failed: IsInGameThread() || IsInParallelGameThread()", RendererScene.cpp:7255, from `UFlyingOctreeRenderingComponent::UFlyingOctreeRenderingComponent` via `AFlyingNavigationData::ConstructRenderingComponent` on `FAsyncLoadingThread`). The opted-in Shipping package ran because Shipping compiles the check out, but it still writes the parameter off the game thread. The editor loads on the game thread, so it never shows. 1.x's component was editor-only and set no parameter in its constructor, so this is a 2.0 regression. | **Fixed** in c65f744. The constructor no longer calls `SetWireThickness`; `CreateSceneProxy` (game thread) already sets the actor's thickness before each proxy. It still creates the material instance there, which the packaged run shows is safe enough to load. Failing test: the packaged repro (crash at 7933afc). After the fix the same opted-in Development package loads `Lvl_FlyingWP` and runs scenario S6 to the end, three times. All 100 tests pass on 5.8 and 5.7. |

## 2. 2.0 scope for the World Partition plan items

Decided 2026-10-30, item by item, for the plan items not implemented by then (`WORLD_PARTITION_PLAN.md` implementation
steps 6 to 9 and the Query Refactor section). Deferred items are listed in section 6.

### In 2.0

- **Build settings hash: done in 37025c7.** Proposed by Claude in the 2026-10-30 scope review, in place of the
  plan's per-chunk build hash. `SetChunks` and the World Partition builder save `GetBuildSettingsHash()` in the
  editor-only `BuildSettingsHash` when they mark the data built (the builder's `-CleanPackages` clears it).
  `NeedsRebuild` is also true, in the editor, while the current settings hash differently. It stays cheap and persisted
  only, consistent with issue 2's decision, and removes one of that decision's consequences. Recorded in
  `QUERY_MIGRATION_GUIDE.md`.
  - Hashed: what `MakeBuildRequest` takes from the actor. That is the chunk grid's origin and cell size, the layer count
    (from `MaxDetailSize` and the thread subdivisions), the agent radius, `bUseAgentRadius`, `bUseExclusiveBounds` and
    `bUsePreciseExclusiveBounds`. Hashing the layer count rather than `MaxDetailSize` means a detail size change that
    keeps the same voxel grid does not ask for a rebuild.
  - Test `Streaming.SettingsChangeNeedsRebuild` failed first; all tests pass on 5.8 and 5.7.
  - Data built before the hash existed reads as needing a rebuild, including `Lvl_FlyingWP` in the MCP project.
  - Not tested: the builder's hash write (no automated builder test; not run in the MCP project).
  - Sublevels built under older settings (investigated 2026-11-02, MCP `Lvl_FlyingStreamed`, nothing saved):
    - Found: rebuilding with sublevel B hidden still builds B's cell, because its bounds stay registered, but without
      B's geometry (a ray through Wall_B hit before, missed after). `SaveStreamingLevelChunks` skips hidden levels, so
      the cell stays persistent-owned and B keeps its old chunk; showing B logs "navigation cell already has an owner"
      and the settings hash reads current. From code, not run: saving then would put the wall-less cell inline in the
      persistent map and reject B's chunk on every stream-in.
    - Decided: (a) store cells in every loaded sublevel, hidden or not, by its bounds, as Recast's
      `OnNavMeshGenerationFinished` does; (c) warn before rebuilding from the Rebuild button when sublevels are hidden,
      as Build Paths' `WarnAboutHiddenLevels` does; (ii) document "save all sublevels after building" rather than a
      per-chunk settings hash. A sublevel not saved after a rebuild keeps its old chunk: rejected with a warning if the
      grid changed, attached silently if only other settings did.
    - (a): implemented in fa2929f. `SaveStreamingLevelChunks` and `SetChunks`' source assignment no longer skip
      hidden levels. Test `Streaming.HiddenLevelRebuild` and the rewritten hidden-level section of
      `Streaming.LevelLifecycle` (hidden levels conflict like visible ones) failed first; all 107 tests pass on 5.8.
      Not run: 5.7. MCP editor at fa2929f, nothing saved (map files unchanged): with B hidden, a Blueprint-path rebuild
      gave 3 chunks; showing B logged no ownership error and pathed to B (4 points); hiding B again left 2 chunks, so B
      owns its rebuilt cell. Not run: saving and reloading after a hidden rebuild.
    - (c): implemented in fa2929f, button only. The Details button is now the editor-only
      `RebuildNavigationDataFromEditor` (displayed "Rebuild Navigation Data"), which calls
      `GEditor->WarnAboutHiddenLevels` (Yes / No / Yes All, which shows the hidden levels and continues) in editor
      worlds. `RebuildNavigationData` stays BlueprintCallable with no dialog and is no longer CallInEditor. MCP editor:
      one Rebuild button, between ClearNavigationData and StopRebuild; calling its function with B hidden opened the
      dialog listing `Lvl_FlyingStreamed_B` with Yes / No / Yes All; the Blueprint path opened none. Clicked by hand
      (2026-11-02): Yes All showed B and rebuilt (log: dialog result YesAll, then RebuildAll), but the owner reported
      B's navigation did not seem to be built, even after rebuilding with B visible. Not reproduced: scripting the
      same sequence (`set_level_visibility`, which runs the same `SetShouldBeVisibleInEditor` and
      `FlushLevelStreaming` as Yes All), each rebuild finished, Wall_B was missing after a rebuild with B hidden and
      back after the Yes All sequence and after a rebuild with B visible, in both raycasts and the viewport drawing.
    - Cause (2026-11-02, reproduced by answering the real dialog with posted keys, `LogNavigation Verbose`): not
      drawing. `ANavigationData::RebuildAll` calls `FlushPendingOperations`, which discards (not applies) pending
      navigation bounds updates. Build Paths is safe because `UNavigationSystemV1::RebuildAll` calls
      `GatherNavigationBounds` first; FNS's `RebuildNavigationData` and the button call the actor's `RebuildAll`
      directly. Yes All shows B and rebuilds in the same frame, so the add for B's bounds is discarded: B's cell is
      missing from that and every later rebuild (2 chunks) until its bounds change again. Pre-existing in 1.x.
    - Correction: the earlier finding that a rebuild with B hidden builds B's cell without its geometry was the same
      artifact (the scripts hid B and rebuilt in one frame, so the bounds removal was discarded). Paced like a person,
      B's bounds are removed, its cell is not built, and with (a) B's stored chunk is cleared (B shown again: 2
      chunks), as Recast does for hidden levels. Before (a), B would have kept its old chunk.
    - Decided: keep (a) (hidden levels' stored chunks are cleared, as Recast does); fix the bounds with (i).
      Implemented: `AFlyingNavigationData::RebuildAll` saves the navigation system's public
      `PendingNavBoundsUpdates` before `Super::RebuildAll` and restores them if the flush emptied them, so the next
      navigation tick applies them before the generator reads the bounds. Narrower than re-sending every volume's
      bounds, which would make the navigation system notify all navigation data and Recast rebuild. 5.7's base does not
      flush, so it is a no-op there. Test `Streaming.RebuildKeepsBoundsUpdates` failed first; all 108 tests pass on
      5.8. Comments in `SaveStreamingLevelChunks`, `RebuildNavigationDataFromEditor` and `HiddenLevelRebuild`, and
      `LEVEL_STREAMING.md`, updated. Committed in 52e6162.
    - MCP editor at 52e6162, nothing saved (map files unchanged), `LogNavigation Verbose`:
      - Real dialog answered Yes All (posted keys): B's bounds added on the next tick ("Add bounds"), 3 chunks, Wall_B
        hit; a further rebuild with B visible the same.
      - Paced like a person: B hidden, rebuilt: 2 chunks; B shown: 2 (its stored chunk was cleared); rebuilt: 3, wall.
      - Hide and rebuild in one frame: the bounds removal now applies, so 2 chunks (previously 3, wall-less).
    - Not run: 5.7; an automated test of a hidden level's chunks being cleared; saving and reloading.
    - (ii): `LEVEL_STREAMING.md` updated.
- **Diagnostics: done in 1992000.**
  - `IsNavigationDataBuilt`'s comment (also its Blueprint tooltip) says that with chunk streaming it means at least one
    chunk is loaded, not all of the navigation.
  - `GetLoadedNavigationChunkCount()`, Blueprint-callable, returns the registry's resident chunk count. Test
    `Streaming.LoadedChunkCount` failed first against a stub; all 99 tests pass on 5.8 and 5.7.
  - `HasLoadedNavigationData()`, Blueprint-callable: the same check as `IsNavigationDataBuilt`, which keeps its name
    and is not deprecated (decided 2026-10-30, reversing the earlier deferral). Its assertions in
    `Streaming.LoadedChunkCount` failed first against a stub. `MIGRATION_2_0.md` has a "Checking for loaded navigation"
    section and a table row for streamed projects that call `IsNavigationDataBuilt`.
  - The plan's "`CurrentlyBuiltVoxelSize` becomes invalid when incompatible chunks are detected" is moot: chunks on
    another grid are rejected (58a4f9b), so the resident chunks always share one voxel size.
- **Dedicated server: validated 2026-10-30.** In the MCP project, PIE as a client with a dedicated server in the editor
  process, running S1:
  - **Server streaming off** (the engine default, `wp.Runtime.EnableServerStreaming=0`): the server keeps every cell
    loaded. All 32 Flying chunk actors were resident and every S1 query succeeded. The "unloaded goal" got a full
    142-point path, because nothing is unloaded on the server.
  - **Server streaming on** (`wp.Runtime.EnableServerStreaming=1`, `wp.Runtime.EnableServerStreamingOut=1`): the server
    streams around the player as a standalone game does. 12 chunk actors were resident, and the unloaded goal returned
    a 54-point partial path, matching the standalone baseline.
  - Clients have no navigation in this project (`bAllowClientSideNavigation=False`). Their queries log
    `LogFlyingNavSystem: Warning: NavSys == nullptr.` and return None, as expected.
  - No FNS errors, warnings or `ensure`s on the server. Not run: a cooked dedicated server (a Server target needs a
    source-built engine), chunks attaching and detaching while the server runs (the player did not move), and AI
    movement on the server.
  - Documented in `LEVEL_STREAMING.md` ("Dedicated servers"): all Flying navigation stays loaded unless server
    streaming is enabled, server-side AI then needs streaming sources, and clients need client-side navigation.
- **UE 5.7: done in 088985d.** The Editor and Shipping targets build on 5.7, and all 97 tests pass on 5.7 and 5.8. On
  5.7, where `GetFixedGridInfo` does not exist, grid discovery reads the LHGrid's origin and 2D flag through reflection
  (`WorldPartition.ChunkLattice` failed on 5.7 first; `WorldPartition.Grid2DRejected` is new). `UE_LOGF` has a 5.7 shim
  in `FlyingNavSystemDefinitions.h`. Not run on 5.7: the builder commandlet, PIE and a packaged build. The 5.7 host
  project is `C:\Users\Ben\AppData\Local\Temp\fns57`; `ue57.ps1` in the scratchpad syncs, builds and tests it (`-Tests`,
  `-Filter`). Run it with no other UBT running: both engines write the same UBT log.
- **World origin rebasing: stays unsupported** (error log, no shift). The plan still lists rebasing as step 8 work and
  "multiple world-origin shifts" in its test plan; the status pass removes them.
- **2D builder path (step 6): descoped.** Recorded in `WORLD_PARTITION_PLAN.md` and `LEVEL_STREAMING.md`;
  `FindWorldPartitionChunkGrid` rejects 2D grids and the Runtime Spatial Hash.
- **Local seam rebuilds on attach and detach: re-added 2026-11-02; S1 and C1 done in 52f1f05, sweep in a32dd55.** Every attach or detach publishes
  a snapshot whose `Build()` redoes the seams of every neighbouring resident pair and the connected components of all
  resident chunks (`PublishSnapshot`, `FMultiSVOSnapshot::Build`), so the game-thread cost of streaming one chunk grows
  linearly with what is loaded. `Benchmark.FlyingNav.AttachCost` (synthetic 8x8x8-voxel chunks, a fifth blocked):
  - Attaching one chunk took 0.28 ms with 8 resident, 2.1 ms with 64, 21.6 ms with 512 and 238 ms with 4096; detaching
    took the same, and about as long as attaching every resident chunk at once.
  - Of one publish at 512 resident: seams 15.5 ms, connected components 4.9 ms, copying the snapshot 0.004 ms.
  - Real chunks have far more boundary patches per face than these, and patches on a face are matched pairwise, so
    per-chunk costs are likely higher. Not measured on built data.
  - `WORLD_PARTITION_PLAN.md` asked for this (replacing one chunk recomputes only its six faces) and marked step 5
    "Done"; corrected there. The components need the same treatment: the plan keeps them chunk-local plus transient
    across seams.
  - Decided 2026-11-02: no budget yet. Seams: immutable face seams per touching chunk pair, shared between snapshots,
    so an attach or detach rebuilds at most six (S1). Connectivity: union-find over (chunk, local component) using
    component pairs recorded per face seam, instead of over every seam node (C1). Measure real patch counts first.
  - Equivalence test (7d4676a): `Streaming.SnapshotMatchesFullBuild` drives 300 random attaches, detaches and
    replacements (batches of 1 to 3, 4x4x4 cells, two fifths of voxels blocked) and compares each published snapshot
    with a from-scratch `Build()`, through queries: seam neighbors of every boundary node, and the same partition into
    global components. Passes on the current full rebuild; fails as it should against a publish that drops seams or
    merges components at one step (both checked, reverted).
  - Patch counts (`Benchmark.FlyingNav.PatchCounts`, MCP at 7d4676a, 2000 cm chunks, 31.25 cm voxels):
    `Lvl_FlyingStreamed` median 64 patches per face, max 88, 512 pairs compared; `Lvl_FlyingRender` median 4, max 386;
    `Lvl_FlyingOrdinary` median 34 but one face pair of 2144 patches each, 4.6 million pairs compared and 10 ms to
    build its seams for two chunks. Pairwise matching dominates on busy faces, and local rebuilds do not remove it.
  - Implemented in 52f1f05: `FFlyingFaceSeam` holds one touching pair's seams (adjacency for both sides and the
    local component pairs it joins), immutable and shared between snapshots. Each chunk has six face slots and a map
    of its boundary nodes' faces, so a seam lookup is one map lookup for interior nodes. The registry keeps each
    entry's seams and the keys changed since the last publish; `UpdateSeams` rebuilds only those keys' faces, each
    pair once. A publish copies the seam pointers and runs `BuildConnectedComponents`, now a union-find over
    (chunk, local component) using the face seams' pairs. `Build()` still builds everything from scratch.
  - Results (`AttachCost`, same synthetic chunks): attaching one chunk 0.037 ms with 64 resident (was 2.1), 0.13 ms
    with 512 (21.6) and 1.0 ms with 4096 (238); detaching the same. Components at 4096: 0.6 ms (61). Still linear
    in what is loaded, with a small constant (copying entries, index maps, components). Attaching everything at once
    is slower: 341 ms for 4096 (224), so loading a map with many inline chunks is about 50% slower. 110 tests pass,
    including `SnapshotMatchesFullBuild`. Query benchmarks: identical expansions and points; per-expansion time a few
    percent higher (A* 0.61 to 0.64 us in `FrontierCost`), within run-to-run noise. Not run: 5.7; the MCP editor.
  - Sweep matching: in 2.0 (decided 2026-11-02), implemented in a32dd55. `FMultiSVOSnapshot::MatchBoundaryPatches`
    sorts both faces' patches by MinU and compares each patch only with the other face's patches still open at its
    MinU (patches on one face do not overlap, so few are open), instead of every pair. `MakeFaceSeam` uses it.
    Test `WorldPartition.PatchMatching` compares it with every-pair matching on 200 random guillotine tilings of up to
    64x64 voxel faces (some tiles blocked, one trial in four with the same tiling on both faces): same pairs, each
    once. 110 tests pass on 5.8 and 5.7. `AttachCost` (at most 64 patches per face): attaching one chunk with 4096
    resident 0.67 ms (1.0 before the sweep); attaching all 4096 at once 229-245 ms, back near the 224 ms before S1.
    MCP at a32dd55, `PatchCounts` on `Lvl_FlyingOrdinary` (the 2144-patch face pair): seams 1.2 ms (10 ms pairwise).

## 3. Validation gaps

### Not run

- ~~The ordinary-world two-chunk build/save/reload/query cycle~~ and ~~non-partitioned static and dynamic generation~~:
  validated 2026-10-30 in `/Game/FNSTest/Lvl_FlyingOrdinary` in the MCP project (at eba5856). See "Ordinary-world
  regression" below. Still not run here:
  - ~~Streamed sublevels in a project map~~: validated in the editor, PIE and a packaged Development build
    2026-10-30 (see "Streamed sublevels" below).
  - ~~Loading monolithic data saved by 1.x~~: validated in the editor 2026-10-30 (see "1.x data" below). The data is
    discarded with a warning and must be rebuilt. A cooked build of an unrebuilt level has no Flying navigation.
- Rendering updates in a packaged build: toggling drawing at runtime (Blueprint and console paths added 2026-11-06 in
  b177692; seen on screen in `-game`, not run in a package) and chunks rebuilding or streaming in while drawn.
- ~~Multiple Flying agents, data layers, `-CleanPackages` with stray chunk actors, grid snapping in the editor, and the
  missing-chunks notification~~: run 2026-10-30, see "World Partition edge cases" below. The snapping box helper
  decisions are implemented in b5b247d.
- Batch raycast hit node refs through EQS. EQS does not expose them, so this cannot be checked through EQS; only
  `Query.Raycast` checks them.

### Ordinary-world regression (2026-10-30)

`Lvl_FlyingOrdinary` is a non-partitioned map:
- Navigation bounds span X -800 to 2800 and Y, Z -800 to 800, giving two 2000 cm chunks with the seam at X = 1000.
- A wall across the seam leaves a gap at Y 200 to 800.
- Flying settings: static, `MaxDetailSize` 50. The editor also auto-created a Recast "Walker" navmesh, unused here.

Results:
- **Build, save, reload, query.**
  - Building in the editor gave 2 chunks with a 31.25 cm voxel.
  - Through `FindPathToLocationSynchronously` (the navigation system), a path from (0, -200, 0) to (2000, -200, 0)
    succeeded: 23 points, not partial, crossing the seam at Y 248 around the wall's end.
  - After saving, loading another map and reloading, the 2 chunks were resident with no rebuild and the query
    matched exactly. The saved map holds `bHasBeenBuilt` and `BuildSettingsHash`.
  - The same query in PIE matched as well.
- **Dynamic generation.**
  - With `RuntimeGeneration = Dynamic`, `bBuildOnBeginPlay` and the editor data cleared, PIE built 2 chunks on
    BeginPlay and the query matched.
  - Moving geometry at runtime does not rebuild: `RebuildDirtyAreas` is an empty `TODO`, as in 1.x on `main`, so this is
    not a regression. Documented in `MIGRATION_2_0.md` ("Dynamic runtime generation").
  - After the wall was moved to close the gap, an explicit `RebuildNavigationData` in PIE rebuilt it, and the path went
    around the wall at Y -849, just outside the bounds, as documented for non-exclusive bounds.
  - These dynamic settings were not saved.
- **No FNS warnings, errors or `ensure`s.** Two engine `ensure`s came from the harness: the renderer's `AppTime` one
  on map change, and a `NavigationSystemV1` default-object one from calling its static functions from Python. Python
  calls sent while PIE was starting crashed the editor in RiderLink twice (not FNS); start PIE, wait for its start log
  line, then query.

### Rendering checks (2026-10-30)

Run in the MCP project at eba5856, with the issue 5 fix and (for the opt-in) `WITH_FLYING_OCTREE_RENDERING=1` applied to
its clone temporarily, then reverted.
- **Editor** (`Lvl_FlyingOrdinary`):
  - The octree draws: sub-nodes in leaves around the wall, blocked in red and free in green (`BlockedColor`,
    `FreeColor`; not a colour per chunk).
  - Turning `bEnableDrawing` off removes the drawing; turning it on draws it again.
  - After moving the wall and rebuilding, the drawing follows the wall. With the wall wholly in one chunk, the other
    chunk draws nothing (issue 5, fixed).
- **Compile matrix:** the Game target builds in Development and Shipping with the macro omitted and with `=1`, and
  the Editor target builds with `=1`.
- **Opted-in Development package** of `Lvl_FlyingWP` with game-world drawing and node drawing on, running scenario S6
  (unload by teleporting the player to X -1800, reload by teleporting back):
  - Before the issue 6 fix it crashed while loading the map.
  - With the fix, the octree draws in the game, the scenario reports 12 chunk actors, 8 after the unload and 12 after
    the reload, and nothing asserts or warns.
  - From the same position before the unload and after the reload, the drawing matches, so reloaded chunks are drawn
    again.
  - Not shown: that unloaded chunks stop drawing. A player's streaming source is its camera, which moves with the
    teleport, and the nearest nodes hide the rest of the view. A fixed overview camera with a separate streaming source
    would show it.
  - The scenario's packaged log needs `-ABSLOG` without `-log`; `-log` opens a console that becomes the process's main
    window.
- **Opted-in Shipping package** of `/Game/FNSTest/Lvl_FlyingRender` (`Lvl_FlyingOrdinary` with the wall in one chunk,
  `bAllowDrawingInGameWorld`, a fixed camera and `GameModeBase`):
  - The saved octree draws, from the fixed camera, with an empty chunk present, and the visualization material is
    cooked. It only ran because Shipping compiles out the game-thread check that issue 6 trips.
  - Shipping ignores a map on the command line (`UE_ALLOW_MAP_OVERRIDE_IN_SHIPPING` is 0), so `GameDefaultMap` was
    pointed at the map for the package and restored afterwards.
  - The staged build in `Saved/StagedBuilds/Windows` is now the fixed, opted-in Development package of `Lvl_FlyingWP`.
- **Not covered:** toggling drawing at runtime in a package, rebuilding chunks while drawn in a package, and seeing
  unloaded chunks stop drawing.

Also found:
- **`SetNavRenderingEnabled` is not Blueprint-callable.** It is a plain C++ method on `ANavigationData` in UE 5.8, so the
  local `README.txt`'s "SetNavRenderingEnabled() can toggle drawing at runtime" is C++ only. **Added 2026-11-06 in b177692:**
  `AFlyingNavigationData::SetDrawingEnabled` (BlueprintCallable, Display), which calls it, and the
  `FlyingNav.Draw [0|1]` console command, which sets every Flying navigation data in the world or toggles each with no
  argument. Test `Render.DrawingToggle` failed first against a stub; 113 tests pass on 5.8 and 5.7. Seen on screen in
  windowed `-game` runs of MCP `Lvl_FlyingRender` (editor binary, not a package) with `show Navigation`: the octree
  draws, `FlyingNav.Draw 0` removes it, and a following bare `FlyingNav.Draw` brings it back. Those runs also show the
  engine's "NAVMESH NEEDS TO BE REBUILT" on-screen message. It comes from the map's Static `RecastNavMesh-Walker` (MCP's
  second supported agent), not FNS: with `-ini:Engine:[/Script/NavigationSystem.RecastNavMesh]:RuntimeGeneration=Dynamic`
  it goes away and the octree still draws.
- **The editor viewport does not render while the editor is in the background.** "Use Less CPU when in Background"
  pauses it, so viewport screenshots and `HighResShot` come back black or never run. Turning the throttle off in memory
  (`bThrottleCPUWhenNotForeground` on `EditorPerformanceSettings`) fixed it for the session. The `ShowFlag.Navigation 1`
  and `ShowFlag.Lighting 0` console variables then show navigation in the unlit test level. Screenshots also lag a
  frame or two behind changes.

### Streamed sublevels (2026-10-30)

`/Game/FNSTest/Lvl_FlyingStreamed` in the MCP project (at c65f744) is a non-partitioned persistent level with two
Blueprint-streamed sublevels, `_A` and `_B`.
- **Setup:** one Flying navigation data actor in the persistent level (auto-created there), static, 2000 cm chunks,
  `MaxDetailSize` 50. Each level has its own bounds volume within one chunk cell (persistent X -2900 to -1100, A
  -900 to 900, B 1100 to 2900) and a wall. The walls alternate sides, so a path from the persistent cell to B weaves
  through A.
- **Build and save:** built with both sublevels loaded and visible: 3 chunks. A path from the persistent cell to B
  succeeded (25 points). After saving, A's and B's packages each hold one `UFlyingNavigationDataChunk` in
  `NavDataChunks`; the persistent package holds none, its chunk staying inline on the actor.
- **Reload:** after loading another map and reopening it, both sublevels loaded in the editor, 3 chunks were resident
  without a rebuild, and the path matched.
- **PIE:** only the persistent chunk was resident at start (A and B are not initially loaded). A query within it
  succeeded and one into B failed.
  - Streaming A in gave 2 chunks; streaming B in gave 3, and the path to B succeeded with 25 points, as in the editor.
  - Unloading A gave 2 chunks. The path to B then failed, since the cell between is unloaded; a path within B still
    worked.
  - Streaming A back in gave 3 chunks, and the path to B succeeded again.
- **Packaged Development build:** the same sequence, driven by the test-only console command
  `FNSTest.StreamedSublevels` in the MCP project's game module (`Source/FlyingNavSystemMCP/FNSStreamedSublevelsTest.cpp`,
  run with `-ExecCmds`), gave identical results: chunks 1, 2, 3, 2, 3; the path to B failed, failed, succeeded with 25
  points, failed and succeeded with 25 points; B to B succeeded whenever B was loaded. The log had no warnings, errors or
  `ensure`s at all.
- **No FNS warnings, errors or `ensure`s;** in PIE only the two harness `ensure`s seen before.
- **Harness notes:**
  - With the editor in the background, PIE ticks at 3 fps and streaming barely progresses. Turning off the editor's
    background throttle in memory fixed it.
  - `GameplayStatics.load_stream_level` from Python works with a default `LatentActionInfo`, one request at a time;
    a second request with the same default info is dropped while the first is pending.
  - The `StreamLevelIn` cheat did not stream the levels here.

### 1.x data (2026-10-30)

A scratch UE 5.8 host project (`%TEMP%ns1x`) with the plugin exported from `main` (1.0.23), configured as a 1.x
project: `NavigationSystemClassName=/Script/FlyingNavSystem.FlyingNavigationSystem` and the Flying agent only in
`[/Script/FlyingNavSystem.FlyingNavigationSystem]`.
- **1.x:** a new map, `/Game/Legacy/Lvl_Legacy1x`, with one bounds volume (2560 x 2560 x 1280 cm) and a wall. The
  Flying navigation data was auto-created, `MaxDetailSize` set to 50, built (40 cm voxels) and saved under
  `FlyingNavigationSystem`. Around the wall: 3 points; open space: 2 points.
- **Upgrade:** the plugin replaced by `world-partition` (2.0.0), and `MIGRATION_2_0.md` steps 2 to 5 applied to the config.
- **Load in 2.0:** the world's navigation system is `NavigationSystemV1`; the actor and its `MaxDetailSize` of 50 are
  kept. The 1.x octree is skipped: 0 chunks, not built, both paths fail. `LogFlyingNavSystem` warns once, "Skipping
  incompatible SVO data version 2 (supported 3-4); navigation must be rebuilt". No other warnings, errors or `ensure`s.
  Nothing rebuilt by itself within 15 s.
- **Rebuild, save, reload:** 1 chunk, 50 cm voxels; around the wall 13 points, open space 2. After saving, loading
  another map and reopening it: the same, with no warning and no rebuild.
- **Cooked without rebuilding (2026-10-30):** a Development package of the scratch host with the 1.x map restored.
  The cook logs the warning once. The cooked game has the navigation data actor with 0 chunks, not built, both paths
  fail, and it logs nothing about it at runtime.
- **Editor "needs rebuild" message (2026-11-02, scratch host with the 2.0 plugin from 2026-10-30):** opening the 1.x
  map logs the warning, the actor is not built and has 0 chunks, and nothing rebuilds. With Update Navigation
  Automatically on (the default) the viewport shows no message: the engine only shows "NAVMESH NEEDS TO BE REBUILT"
  when auto-update is off or the dirty data can't rebuild. With it off, the message shows. Recast does the same for an
  incompatible navmesh version (warning, data discarded, no rebuild on load).
- **3 versus 13 points: the smoothing default flipped.** 4a27650 ("Implemented MultiSVO A* algorithm") replaced
  `FSVOQuerySettings`' constructors with in-class defaults and `bSmoothPath` went from `false` to `true`; every other
  default kept its 1.x value. With smoothing off, the upgraded map's path is 3 points, `(-600,0,-72)`, `(300,100,28)`,
  `(600,0,-72)`; with it on, 13 through the same middle point, about `SmoothPathSampleLength` (100 cm) apart.
  Unchanged settings are not saved, so every 1.x actor's `DefaultQuerySettings`, and any query settings left at
  their defaults, switch to smoothed paths on upgrade. **Reverted to `false` (decided 2026-10-30, 0b643a4)**, the 1.x
  default, so upgraded projects keep their paths and new projects opt in. Failing test first:
  `PathComputation.SmoothingOffByDefault` checks the struct default and the navigation data's class default. All 101
  tests pass on 5.8 and 5.7. The MCP project's maps and scenario results so far used the old `true` default.
- **Harness note:** `LevelEditorSubsystem.load_level` and `save_current_level` pump Slate, so a Slate post-tick
  callback that calls them re-enters itself; the nested save crashed the editor (`SaveWorld`). Guard against re-entry.

### Recast and Flying together (2026-10-30)

`Lvl_FlyingWP` in the MCP project (plugin clone at c65f744), run with `-game` on the editor binaries, driven by the
test-only console command `FNSTest.RecastFlying` (`Source/FlyingNavSystemMCP/FNSRecastFlyingTest.cpp`; `FNSTest.Probe`
maps the streaming). `BP_ThirdPersonCharacter` is the walker, `BP_FNSFlyer` the flyer; only the player streams.
- **Layout:** Recast floor exists only for |x|, |y| < 2000 (z 10 to 210); the outer Recast chunk actors hold nothing
  walkable. With the player at x = -4000, the x 0-2000 cells (Recast and Flying) stream out and x -2000-0 stay.
- **Finding: the third-person character gets Flying navigation by default.** Its agent is radius 35, height 180; the
  agents are Flying "Default" 35/144 and Recast "Walker" 42/192, both `bCanFly=False`. `GetNavDataForProps` prefers an
  exact radius match over a fitting height, so it picks Flying, and the character's MoveTo walks a Flying path (it
  arrived). Nothing in `MIGRATION_2_0.md` covers ground pawns: it only tells flying pawns to set Preferred Nav Data. The
  engine's own separation is `bCanFly`: agents and pawns with different `bCanFly` never match, but no movement
  component sets it, so flying pawns would need it set by hand. **Documented 2026-10-30 (decided):**
  `MIGRATION_2_0.md` "Flying and Recast agents in one project" now offers both setups, flying pawns opting in with
  Can Fly or ground pawns opting out with Preferred Nav Data `RecastNavMesh`.
  - Can Fly checked with the MCP Flying agent's `bCanFly` temporarily `True` (config restored after): the walker got
    Recast with no Preferred Nav Data, the flyer with Can Fly got Flying, and both scenarios ran as with the opt-out
    setup. The existing Flying navigation data still registered (agent equivalence ignores `bCanFly`); no warnings.
  - A flyer without Can Fly (but Preferred Nav Data Flying) still got Flying, only through the engine's fallback to
    the Default Agent Name's navigation data, which is Flying in this project.
- **With the walker's Preferred Nav Data set to `RecastNavMesh`** (`-FNSWalkerRecast`):
  - Together: walker on Recast (4 points, across the y = 0 seam) and flyer on Flying (2 points), at the same time;
    both succeeded within the 50 cm acceptance radius.
  - Streaming: both headed diagonally into the x 0-2000 cells and the player left 0.2 s later. The flyer got a
    partial path to the frontier, kept going, and reached the goal after the player returned. The walker's Recast path
    was invalidated when its tiles detached and the move ended `Aborted[UserAbort InvalidPath]`, since Recast cannot
    path to a goal in unloaded tiles (path following aborts when the repath is not accepted; inferred from the engine
    code, no Recast-only control run).
  - Each pawn only ever used its own navigation data. No navigation or FNS warnings, errors or `ensure`s.
- **Not covered:** a Recast path whose goal stays loaded while a middle cell unloads (the floor is only two cells
  wide); Behavior Tree MoveTo (only `AAIController::MoveToLocation`); a packaged build.

### World Partition edge cases (2026-10-30)

`Lvl_FlyingWP` in the MCP project (plugin clone at 0b643a4), edited through editor Python and built with the builder
commandlet. The map, its external actors and objects, and `DefaultEngine.ini` were backed up first and restored
byte-for-byte afterwards; the test data layer asset was deleted.
- **Two Flying agents:** a second agent, "Flying2" (radius 100, height 200), added to the config. The editor
  auto-created its navigation data; it was given `bWorldPartitioned` and the first data's settings and saved. Recast's
  builder then deleted all 32 Flying chunk actors, and the Flying builder recreated 32, each holding both agents' data
  chunks; the 12 Recast chunk packages were untouched. In `-game`, both had 12 chunks at home, 4 with the player at
  x = -4000 and 12 again on return, and both found the same 2-point path at home. Away, the first agent returned a
  partial path and Flying2 none, matching each one's `DefaultQuerySettings.bAllowPartialPaths` (on and off).
  Because each cell's chunk actor holds every agent's data, the builders cannot lose one agent's chunks without the
  others', so the missing-chunks warning's "any chunk actor counts" shortcut only matters for hand-edited data.
- **Data layers (`BaseNavmeshDataLayers`):** a 400 cm cube at (1000, -1000, 1000) in a new runtime data layer.
  - Loaded in the editor (the default), the builder includes it whether or not it is listed. The same is true of
    Unreal's own navigation builder: `IncludedDataLayers` only forces layers in, and the Flying builder's data-layer
    code is the same as the engine's.
  - Not initially loaded and not listed: the builder logged `DataLayer 'DL_FNSObstacle' Loaded: 0`, and a Flying
    raycast through the cube was clear for both agents.
  - Not initially loaded and listed: `Loaded: 1`, and the raycast hit the cube's face (y = -1250) for both agents.
    The cube itself is not loaded at runtime (the layer is not initially activated), as the setting intends.
- **`-CleanPackages` with a stray chunk actor:** a Flying chunk actor placed at (1000, 1000, -5000), below every pass
  (each pass is a 4.08 km cube from z = 0). The clean logged "Removing 1 Flying navigation chunk actors outside the
  build passes" and left 0 Flying chunk packages and the 12 Recast ones. A stray inside a pass, at
  (40000, 40000, 1000), was deleted by the pass itself.
- **Grid snapping in the editor:** off-grid bounds volumes snapped to the World Partition grid (2000 cm cells) with
  rotation and scale reset: Expand and Round matched the expected cells; Shrink, with no whole cell inside on one
  axis, kept one cell as documented. `FlyingNav.SnapSelectedVolumes` snapped a selected volume, and undo restored it
  exactly.
  - **Finding:** the box helpers (`SnapBoxToGrid`, `IsBoxSnappedToGrid`, `GetOverlappingCellCoordinates`,
    `DoBoxesShareCells`) take `GridOrigin` as the center of cell 0 (the non-partitioned chunk convention) and default
    to 102400 cm, so a box on the World Partition grid reads as not snapped unless `GridOrigin` is
    (1000, 1000, 1000). Neither the parameter name nor the comments say so, and unlike `SnapVolumeToGrid` they have no
    "use the navigation data's grid" option.
  - **Decided 2026-10-30:** keep the box helpers for Blueprints and editor tools, with previews of unbuilt grids. One
    Flying chunk grid per world: without World Partition, World Settings' `NavigationDataChunkGridSize` becomes the
    source (each actor's `NavigationChunkSideLength` a synced copy for packaged runtime builds); with World Partition,
    the runtime hash grid. `bWorldPartitioned` stays per actor, as Recast's flag. `GridOrigin` is dropped.
  - **Implemented (committed in b5b247d), failing tests first** (`Streaming.WorldChunkGrid`, `Editor.GridSnappingUtility`):
    - `FlyingNavGridSnapping::GetWorldChunkLattice(World)`: the runtime hash grid in a partitioned world where any
      Flying navigation data has `bWorldPartitioned` (or, with none placed, the class default has it); otherwise
      `GetUnpartitionedChunkSideLength(World)`: World Settings' `NavigationDataChunkGridSize`, at least
      `MinChunkSideLength` (1000 cm), centered on the origin. No placed actor or built navigation is needed.
    - The volume functions and the four box helpers resolve a side length of 0 (now every default) to it; the box
      helpers take a world context. An explicit side length is the non-partitioned grid of that size. `GridOrigin` is
      gone from all eight Blueprint functions and from the C++ side-length overloads; the lattice overloads stay.
    - `NavigationChunkSideLength` is read-only (no longer `Config`). In the editor the actor reads World Settings
      live; `PostLoad` and `PreSave` copy it into the property for packaged builds. The generator's `ensure` became a
      warning when World Settings asks for less than the minimum.
    - All 106 tests pass on 5.8 and 5.7 (105 + 1 expected warning). In the MCP project's editor (changes applied to its
      clone temporarily, then reverted and rebuilt), Python's `is_box_snapped_to_grid(world, box)` now reports
      `Lvl_FlyingWP`'s bounds volume snapped, an explicit 2000 does not, and its default grid has 32 cells, as many as
      the builder's chunk actors.
    - MCP maps migrated: `Lvl_FlyingOrdinary`, `Lvl_FlyingStreamed` and `Lvl_FlyingRender` had 2000 cm set on their
      Flying actors with World Settings at 102400, so their World Settings now say 2000 (persistent maps resaved;
      backups in the scratchpad's `wpflag\maps_before_ws`).
    - **Migrated maps checked with b5b247d (2026-11-02):** each of the three opened in the MCP editor with its Flying
      actor reading 2000 cm, built (2, 3 with both sublevels, and 2 chunks), no rebuild started, the package not
      dirtied and no viewport message; no map file changed. `-game` `FNSTest.StreamedSublevels` on
      `Lvl_FlyingStreamed` gave chunks 1, 2, 3, 2, 3 and the same path successes as before; the path to B is now 5
      points, not 25, because smoothing is off by default again.
    - **Details panel (2026-11-02):** in `Lvl_FlyingOrdinary`, World Partitioned is greyed out and unchecked; in
      `Lvl_FlyingWP` it is editable and checked. Navigation Chunk Side Length (Streaming, Advanced) is read-only in
      both, showing 2000 cm; in `Lvl_FlyingWP` its label is also greyed, since the World Partition grid is used.
    - `LEVEL_STREAMING.md` says the chunk size comes from World Settings and describes the snapping defaults.
  - **`bWorldPartitioned` gaps closed (committed in d457749), failing tests first:**
    - Outside partitioned worlds the flag is cleared on spawn (`PostInitProperties`) and load (`PostLoad`), and can
      only be edited in partitioned worlds (`bAllowWorldPartitioned`), as Recast does. Loading now skips saved inline
      chunks only when the flag is set and the world is partitioned, so a project ini that defaults the flag on no
      longer discards non-partitioned maps' navigation before `PostLoad` clears the flag. Tests
      `WorldPartition.FlagOnlyInPartitionedWorld` and `WorldPartition.FlagDefaultKeepsSavedChunks`.
    - A resident (flag off) Flying actor in a partitioned world loads the navigable world before an editor rebuild
      (`LoadBeforeGeneratorRebuild`, as Recast), and skips it without navigation bounds, where the loader would
      `ensure`. Test `WorldPartition.ResidentBuildLoadsNavigableWorld`.
    - All 104 tests pass on 5.8 and 5.7 (103 + 1 expected warning).
    - In the MCP project, with `bWorldPartitioned=True` defaulted in its ini (changes applied to its clone and ini
      temporarily, then reverted and rebuilt): before, `Lvl_FlyingOrdinary` opened with the flag on and 0 chunks;
      after, flag off and its 2 chunks kept, while `Lvl_FlyingWP` kept the flag. A resident rebuild of `Lvl_FlyingWP`
      loaded nothing before (15 actors, every ray through the pillar region clear) and loaded the navigable world
      after (121 actors, the rays blocked). `-game` streaming of `Lvl_FlyingWP` was unchanged (12, 4, 12 chunks).
    - Details panel: checked 2026-11-02 (see the grid entry above).
    - `LEVEL_STREAMING.md` now tells World Partition projects to default the flag on in their ini, and describes the
      resident mode.
- **Missing-chunks notification:** after a Flying build then Recast's builder, opening the map in the editor logged
  the warning once per Flying navigation data and showed one notification after the main window opened: "Flying
  navigation chunks are missing, probably deleted by Unreal's navigation builder. Run the Flying navigation builder
  after it. See the Output Log for details."

### Partly covered

- ~~**Recast and Flying agents together**~~: the rest ran 2026-10-30 (see "Recast and Flying together" above).
  The agent-matching finding there is documented.
- ~~**Packaged build:**~~ S1, S2, S5, S6, S10 and S11 passed earlier; S3, S7 and S12 passed 2026-10-30 in a Development
  package of `Lvl_FlyingWP` (MCP plugin clone at 0b643a4):
  - S3 with `-ini:Game:[/Script/FlyingNavSystem.FlyingNavSystemSettings]:MaxConcurrentPathfindingQueries=1`, quitting
    0.3 s after the 200 queries were queued (`FNSTest.QuitAfter`, a test-only console command): 167 outstanding, normal
    exit (code 0), 0 callbacks after teardown, all 33 delivered results `Success`, no warnings. A packaged build runs
    the queries much faster than PIE (about one per frame, all 200 in 1.5 s).
  - S7 as in PIE: 8 chunk actors after unloading, a partial path ending on the frontier at x = 2000 while paused,
    then it moved after unpausing and reached the goal after the reload.
  - S12 identical to PIE: 316 points, and per 30-degree sector the same radii and extents.
- **Performance:** attach and detach time is measured (`Benchmark.FlyingNav.AttachCost`, 2026-11-02, report only,
  synthetic chunks; results in section 2, "Local seam rebuilds"). Run benchmarks with
  `Automation RunTests Benchmark.FlyingNav`; the regular suite skips them. Measured 2026-11-06 on 5.8 (benchmarks in
  1d03463; `FFlyingNavigationChunkRegistry::GetAllocatedSize` is now exported for them):
  - Query time across many chunks (`QueryScaling`, cubes of 8 to 4096 cluttered 8x8x8-voxel chunks): a short search
    between two neighbouring chunks takes the same time in every cube (A* 0.017 to 0.019 ms, 34 expansions), so resident
    chunks a search does not reach cost it nothing. Corner to corner: A* 0.68 ms with 8 chunks, 13 ms with 64, 127 ms
    with 512 and 1.46 s with 4096 (1.67 million expansions); Theta* 132 ms and Lazy Theta* 98 ms at 4096. Time per
    expansion grows with the search (A* 0.46 to 0.87 us). A* expands most of the volume (205,000 of 262,000 voxels at
    512 chunks): six-connected voxel moves against a straight-line heuristic.
  - Loaded memory in X/Y/Z (`LoadedMemory`, the same chunk data in lines along X, Y and Z and in a cube): per chunk it
    stays flat from 8 to 4096 chunks and is the same along each axis, 31.7 KB (20.0 SVO data, 11.7 seams and lookups).
    In a cube, where chunks share up to six faces rather than two, it is 42.8 KB at 4096 (22.7 seams and lookups). These
    chunks have a patch per boundary voxel, so their seams are as fragmented as possible.
  - Bake time and peak memory (WP builder on MCP `Lvl_FlyingWP`, `bake_measure.ps1` in the scratchpad): 32 chunks of
    2000 cm with 31.25 cm voxels in 4 passes, 0.52 s from the builder's start to its last save; the process peaked at
    2.5 GB, 274 MB above its working set when the builder started (sampled every 100 ms, and including World Partition
    loading each pass). Not measured: a large map; none exists.
  - Empty versus geometry-heavy SVO size (`PatchCounts`, which now reports SVO data per chunk, MCP at 1d03463, 2000 cm
    chunks, 31.25 cm voxels): an empty chunk in `Lvl_FlyingRender` is 0.3 KB against 280 KB for its chunk with
    geometry. Chunks with geometry: `Lvl_FlyingOrdinary` 191.5 KB each (2), `Lvl_FlyingStreamed` 253.4 KB each (3).
    Within each map every chunk with geometry has the same size to 0.1 KB; not checked whether their geometry is the
    same. `Lvl_FlyingWP` reports no chunks: the editor world loads none of its cells from the command line.

## 4. Cleanup and tech debt

- ~~**Debug scaffolding on the shipping actor.**~~ Removed in 4df9da1: `AFlyingNavigationData::MultiSVOTest()`, its
  `MultiSVOTestStart`/`MultiSVOTestGoal` properties, and the declaration of `FlyingNavSystem::Gauss`, which had no
  definition or callers. Its mention in `QUERY_MIGRATION_GUIDE.md` is gone too. Editor build and all tests pass.
- **Dead code (2026-11-06, b97c622).** 110 tests pass on 5.8.
  - ~~`AFlyingNavigationData::DrawDebug()`~~: removed. No callers; its body was a commented-out `TODO`.
  - ~~The `TODO: Level streaming` stub in `OnOctreeGenerationFinished`~~: removed. `SetChunks` already stores streaming
    levels' chunks (`SaveStreamingLevelChunks`), as Recast's `OnNavMeshGenerationFinished` stores its tiles.
  - ~~`TODO: Handle world offset properly` on `FSVOData::Layout`~~ (rebasing is unsupported) and ~~`TODO: Check if this
    is needed for neighbor links` on `FSVOLeafNode::Parent`~~ (it is: it locates the leaf, `SVOData.cpp`, `SVOGraph.cpp`):
    replaced with comments saying so.
  - `TODO: Use the proper path` beside the `bBuildOnBeginPlay` rebuild. Corrected 2026-11-06 from engine source (5.8):
    `bForceRebuildOnLoad` is not an equivalent. Only `UNavigationSystemV1::RebuildAll(bIsLoadTime = true)` reads it
    (through `NeedsRebuildOnLoad`), and in a game world that runs only when some navigation data was spawned at runtime
    (`RequiresInitialRebuild`); otherwise only in the editor with auto-update on. Saved Flying navigation data in a game
    is not rebuilt by setting it. 5.7 runs that load-time rebuild only in the editor.
    Decided 2026-11-06: deprecate `bBuildOnBeginPlay` in favour of `bForceRebuildOnLoad`, read by FNS. Implemented
    in b16084a: `BeginPlay` rebuilds when `bForceRebuildOnLoad` is set (and runtime generation is supported).
    `bBuildOnBeginPlay` keeps its name, so config and saved levels still load it (config loading does not follow
    property redirects), but is hidden from the editor; `PostInitProperties` and `PostLoad` move a set value to
    `bForceRebuildOnLoad`. Test `Streaming.BuildOnBeginPlayDeprecated` (from a template standing in for the ini, and
    from `PostLoad`) failed first; 112 tests pass on 5.8 and 5.7. Behaviour changes: with `bForceRebuildOnLoad` set, the
    engine also rebuilds the data when a map opens in the editor with auto-update on, which `bBuildOnBeginPlay` never
    did; on 5.8, navigation data spawned at runtime gets two rebuild requests at start (the navigation system's initial rebuild
    and `BeginPlay`). Run 2026-11-06 in MCP at b16084a, `Lvl_FlyingOrdinary` with ini overrides on the command line, no files
    saved: in `-game`, no override logs no rebuild; Dynamic with `bForceRebuildOnLoad=True`, and Dynamic with the
    deprecated `bBuildOnBeginPlay=True`, each log one `ANavigationData::RebuildAll` at start and no FNS errors. Opening
    the map in the editor (command line) with `bForceRebuildOnLoad=True` logs the engine's `RebuildAll building NavData`;
    without it, none. Not checked: that the game builds complete (FNS logs nothing on completion). `MIGRATION_2_0.md` documents it (table row and "Dynamic runtime generation").
    Reviewed 2026-11-06: a second reviewer proposed queuing the build from generator initialization, as Recast's
    `FRecastNavMeshGenerator::Init` does; kept `BeginPlay` (decided), which forces a rebuild when opted in, as before.
- **Engine parity gaps.**
  - Nav areas and query filters are ignored (`TODO: NavAreas not supported`).
  - `CalcPathCost` returns the path length (`TODO: Modifiers`).
  - The function library has no async Behavior Tree or `AIMoveTo` path (`TODO: Async pathfinding in Behavior Trees and
    AI Move To`); MoveTo uses the engine's synchronous route.
- **Versioning (decided 2026-10-30, eba5856).** `VersionName` is `2.0.0` and the whole plugin is marked
  experimental (`IsExperimentalVersion`; `IsBetaVersion` cleared). The "TODO: Experimental" labels on
  `bWorldPartitioned` and `NavigationChunkSideLength` stay until beta testers have used 2.0; revisit both then.
  The integer `Version` is still 1.
- **Smaller `TODO`s.**
  - Snapshot pooling (`FlyingNavigationChunkRegistry.cpp`).
  - A neighbour iterator to avoid allocations (`MultiSVOSnapshot.cpp`).
  - Coarse chunk culling in the octree renderer.
  - ~~An unverified `NodeIndex` overflow note (`SVOLayout.h`)~~: checked 2026-11-06, the note was wrong. `MAX_LAYERS`
    (15) only has to fit `FSVOLink`'s 4-bit layer index. Nothing bounds the 22-bit node index (4,194,304 nodes per layer)
    but the geometry, and only a `checkf` in `FSVOLink` guards it: fatal in development builds, unchecked in Shipping.
    `GetNumLayers` allows up to 2^15 voxels per chunk side. Estimate, not measured: a chunk densely full of geometry
    (foliage) could overflow the leaf layer from about 650 voxels per side (2000 cm chunks at 3.125 cm voxels). The
    comment now says this. Decided: fail the build with an error. Implemented in b97c622: a raster job whose own
    leaves would overflow stops before building links (`FOutput::bNodeLimitExceeded`); `CollateRasterData` returns
    false if any job stopped or the jobs' leaves together exceed `FSVOLink::MaxNodesPerLayer` (the leaf layer is the
    largest); `BuildSVOFromRasterOutput` then logs an error naming the chunk and suggesting a larger `MaxDetailSize` or
    smaller chunks, and returns null, which the generator and the World Partition builder already treat as a failed
    build. Test `Build.NodeIndexLimit` (collating outputs that exactly fill a layer, that overflow it only together, and
    one flagged job) failed first against a stub; 111 tests pass on 5.8 and 5.7. Not run: a real build that overflows.
  - Reusing the active builder (`FlyingNavigationDataGenerator.cpp`).
- ~~**Design choice to confirm.**~~ Decided 2026-10-30: a search stopped by `CostLimit` keeps reporting `BudgetExhausted`,
  like `MaxIterations`. Recast has no cost-limit status at all, and nothing in the plugin branches on the reason.
  Every `EFlyingNavigationQueryReason` value now has a comment (and Blueprint tooltip) saying when it is reported
  (a44a0ad).

## 5. Docs and bookkeeping

- ~~**`MANUAL_TEST_CHECKLIST.md`.**~~ All eight items ticked 2026-10-30, each with its scenario result from 2026-10-22.
  "Moving towards unloaded space" was run through `AITask_MoveTo`, which Behavior Tree MoveTo uses, not an actual
  Behavior Tree.
- ~~**`QUERY_MIGRATION_GUIDE.md`.**~~ All checklist items ticked: the ordinary-world cycle and World Partition
  attach/detach and path following in PIE.
- ~~**`WORLD_PARTITION_PLAN.md`.**~~ Status pass done 2026-10-30: a Status section with markers
  (Done, Changed, Deferred), statuses on every implementation step, a test plan status, rebasing struck out, and
  release constraints for rebasing and engine versions.
- ~~**User-facing docs stay out of git for now (decided 2026-10-30).**~~ Committed 2026-11-08 (1c9d968) in the
  plugin's `Docs/` folder: `MIGRATION_2_0.md`, `LEVEL_STREAMING.md` and `OCTREE_VISUALIZATION.md`.
  `QUERY_MIGRATION_GUIDE.md` is internal and now lives in the Nav3D project root.
- **MCP test project.** Its FNS checkout is its own clone, at eba5856 on 2026-10-30. `/Game/FNSTest/Lvl_FlyingOrdinary` is the non-partitioned test map (section 3). The project keeps a second agent,
  "Walker" (Recast, World Partitioned), with its navmesh and 40 chunk actors saved in `Lvl_FlyingWP`, and
  `BP_FNSFlyer` prefers Flying navigation data. The pre-Recast `DefaultEngine.ini` backup is
  `C:\Users\Ben\AppData\Local\Temp\claude\P--FlyingNavSystem-FlyingNavSystemNav3D\c0aa0ffb-9a7c-46d4-8ce2-8f8f5160b97e\scratchpad\DefaultEngine.ini.before-recast`.
  The builder checks are `check_builder.ps1`, `builder_order.ps1` and `clean_check.ps1` in the same folder.

## 6. Deferred on purpose

Not release work for 2.0:

- Runtime geometry regeneration. `DYNAMIC_RUNTIME_GENERATION_REPORT.md` compares options A to E and lists four decisions
  for the owner first: the target workload, behaviour while a region rebuilds, whether distant destinations must work
  outside active coverage, and whether standard invoker compatibility is required.
  - Its extension points from the plan's step 9 go with it: a dirty-region-to-chunk-key API, and a chunk source type and
    revision in the registry. Chunk snapshot IDs currently do the revision job for invalidation.
- The always-resident coarse chunk manifest and global routing through unloaded space.
- The octree renderer plan's later milestones.
- **Incremental builds** (plan step 8). The builder rebuilds every pass; a full rebuild is correct, only slower on big
  worlds. A dirty-region rebuild needs commandlet input for the region and updates to neighbouring seams.
- **Parallel chunk builds** in the World Partition builder. It builds one chunk at a time (`WaitAndGetResult` in
  `FlyingWorldPartitionNavigationDataBuilder.cpp`), but each build already rasterizes across `MaxThreads`, so building
  chunks in parallel would gain less than the plan assumes. Worth one measurement of bake time and peak memory on a
  larger map: each pass loads a 4080 m cube by default (`NavigationDataBuilderLoadingCellSize`), untested in a large
  world.
- **Build at startup when no usable data is loaded** (from the `bBuildOnBeginPlay` review, 2026-11-06). Recast's
  generator `Init` marks the navigable bounds dirty when it has to recreate the mesh, so dynamic Recast data with
  nothing saved builds itself; FNS's generator does not, and builds at startup only with `bForceRebuildOnLoad`. Would
  queue the generator's pending build from `ConditionalConstructGenerator`, not the actor's `RebuildAll`, which
  reconstructs the generator. Not for World Partition, whose chunks only the builder makes.
- **A chunk-state dump.** Add it when support needs it.
- **Per-chunk build hashes**, replaced in 2.0 by the build settings hash on the navigation data (section 2).
- **Grid selection settings** (deferred 2026-10-30, found by the `WORLD_PARTITION_PLAN.md` status pass):
  - A navigation grid level setting, so chunks can be `CellSize * 2^Level`. Chunks are always the base cell (level 0).
  - A runtime partition override, with an error and a list of candidates when the choice is ambiguous. The builder
    always uses the runtime hash's default grid.
  - `GridOrigin` and `GridLevel` overrides in the Flying settings, validated against the discovered grid. The plan made
    them required on UE 5.7, which now reads the grid through reflection instead.

## Suggested order

The release work and the 2.0 scope decisions are done. What remains is optional validation and the deferred list
(section 6). See section 3 for the validation gaps.
