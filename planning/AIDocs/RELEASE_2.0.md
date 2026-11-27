# FlyingNavSystem 2.0 Beta Release Checklist

Everything to finish before handing 2.0 to beta testers. Built 2026-11-06 from the owner's notes, `REMAINING_WORK.md`,
`WORLD_PARTITION_PLAN.md`, `OCTREE_RENDERER_PLAN.md`, `MANUAL_TEST_CHECKLIST.md`, the plugin's user docs, the source
and the sibling checkouts. `REMAINING_WORK.md` keeps the evidence; this file only tracks what is left.

Markers: `[x]` done, `[ ]` to do, `[?]` needs an owner answer before it can be scoped.

**Collaboration mode** (owner, 2026-11-06): items in the Features section are worked in **Pair mode**: reason
through them together, with small snippets and pseudocode, while the owner writes the code. Everything else defaults
to **Delegate mode**.

## Release strategy (decided 2026-11-24, replaces option C of 2026-11-09)

Fab keeps one file per engine version, and a listing may hold different major versions on different engine versions
(not within one). Fab only hosts files for released engine versions, not previews. The Epic launcher only updates a
plugin when the user clicks Update. An update takes a few business days to a week to pass review. 1.x is on Fab for
5.7 and 5.8 today.

- **The engine version picks the major version.** 1.x stays on Fab for 5.7 and 5.8. 2.0 goes on Fab in the 5.9 file
  once 5.9 is released. No Fab update ever moves a project from 1.x to 2.x; later engines (5.10 on) get 2.x only.
- **Source on all three engines.** 1.x and 2.x both compile on 5.7, 5.8 and 5.9, so C++ projects can build either
  major version for any of them. 1.x on 5.9 is best effort: it lets a 1.x project upgrade the engine without migrating
  at the same time, and does not block the release. Shipping it needs a 1.x update to the 5.7 and 5.8 files.
- **Prebuilt 2.x for 5.7 and 5.8** go to verified buyers on Discord (from the `BuildPlugin` packages), so Blueprint-only
  projects can use 2.0 without compiling. Same channel as the 1.x copies on request.
- **Beta:** verified buyers, over Discord, using `BETA_NOTES.md`.
- **Release:** before the holidays if 5.9 is released by mid-December.
- **Fallback (decision point Mon Dec 14):** if 5.9 is not released, use option C: submit 2.0 for 5.8 and keep 1.x on
  5.7. Note: option C assumed no 1.x file for 5.8, but there is one, so under the fallback 5.8 users who click Update
  move from 1.x to 2.0. The popup and the Fab banner are then the only guard. [OWNER: confirm the fallback with this in
  mind, or wait for 5.9 instead.]
- **Warnings:** a Discord announcement at least 2 weeks before release, a banner and notes on the Fab page, the V2
  popup, and a pinned post in the GitHub support repo. They must say: which major version each engine gets, how to get
  the other one (verified-buyer packages, or compiling from source in a C++ project), and that **upgrading a project to
  5.9 means migrating to 2.0** unless you compile 1.x for 5.9 yourself.

### Timeline

| When | What |
|---|---|
| Nov 16 | Beta 1 to verified buyers (done). |
| Nov 24 to Dec 4 | Beta continues. Port 2.x to the 5.9 preview: test suite and `BuildPlugin` (done Nov 24, no source changes). Check 1.x compiles on 5.9 (best effort). Beta drop 2 with the popup and the `Config/` fix. |
| Mon Nov 30 | Public announcement: the engine-version rule, 2.0 on 5.9 at 5.9's release, prebuilt 5.7 and 5.8 packages for verified buyers, compiling from source, upgrading to 5.9 means migrating, 1.x copies on request. |
| Dec 7 to 9 | Release candidate: final pass at the release commit (clean builds, tests on 5.7, 5.8 and the 5.9 preview, benchmarks), packages from that commit, Fab banner and notes ready. |
| 5.9 release | Rebuild and rerun the tests on the released 5.9, then submit 2.0 for 5.9. Expect a slower review: every seller submits 5.9 files at once. Give verified buyers the 5.7 and 5.8 packages the same day it goes live. |
| Mon Dec 14 | Decision point. If 5.9 is still not released, take the fallback: submit 2.0 for 5.8, live about Dec 21. Too late for a hotfix to clear review before Christmas. |
| Later | 1.x update with 5.9 source support for the 5.7 and 5.8 files, if the port is done. |

## Top priority: manual-testing bugs

Found 2026-11-06 by the owner in MCP `Lvl_ThirdPerson`, with every mesh except the floor deleted, then built. Not
specific to that map.

- [x] **Octree colours are wrong: blocked and free follow the x coordinate.** Fixed in c5ec6c6 (owner).
  - `FlyingOctreeRenderVertexFactory.ush:78` called `IsBlocked(BoxInstance.LocalCenter)` instead of
    `IsBlocked(BoxInstance.PackedScaleAndFlags)`. HLSL truncated the centre's x to a `uint` and tested bit 5, so boxes
    alternated red and green in 32 cm bands along chunk-local x.
  - New in 2.0: 1.x had a different renderer. The `RenderData` tests only check the CPU data.
  - Seen fixed in the MCP editor: the floor's blocked voxels are uniformly red.
- [x] **Blocked voxels are patchy on a flat floor** (note: "Third person map floor raster precision"). Fixed 2026-11-08
  (uncommitted).
  - **Cause:** the floor's top face lies on a voxel boundary (z = 0), and the tri-box test counts contact as overlap. So
    whether a voxel touching the surface was blocked depended on ±1e-5 cm of rounding in the floor's transformed
    vertices. A coarse node that missed skipped all its leaves, which left the large empty rectangles.
  - **Decided 2026-11-08: touching blocks.** `DoesVoxelOverlapWithRawGeometryData` pads every voxel by 0.01 cm, so a
    surface on a voxel boundary blocks the voxels on both sides of it, every time.
  - **Test:** `Build.TouchingGeometryBlocks` uses a 40 m floor with that rounding. It failed first: 342 of 1,600
    voxels above the surface and 1,139 below were missed. It also checks that a voxel 0.1 cm clear stays free.
  - **Results:** 114 tests pass on 5.8; on 5.7, 113 pass plus the known warning. MCP `Lvl_ThirdPerson` rebuilt in the
    editor: the old builder reproduces the owner's pattern exactly, and the fixed builder blocks the whole floor.
  - **1.x:** the same contact weakness, but 1.x centred its single octree on the navigation bounds, so a floor lined up
    with a voxel boundary only by coincidence. 2.0's chunk grid is anchored at the world origin, so floors at z = 0
    (as in the templates) always do.
  - MCP's saved `Lvl_ThirdPerson` still holds the old data; rebuild and save it after syncing.
- [x] **The `Navigation` show flag no longer hides Flying voxels.** Fixed 2026-11-08 (uncommitted).
  - `FFlyingOctreeSceneProxy::GetViewRelevance` now also requires the view's `EngineShowFlags.Navigation`, as 1.x and
    Recast's `FNavMeshSceneProxy` do. Packaged builds (`!WITH_EDITOR`) ignore the flag, as `README.txt` documents.
  - The component polls the flag every second in the editor (restored from 1.x) and rebuilds the drawing when it comes
    back on, since drawing updates are skipped while it is off.
  - New in 2.0: 1.x checked the flag per view.
  - **Seen:** in the MCP editor, `ShowFlag.Navigation 0` hides the voxels. **Not checked:** the rebuild when the
    flag comes back on with the P key after chunks changed, and a packaged build.

## Already done

- [x] **Boundary patches** (related to the Nav3D note). FNS 2.0 builds its own boundary patches (52f1f05) and matches
  them into face seams with a MinU sweep (a32dd55); seams rebuild per face when a chunk attaches. `Lvl_FlyingOrdinary`
  seams take 1.2 ms. A second Nav3D comparison is still to do (Investigation below).
- [x] **`bBuildOnBeginPlay`** (note: Investigation). Deprecated in favour of `bForceRebuildOnLoad` in b16084a; loading
  migrates the old flag, `BeginPlay` honours the new one, and game and editor runs confirmed one rebuild each.
  The "use InitialBuild state" part (building at startup when no usable data is loaded) stays deferred.
- [x] **Custom version exists** (note: Admin). Registered package version `FlyingNavSystem::FCustomVersion` (latest
  `InlineChunkRegistry`) plus a versioned, skippable block per SVO (`SVODataSerialization`, latest `NeighborChunks`).
  1.x data loads, is discarded with a warning, and must be rebuilt. Collapsing these versions is still to do (Code
  quality below).
- [x] **FNS 64 extras reviewed** (note: Investigation). The 64-bit fork (`P:\FlyingNavSystem\64Bit` and
  `FlyingNavSystemDevFNS64`, on 1.0.23) adds a visibility-based sync/async AI controller with a Behavior Tree chase
  task, 64-bit voxel counts and save-size checks, memory getters and a latent Blueprint rebuild, octree drawing
  extras, and a log manager. Decided 2026-11-06: none of it goes in before beta.
- [x] **Can Fly on 5.8** (note: Bugs). UE 5.8 added a Can Fly match to `GetNavDataForProps`. Tested 2026-10-30 in MCP
  on 5.8: Can Fly opt-in and Preferred Nav Data opt-out both separate the walker and the flyer. The 5.7 doc gap
  found while checking this is under Bugs below.
- [x] **Internal benchmarks.** `Benchmark.FlyingNav.*` (1d03463): query cost, smoothing, frontier, query scaling,
  attach cost, loaded memory and patch counts, with results in `REMAINING_WORK.md` section 3. The marketing benchmark
  is separate (Docs and release admin below).
- [x] **Correctness issues 1 to 6** in `REMAINING_WORK.md` are fixed, except issue 4 (Recast's builder deletes Flying
  chunk actors), which is mitigated and documented.
- [x] **Manual test checklist and query migration checklist** are fully ticked. The World Partition plan has statuses
  on every step.
- [x] **Packaged scenarios** S1 to S3, S5 to S7 and S10 to S12 passed in a Development package of `Lvl_FlyingWP`.
- [x] **Section 4 cleanup** (b97c622): dead code removed, node-index overflow fails the build with an error.
- [x] **Runtime drawing toggle** (b177692): `SetDrawingEnabled` and `FlyingNav.Draw`, seen working on screen in `-game`.

## Bugs

- [x] **Streaming crash on 5.7 after changing the agent radius** (note: "Fix up discord warnings on 5.7").
  **Reproduced 2026-11-08: 1.x crashes, 2.0 does not.**
  - **Setup:** two throwaway UE 5.7 hosts in `%TEMP%`, `fnsrepro1x` (`main`, 1.0.23) and `fnsrepro20` (this
    branch). Scripts are in the session scratchpad, `repro57/`. Each host had a persistent level with a
    Blueprint-streamed sublevel holding the navigation bounds. With `bSpawnNavDataInNavBoundsLevel`, the Flying
    navigation data was created in the sublevel and built with agent radius 35. The project's radius was then changed
    to 50, and the persistent level run in `-game`. External Actors were not used: they only explain how the stale
    actor survives in the report.
  - **Baseline (radius unchanged):** in both, the sublevel streams in on frame 1 and the data registers.
  - **1.x:** `RegistrationFailed_AgentNotValid`, then `Assertion failed: Index >= 0 && Index < ArrayNum` in
    `UNavigationSystemV1::ProcessRegistrationCandidates` (from `OnLevelAddedToWorld`); exit code 3. Cause, from
    engine source and the log:
    - `ProcessRegistrationCandidates` destroys the rejected data while looping over its queue.
    - 1.x's `EndPlay` calls `NavSys->Tick(0)`, which re-enters the loop and removes the candidate (the log shows two
      `RegisterNavData` calls for it).
    - The outer loop then indexes an empty array.
  - **2.0:** the same warning once, then the data is unregistered and destroyed. It ran 30 s with no errors from FNS.
  - **Documented:** `Docs/MIGRATION_2_0.md` "Changing agent settings" (table row too): the warning, that 2.0
    discards the data safely, and the fix of deleting the old actor (or its External Actors file on ≤5.7).
  - **No 1.x hotfix** (decided 2026-11-08): reported only once. Should it come back, the options were the reporter's
    guard (tick only with outstanding async paths) or Claude's suggestion, skipping the tick when the data was never
    registered (`!IsRegistered()`).
  - **Not checked:** World Partition, External Actors on disk, and 5.8.
  - **The report:** with External Actors (one file per actor), stale navigation data actors survive an agent change
    and log `NavData RegistrationFailed_AgentNotValid`. Streaming levels then crash, even with no Flying navigation
    data visible. Engine bug UE-229996, marked fixed in 5.8. The reporter's workarounds: delete the stale external
    actor `.uasset`, or only call `NavSys->Tick(0.f)` in 1.x `EndPlay` when async paths are outstanding.
- [x] **Clean builds on 5.7 and 5.8 show no warnings from FNS code.** Checked 2026-11-08 at d61adef plus the
  uncommitted doc changes, with the local `bUseUnity = false`.
  - 5.8 (Nav3D): `-Clean` then build of the Development editor target (107 files) and Game target (29), no warnings or
    errors.
  - 5.7 (test host): the same for the editor target (31) and Game target (27), no warnings or errors. The only build
    warnings come from a Marketplace engine plugin (`NGAGraphUtility`), not FNS.
  - Not built: a Game target with `WITH_FLYING_OCTREE_RENDERING=1` (part of the packaged rendering check), Shipping,
    and other platforms. Repeat at the release commit (Validation).

### Pathfinding scheduler review (external, 2026-11-06)

Each finding re-checked by Claude against the code at b177692. The review's line numbers point at an older revision;
the locations below are current. Severity notes in brackets are Claude's.

Findings 4, 1, 3 and 5 fixed 2026-11-08 (uncommitted), each with a test that failed first except finding 5, which is
test-only and was checked against a mutation instead. 118 tests pass on 5.8; on 5.7, 117 pass plus the known warning.

- [x] **Finding 4: a failed repath of a partial path is reported as a successful update.** Confirmed, and wider than
  reported. **Fixed:** both branches now decide from the new result only (`Result.IsSuccessful()`, and
  `Result == Success` in `AsyncPathfindingDelegate`); an accepted partial path is already a success. Test
  `Scheduler.FailedPartialRepath`: a partial path whose repath fails (no partial paths, no iteration budget). Before the
  fix both branches reported `UpdatedDueToNavigationChanged`; now `RePathFailed`.
  - `FindPath` deliberately keeps the old path when a search fails: `ApplyPathResult` returns early, leaving the old
    points and the old partial flag.
  - `AsyncPathfindingDelegate` (`FlyingNavigationData.cpp:601`) then tests `Result == Success || FlyingPath->IsPartial()`,
    so a failure after a partial path calls `DoneUpdating`, not `RePathFailed`.
  - The synchronous repath branch (`:514`) does the same through `FPathFindingResult::IsPartial()`, which reads the
    path's flag whenever the result is not `Error`.
  - Recast avoids this because it calls `ResetForRepath` before searching.
  - Fix: decide the outcome from the new result in both branches. Add a test: partial path, then a repath that
    fails, expecting `RePathFailed`. [P2: path following keeps a path through replaced navigation.]
- [x] **Finding 1: query preparation can invalidate the request being built.** Confirmed in code. **Fixed:**
  `RequestPath` builds the request in a local, then checks `bAcceptingRequests` and the navigation data again, and adds
  it to `Requests` with its ID only after preparation. Test `Scheduler.ReentrantRequest`: a querier
  (`UFlyingNavTestQuerier`) whose settings request another path. Before the fix the nested request launched the
  half-built outer one, and the outer request's path did not reach its goal.
  - `RequestPath` (`FlyingNavPathfindingScheduler.cpp:94`) keeps `FRequest& Request = Requests.AddDefaulted_GetRef()`,
    then calls `PreparePathfindingQuery`, which calls the Blueprint-implementable
    `IFlyingObjectInterface::GetPathfindingQuerySettings`.
  - An implementation that requests another path re-enters `RequestPath`. That can reallocate `Requests`, leaving the
    outer reference dangling. The nested `LaunchPendingRequests` can also launch the outer request before its query,
    cancellation token and delegate are set.
  - Fix: build the request in a local, then add it after preparation, and recheck `bAcceptingRequests` and the
    navigation data before adding. Add a reentrancy test. [P2: needs reentrant user code, but the failure is memory
    corruption; the fix is small.]
- [x] **Finding 3: cleanup does not stop requests for that navigation data.** Confirmed in code, low impact.
  **Fixed:** `CleanUp`, which `EndPlay`, `Destroyed` and the navigation system's teardown all reach, cancels the
  actor's requests and sets `bAcceptsPathRequests` false. `OnRegistered` sets it true again, and `RequestPath` refuses
  requests while it is false. The `EndPlay` override, now redundant, is removed. Test
  `Scheduler.CleanUpClosesRequests`: pending request dropped at clean-up, new ones refused, accepted again after
  registration, refused after `EndPlay`. Not checked: a real level unload or editor navigation rebuild with requests
  in flight.
  - `EndPlay` cancels the actor's requests; `CleanUp` (`FlyingNavigationData.cpp:821`) does not.
  - `RequestPath` and delivery only check that the actor is a valid object (`bAcceptingRequests` is scheduler-wide).
    So after `EndPlay`, or a cleanup that skips it, a caller holding the actor can still submit and receive paths.
  - Fix: cancel in `CleanUp` too, and reject new requests for navigation data that has ended play or been cleaned up.
    [P3: results go to an actor no longer in navigation; no crash path found.]
- [x] **Finding 5: scheduler tests don't hold a search in flight across teardown.** Confirmed. **Fixed:** test
  `Scheduler.TeardownWithSearchInFlight` holds a search on its worker through
  `UFlyingNavPathfindingScheduler::OnWorkerStartedForTests`, a hook compiled only with `WITH_DEV_AUTOMATION_TESTS`. It
  then ends play and destroys the world, checks teardown returned while the worker was held, releases the worker, and
  checks nothing was delivered. A 5 s watchdog releases the worker so a regression fails instead of hanging. Making
  `Deinitialize` wait on cancelled tasks makes the test fail. The existing tests still wait by elapsed time.
  - The tests wait by elapsed time (`TickUntil` and `TickFor`, polling every 1 ms).
  - The `EndPlay` test (`FFlyingNavSchedulerObservedRepathTest`) doesn't keep a worker busy while the actor ends play
    or the subsystem deinitializes.
  - The packaged S3 run (quit with 167 queries outstanding, exit code 0) covers teardown at runtime, but not as an
    automated test.
  - Fix: add a test-only gate that blocks a worker. Then end play or deinitialize, check teardown returns, and release
    the gate. Covers finding 1's reentrancy test too.
- [x] **Finding 2, engine async reads editable settings off the game thread.** Confirmed in code. Decided
  2026-11-06: document it for beta rather than build an immutable settings copy. Documented in `MIGRATION_2_0.md`,
  "Calling `UNavigationSystemV1::FindPathAsync` directly".
  - `PreparePathfindingQuery` copies `DefaultQuerySettings` and `ProjectPointExtent` (`FlyingNavigationData.cpp:1566`)
    before its `IsInGameThread()` check. On the `UNavigationSystemV1::FindPathAsync` route that runs on a worker.
  - Both properties are `EditAnywhere` and `Config`, not Blueprint-writable. So the race needs an edit in the Details
    panel during PIE, or C++ writing them at runtime.
  - Recast reads its own settings on async workers the same way, and FNS already warns that this route ignores
    per-agent settings.
  - The immutable copy captured with the snapshot, as the review suggests, is left for after beta. [P3.]
- [x] **Documented 2026-11-08 (uncommitted):** `Docs/MIGRATION_2_0.md` marks the opt-in setup 5.8+ and the opt-out
  setup as any version. It also says that Can Fly is only set by hand, and that from 5.8 a Can Fly mismatch between pawn
  and agent skips the Flying agent even with Preferred Nav Data (engine source: the Can Fly check follows the Preferred
  Nav Data match in `GetNavDataForProps`). **The Can Fly setup in `MIGRATION_2_0.md` only works on 5.8.** UE 5.7's `GetNavDataForProps` does not compare
  Can Fly (checked in engine source), so on 5.7 the "flying pawns opt in" setup does not stop ground pawns getting
  Flying navigation. Say 5.8+ for that setup, and point 5.7 users to the Preferred Nav Data opt-out.

## Features

Pair mode (see Collaboration mode above). No features left before beta.

- **Deferred to after beta (owner, 2026-11-08), after the measurement below: chunked octree drawing updates**
  (note: Features; was in beta scope, decided 2026-11-06). Listed under "Not before beta" and as a known limitation
  for testers. Today every chunk
  attach or detach recreates the whole scene proxy (`UpdateDrawing` calls `MarkRenderStateDirty`) and uploads every
  chunk again. Implement milestone 4 of `OCTREE_RENDERER_PLAN.md`: per-chunk upserts and removals sent to the proxy,
  which creates, swaps or releases only that chunk's resources. Exit gate from the plan: replacing one chunk uploads
  only that chunk; attach and detach do not recreate the proxy; GPU resources return to baseline after detach and
  teardown; style changes do not rebuild descriptors. Includes the `TODO: add coarse chunk culling` in
  `FlyingOctreeRenderingComponent.cpp`. Move "later milestones" in `REMAINING_WORK.md` section 6 to milestones 5 and 6.
  - **Measured 2026-11-08** (MCP at 1bb1e15, `Lvl_FlyingStreamed` in `-game` with the editor binary, Development,
    Ryzen 9 7950X; temporary timing logs and a temporary harness, both removed). Streaming A and B in and out over
    5 cycles, with drawing on and off:
    - Each streaming change rebuilt the proxy as expected: 0.04–0.07 ms on the game thread (snapshot plus
      `BuildFlyingOctreeRenderData`) and 0.02–0.05 ms of upload on the render thread, for up to 3 chunks, 13,284 boxes
      and 212 KB.
    - Frame times matched drawing off: longest frame 5–6 ms on stream-in either way, and 20–25 ms on stream-out
      either way. The stream-out hitch comes from level unloading, not FNS drawing.
    - Not measured: a map large enough to matter. A linear guess from these numbers (an assumption) is about 1 ms of
      game-thread time per 200k drawn boxes. The large PCG world check should log the box count and rebuild time.

## Investigation

- [x] **Second comparison with Nav3D** (note). Source read 2026-11-08 at Nav3D `e678569` (v2.0 branch, plus small
  local uncommitted edits to three .cpp files, left alone). Source reading only; nothing in Nav3D was built or run.
  Nothing found needs to go in before beta. **Decided 2026-11-08:** add the path test actor after beta; defer the
  other candidates. Both are listed under "Not before beta".
  - **Candidates (Claude's suggestions):**
    - **Path test actor.** `ANav3DPathTest`: place two actors, set one as the other's target, press "Find Path" in
      Details and see the path drawn. FNS has no equivalent. Cheap, and it gives beta testers a way to show a bad path
      in a bug report without setting up AI. The only candidate small enough to consider before beta.
    - **Query settings on a filter class.** Nav3D's `UNav3DQueryFilter` (a `UNavigationQueryFilter` subclass holding
      its settings) works with the engine's own routes: an AI controller's Default Navigation Filter Class, Move To's
      Filter Class, and `FindPathAsync`. FNS reads per-pawn settings from `IFlyingObjectInterface`, which the engine
      async route ignores (FNS warns), and `FFlyingQueryFilter` warns on every call. A filter class carrying
      `FSVOQuerySettings` would give per-move settings without the interface. After beta; it overlaps finding 2's
      deferred immutable settings copy.
    - **Pre-build estimate ("Analyse").** Nav3D's `Analyse` button logs the meshes a build would include and the
      expected chunk count, before building. FNS shows gathered geometry (`DrawGeometry`) and reports an overflow only
      after a build. An estimate of chunk count and rough node counts would help with the large PCG world. After beta.
    - **Cone query for blocked voxels.** `FindOccludedVoxelsInCone` returns blocked voxels inside a cone (layer 1 by
      default, capped result count), for steering away from obstacles. FNS's public spatial query is `OctreeRaycast`.
      Only worth it if users ask for local avoidance helpers. After beta.
    - **Tactical reasoning** (largest item, ~2.8k lines). Free voxels are merged into box regions, then pruned to a
      cap (settings `MaxRegions`; 32 in the build code, with a "prevents crashing the editor" comment). Visibility
      between regions comes from sampled raycasts, built on a timer in the editor. `FindBestLocation` scores
      candidates by visibility, distance and region size. The hard cap and editor-time build suggest it does not
      scale to large worlds. If FNS ever wants cover finding, an EQS generator and test over FNS queries seems a better
      fit. After beta at most.
  - **Not worth taking:**
    - **Dynamic occlusion, as designed.** A component that rebuilds the dirty bounds of its old and new position
      every tick its actor has moved. FNS has no dirty-area rebuild yet (`RebuildDirtyAreas` is empty; deferred, see
      Known limitations), so there is nothing to hook it to. `DYNAMIC_RUNTIME_GENERATION_REPORT.md` already covers the
      need and advises against per-frame rebuilds around moving objects; revisit with that work.
    - **Volume ID system.** 16-bit IDs hashed from bounds volume GUIDs, with a collision check. FNS keys chunks by
      lattice cell, so it has no such need.
    - **Cross-chunk pathfinding and pruning.** Nav3D finds a chunk-level route, searches each chunk separately to a
      portal point, then optionally prunes the joined path with raycasts (`bPrunePaths`, capped by cvars). FNS searches
      across seams in one graph, and Theta* line of sight already crosses chunks (`HasLineOfSight` falls back to
      `Snapshot.Raycast`), so it needs no pruning pass.
    - **Cost and heuristic calculators.** Distance/Fixed costs, Euclidean/Manhattan heuristics, heuristic scale and
      node size compensation. FNS already has the equivalents (`bUseUnitCost`, `HeuristicScale`,
      `bUseNodeCompensation`), except Manhattan, which overestimates distance in free 3D space.
    - **Smoothing.** Nav3D's Catmull-Rom smoothing ignores collisions; FNS's keeps a stretch straight where the curve
      would hit blocked space.
    - **One navigation data for several agent sizes.** Nav3D's README says larger agents use coarser layers. In the
      code only the start and goal nodes use the coarser layer (`GetMinLayerIndexForAgentSize`); the search still
      expands into the smallest nodes, so a large agent can be routed through gaps sized for the smallest one. FNS's
      one navigation data per agent is the safer design; worth knowing if users compare the two.
    - **Per-chunk rebuild button and build status rows, for now.** Nav3D's "Rebuild This Chunk" and its status rows
      are a manual stand-in for selective rebuilds. FNS ignores dirty areas (`RebuildDirtyAreas` is empty) and its rebuilds
      are whole builds, so a per-chunk button would be a workaround for that deferred work rather than a feature. Revisit with it.

## Code quality

- [x] **`TODO` pass** (note). Done 2026-11-08. The owner kept every `TODO` as a reminder (a819667 "Cleanup"), except
  two deletions: the commented-out `ChunkRegistry.Clear()` in `OnNavigationBoundsChanged` and the "Async pathfinding in
  Behavior Trees and AI Move To" `TODO` (still a known limitation for testers). 14 remain, including the shader's
  instance-rate vertex buffer idea. Claude's rewordings to plain limitation comments were reverted.

- [x] **Class and function name audit** (note). Done 2026-11-08, see `NAME_AUDIT.md` (Nav3D root):
  - `IsNavigationDataBuilt` deprecated in Blueprint.
  - `EFlyingNavQueryReason` and `FPreparedPathQuery` renamed.
  - A display name for the chunk grid size.
  - Unified Blueprint categories.
  - Removed 1.x properties documented.
  - Test friends replaced by test-access structs (5cff197).
  - The snapshot types renamed to `FFlyingNavigationSnapshot` / `FFlyingNavPathResult` (uncommitted). Do it before beta: renames after testers have
  Blueprints need redirects. Scope: public headers, `UCLASS`/`USTRUCT`/`UENUM` names, Blueprint-callable functions,
  console commands and settings.
- [x] **`//~` interface markers** (note). Done 2026-11-08 (uncommitted); the 5.8 editor target builds, tests not
  rerun (comments and declaration order only).
  - **Format (owner, no space after `//~`):** `//~Begin <Class> Interface.` / `//~End <Class> Interface.`, naming the
    class that declares the functions, with a full stop as most existing markers had. `IModuleInterface` is written
    `//~Begin IModuleInterface.`. The 31 existing markers mixed `//~Begin`, lower-case "interface" and one "overrides"; all now
    match.
  - **Rule (Claude's):** every override group in a header gets markers; classes defined in a `.cpp` get them when
    they have two or more overrides. Skipped as single-override helpers: `FReturnAction`, `FBoundedLoadingArchive`,
    `FOctreeVertexBuffer`, `FOctreeIndexBuffer` and the test archive in `FlyingNavSystemBaselineTests.cpp`.
    Destructors are not wrapped.
  - **New markers:** `FSVOGeometryExport` (`FNavigableGeometryExport`), `FPathFindAction` and `FRebuildAction`
    (`FPendingLatentAction`), `FOctreeVertexDeclaration` (`FRenderResource`), `FFlyingQueryFilter`
    (`INavigationQueryFilterInterface`), the editor module (`IModuleInterface`) and `UFlyingNavTestQuerier`
    (`IFlyingObjectInterface`).
  - **`FlyingNavigationData.h`:** the `ANavigationData` block gained its End marker and now includes `LogMemUsed`,
    moved up from further down the class. `AddReferencedObjects` moved from the `AActor` block to the `UObject`
    block, since it hides `UObject`'s. Both stay public.
- [x] **Comments end with full stops** (note). Done 2026-11-08 (uncommitted): full stops added to 338 `//` comment
  lines across the plugin, 325 by script and 13 by hand; the 5.8 editor target builds, tests not rerun (comments only).
  Script: `fullstop.py` in the session scratchpad.
  - **Rules (Claude's; owner to confirm):** a full-line comment run gets a full stop on its last line, and on earlier
    lines that are complete sentences rather than wraps (11 found by hand). Lines already ending in `.`, `!`, `?`,
    `:` or `;` are left.
  - **Left without a full stop:** end-of-line comments after code (27; mostly annotations such as
    `// Vertex -> Vertex Idx` and `// @see MinNodeLayers`); titles inside `//----//` banners (16, such as
    `FSVOLeafNode` and `FPathFindAction Implementation`); formula comments ending in an expression (15, such as
    `// LayerIdx > 0`); `#endif` and `} // namespace` trailers; the vertex index labels; ReSharper and
    `@formatter` directives; `//~` markers; commented-out code (one line); `/* */` blocks (their own pass); and
    `ThirdParty`.
- [x] **Function order, step-down and single abstraction level** (note: "Comment functions and apply the step-down
  rule"; the owner changed it on 2026-11-08 to reordering and refactoring only, no function comments). Done
  2026-11-08 (uncommitted). 5.8 editor and Game targets build with no warnings; 118 tests pass on 5.8 and 5.7.
  - **Header and .cpp order match** for every class (checked by script). Headers set the order; `UPROPERTY` and
    `CallInEditor` declarations were never moved (they drive the Details panel). Three `#if WITH_EDITOR` regions in
    `FlyingNavigationData.cpp` that held two definitions each now wrap one each.
  - **Step-down** within access sections in the chunk registry, generator, build instance, snapshot, raycast and
    navigation data. Left as they are (Claude's call): overrides inside `//~` blocks keep the base class's order;
    small value types (`FSVOData`, `FSVOLink`, the lattice, the spline) keep accessors first; the function library
    header keeps its Blueprint API grouping. `GrabDebugSnapshot` stays in `FlyingSVOBuildInstance.cpp`, as its
    comment explains.
  - **Extracted:** registry `Serialize` (load and save), `AttachChunks` validation, detach tail and level test,
    per-face seam update; generator `TickChunkPlan` (complete build, finish plan), grid-size warning, shared Z/Y/X
    comparator; `AppendCollisionData` (six stages as file-local helpers); `TickActor` (observed paths, repath
    queue, async and immediate repath); `OnStreamingLevelAdded` and `SaveStreamingLevelChunks` (chunk gathering,
    owner search, shared identity-transform check); World Partition builder `PreRun`, `RunInternal`, `RunPass`;
    `FindPathToLocationAsynchronously`; `BuildFlyingOctreeRenderData`; `MakeFaceSeam` validation; scheduler
    delivery loop.
  - **Left alone on purpose:** hot or single-algorithm functions (raycast traversal, `GetNeighbors`,
    `GetNodeLinkForPosition`, the A* loop, raster and layer passes, boundary patches, `FBoxUnion`), debug drawing,
    and `BuildSVOFromRasterOutput` and `Dispatch` (already one level, noisy only from `#if` blocks).
  - **World Partition builder checked 2026-11-08** on MCP's `Lvl_FlyingWP` (4 passes): rebuild, `-CleanPackages`,
    rebuild, once with MCP's pre-refactor plugin (1bb1e15) and once with the refactored source copied in, both from
    the same backup. Identical at every step: 32 chunk actors with the same labels and payload file sizes, 0 after
    clean, the same `bHasBeenBuilt` marker, the same FNS log lines, 0 errors. Not exercised: removing chunk actors
    outside the passes (none existed). MCP's map and plugin clone were restored afterwards.
  - Not built: the 5.7 Game target, Shipping, a package with octree rendering.
- [x] **Block comment pass** (note: "Block comment bash"). Done 2026-11-08 (uncommitted) across 15 files; comments
  only apart from the clamp fix below. 5.8 editor target builds.
  - **Also corrected:** the test fixture named the generator where `FFlyingSVOBuildInstance::FindConnectedComponents`
    now computes components; `FFlyingSVOBuildInstance` named old `GenerationRequest`/`Execution Policy` types; the
    registry's `Serialize` said 1.x data is consumed rather than skipped.
  - **Left as they are:** in-body `/* */` comments in `SVOMorton.h` (full stops only), argument-name comments such as
    `/*bMainPartitionLayer*/`, and two commented-out generator functions in `SVOMorton.h` (code, not comments).
  - **Owner's rule (2026-11-08):** restyle (`/** */`, aligned stars, full stops, `@param Name`, `@return`) but keep
    the wording unless it is wrong. The sample was redone that way; its corrections: the spline parameter range,
    the `PathfindingContext` parameter name, the handle comment moved onto its struct, and `GetPathfindingResult`'s
    outcomes rewritten for 2.0.
  - **Fixed:** `FCatmullRomSpline::SampleByParameter` (Blueprint `SampleSplineByParameter`) failed a `checkf` when T
    was outside [0, 1], stopping the editor; it now clamps (owner's choice). Test `PathComputation.SplineParameterClamp`
    stopped the run before the fix; 119 tests pass on 5.8 after it.
- [x] **Collapse the serialization versions** (note: "Compact serialisation"). Done 2026-11-08 (uncommitted).
  - **Correction:** this item first said renumbering would only need the MCP maps rebuilt. In fact a package saved
    with a custom version newer than the registered one does not load at all. And 1.x saved its octree block as
    version 2, so the 2.0 block version must stay above 2.
  - **Decided 2026-11-08: keep the numbers dev builds already save.** `FCustomVersion` is now
    `BeforeCustomVersionWasAdded` (0, 1.x) and `ChunkedNavigation` (2, the 2.0 format); version 1 was only saved by
    pre-release builds. `SVODataSerialization::Latest` is the single block version, 4; 1.x saved 1 and 2, and
    pre-release builds saved 3. Anything older is skipped with a warning and must be rebuilt.
  - **Removed:** the intermediate names, the version argument to `SerializePayload`, the all-faces fallback for
    version 3 blocks, and the chunk branch for pre-envelope payloads (chunks never existed in 1.x).
  - **Tests:** `Baseline.SVOSerialization` now checks that a version-3 block is skipped whole without an archive error.
    It failed first, because version 3 loaded. `SVOLegacySerialization` and `ChunkRegistrySerialization` now use a
    1.x block (version 2). 118 tests pass on 5.8 and 5.7.
  - **Existing data:** in MCP (changes copied into its clone), `PatchCounts` loads `Lvl_ThirdPerson`,
    `Lvl_FlyingOrdinary`, `Lvl_FlyingStreamed` and `Lvl_FlyingRender` with the same chunks and sizes as on 2026-11-06,
    and no skip warning. No rebuild is needed.

## Validation

- [ ] **Large PCG world** (note: Admin). No large map exists yet. Covers bake time and peak memory at scale
  (`bake_measure.ps1`), query and streaming behaviour, and decides whether parallel chunk builds are worth it.
- [x] **Packaged rendering**: toggle drawing and stream chunks in and out while drawn, in an opted-in Development
  package (`WITH_FLYING_OCTREE_RENDERING=1`). Done 2026-11-09 in MCP at 8e7b48f plus the fix below (5.8, Development
  Win64, the opt-in added temporarily to the clone's `FlyingNavSystem.Build.cs`, then reverted). **Bug found and fixed
  (uncommitted):** the opted-in Game target did not compile, because `UFlyingOctreeRenderingComponent::GetTimerManager`
  (added in ba5f9f2) used `GEditor` unguarded; its callers are editor-only, and the `GEditor` branch is now inside
  `#if WITH_EDITOR`. Run: `FNSTest.DrawStream` (MCP `FNSRecastFlyingTest.cpp`) on `Lvl_FlyingWP`, from a fixed camera
  with the pawn as the streaming source, `bAllowDrawingInGameWorld` set at runtime (the map does not save it), toggled
  with `FlyingNav.Draw`. Screenshots (`Saved/StagedBuilds/Windows/FlyingNavSystemMCP/Saved/Screenshots/Windows`): off,
  nothing drawn; on, the 12 resident chunks drawn; away (4 resident), the streamed-out chunks' drawing gone; home
  again (12), the same as before; off again, nothing drawn. No FNS errors or ensures in the log. Not checked: Shipping.
- [x] **A `bForceRebuildOnLoad` build completing in a game.** Runs showed the rebuild start; FNS logs nothing when it
  finishes. Done 2026-11-09 in MCP at 8e7b48f (5.8, `-game -nullrhi`, Dynamic and `bForceRebuildOnLoad=True` as ini
  overrides, no files saved), with a new harness `FNSBuildOnLoadTest.cpp` in MCP: `-FNSWatchBuild` binds
  `OnFlyingNavGenerationFinished` before BeginPlay, and `FNSTest.WatchBuild` waits until the generator is idle, then
  runs one Flying path. On `Lvl_FlyingOrdinary` (2 chunks), `Lvl_FlyingStreamed` and `Lvl_ThirdPerson` (1 chunk each),
  the forced run logs one `RebuildAll` and exactly one finished generation (frame 1 or 2), no FNS errors, the same
  chunk count as the saved data, and a successful path. The run without the override logs no rebuild and no finished
  generation. Not checked: whether the `Lvl_FlyingStreamed` rebuild replaced the sublevel's chunk or kept the saved
  one; a build long enough to span many frames.
- [x] **A real build that overflows the node limit.** Only the collate test with made-up data covers the error. Done
  2026-11-09 in MCP at 8e7b48f (5.8, `-game -nullrhi`, `Lvl_FlyingOrdinary` with Dynamic as an ini override, no files
  saved): `FNSTest.Overflow <boxes> <MaxDetailSize>` (in `FNSBuildOnLoadTest.cpp`) spawns 1 cm thick boxes covering
  the first 2000 cm chunk, sets `MaxDetailSize` on the instance (the saved 50 overrides an ini value), and rebuilds.
  16 boxes at 1 cm: after 3.4 s FNS logs the "too much geometry at this detail size ... more than 4194304 nodes" error,
  then "Failed to build chunk"; no ensure or crash, no generation finished, and the previous data stays (2 chunks, the
  box-free path). Control, 2 boxes at 1 cm: the build completes in 10 s and the path routes around the boxes. Peak
  working set 2.0 GB vs 1.9 GB. Behaviour to know: one overflowing chunk discards the whole rebuild, including chunks
  that would have fit.
- [ ] **Final pass at the release commit**: clean builds and the full test suite on 5.7 and 5.8, and the benchmarks
  for reference numbers.
- [x] **`BuildPlugin` packages** for 5.7 and 5.8 (`RunUAT BuildPlugin`). Not run for 2.0; the last packaging log
  (`rocket_build.txt`) is from 1.x. Done 2026-11-09 from the working copy at f397390 (`BuildPlugin -VS2026
  -TargetPlatforms=Win64 -Rocket`, into `P:\FlyingNavSystem\Packaged_2_0\5.8` and `\5.7`): UnrealEditor Development,
  UnrealGame Development and UnrealGame Shipping build on both, with no plugin warnings; the descriptors read
  `EngineVersion` 5.8.0 and 5.7.0 and `Installed` true. **Bug found and fixed (uncommitted):** the UnrealGame targets
  did not compile on either engine (32 errors in 6 translation units), because `SVORasterizableGeometry.h`,
  `SVONodes.h` and `FlyingNavigationMath.h` used `TNavStatArray` and `FNavPathPoint` without including
  `AI/Navigation/NavigationTypes.h`, which only editor-only includes had provided; each now includes it. The
  package output path must be short: under the scratchpad, UBT refused action paths over 260 characters. Note: these
  packages were made from the working copy, so their `FlyingNavSystem.Build.cs` has the local `bUseUnity = false`
  line; the release packages at the final pass should come from the release commit.
- [x] **2.x on the 5.9 preview** (2026-11-24, from the working copy after 7e85181). `BuildPlugin` on 5.9 (CL 60738873)
  builds UnrealEditor Development and UnrealGame Development and Shipping with no errors or plugin warnings and no
  source changes. All 119 `FlyingNavSystem` tests pass on 5.9, run in a Blueprint-only throwaway project
  (`P:\FlyingNavSystem\FNS59Test`) with the 5.9 package in its `Plugins` folder, so the prebuilt package also loads
  without compiling. **Bug found and fixed (uncommitted):** `BuildPlugin` does not package `Config/` unless
  `FilterPlugin.ini` lists it, so every package so far (5.7, 5.8, 5.9) lacked `DefaultFlyingNavSystem.ini` and its
  `[CoreRedirects]`: the `bUsePawnCentreForPathFollowing` property and the `FlyingNavigationSystem` class redirect. The
  test `Serialization.QuerySettingsSpellingRedirect` caught it; it passed on 5.8 only because Nav3D uses the source
  folder. `FilterPlugin.ini` now lists `/Config/...`. Still to do: rebuild the 5.7 and 5.8 packages (the beta 1
  packages lack the redirects), and rerun on the released 5.9.
- [ ] **Linux and macOS support** (2026-11-26). The runtime module claims Win64, Mac and Linux. Details and the Mac
  steps are in `PLATFORM_SUPPORT.md`. Linux done: the game target compiles with clang 20.1.8 on 5.7 and 5.8 (5.9 needs
  Linux target support added in the launcher), the shaders cook for Vulkan, and a packaged 5.8 game runs the build,
  streaming and World Partition harness headless in WSL with no errors. No `#include` case mistakes
  (`Tools/check_include_case.py`). `FlyingNavSystem.uplugin` now uses `PlatformAllowList` instead of the deprecated
  `WhitelistPlatforms` (uncommitted). Still to do: macOS on 5.7 to 5.9 (owner, `PLATFORM_SUPPORT.md`), Linux on the
  released 5.9. Not planned: the Linux editor, Vulkan drawing, LinuxArm64.

## Docs and release admin

- [x] **Commit the user docs** (1c9d968, owner). User-facing docs are in the plugin's `Docs/` folder:
  `MIGRATION_2_0.md`, `LEVEL_STREAMING.md` and `OCTREE_VISUALIZATION.md` (the packaged-build section moved out of
  `README.txt`). `QUERY_MIGRATION_GUIDE.md` is internal and moved to the Nav3D project root.
- [ ] **Runtime drawing toggle in the docs.** `Docs/OCTREE_VISUALIZATION.md` now names `SetDrawingEnabled` and
  `FlyingNav.Draw` instead of `SetNavRenderingEnabled()` (2026-11-08, uncommitted). Still to do: check the rest of
  `README.txt` for 2.0, and decide whether it should point to `Docs/`.
- [ ] **Documentation site for 2.0** (note: "Better documentation site"). `DocsURL` points at
  `blendersleuth.github.io/FlyingNavSystemSite`. Needs the migration, streaming and World Partition builder content.
- [x] **V2 update popup** (note; done 2026-11-20, uncommitted). Decided: show it on evidence of 1.x rather than once per
  project, so no saved flag. The registry records a 1.x discard in `Serialize`; `AFlyingNavigationData::PostLoad`
  broadcasts `FlyingNavSystem::OnLegacyNavigationDataDiscarded()`; the editor module (not in commandlets) shows one
  notification per session that stays until dismissed, naming the map and linking to `Docs/MIGRATION_2_0.md`. It
  returns each session until the levels are rebuilt and resaved. The existing legacy-config notification is unchanged.
  `Config/FilterPlugin.ini` now packages `Docs/`, which `BuildPlugin` previously left out. Verified: registry test red
  then green, all 119 `FlyingNavSystem` tests on 5.8, and the notification shown when opening Dev58's 1.x
  `Lvl_ThirdPerson` in Nav3D. `BuildPlugin` on 5.8 and 5.7 (editor and game) builds and packages `Docs/`. Not verified: the link and Dismiss
  button clicked.
- [ ] **Marketing benchmark** (note: "New benchmark"). Public numbers so buyers can judge performance before
  purchase. This is separate from the internal `Benchmark.FlyingNav` suite, which uses synthetic chunks. To decide:
  - **Scenarios:** for example, build time and memory for a few world sizes and detail sizes, path query time by
    distance and algorithm, queries per second with many agents, and streaming attach cost.
  - **Reference hardware.**
  - **Presentation:** a reproducible map shipped with the plugin or the docs, and results on the docs site and the
    store page.
- [x] **`uplugin` integer `Version`** bumped to 2 (2026-11-08, uncommitted), matching `VersionName` 2.0.0.
- [ ] **Beta hand-off notes for testers**: how to install, the migration guide link, how to report problems, and the
  known limitations:
  - Recast's World Partition builder deletes Flying chunk actors (issue 4); build Flying after Recast.
  - 1.x data is discarded on load and must be rebuilt.
  - Geometry changes don't rebuild Flying navigation, in the editor (even with Update Navigation Automatically on) or
    at runtime. Rebuild it after editing geometry (Build Paths, or Rebuild Navigation Data on the actor).
  - Nav areas and query filters are ignored; `CalcPathCost` returns the path length.
  - No async Behavior Tree or `AIMoveTo` path.
  - World Partition streaming and chunk side length are experimental.
  - With octree drawing on, each chunk streaming in or out redraws every resident chunk, and every chunk is drawn
    whether on screen or not. Measured as negligible on a small map; may hitch in very large ones.

## Not before beta (deferred on purpose)

From `REMAINING_WORK.md` section 6, kept here so nothing is lost:
- Dirty areas, for both editor auto-update and runtime geometry regeneration (four owner decisions for runtime in
  `DYNAMIC_RUNTIME_GENERATION_REPORT.md`). `RebuildDirtyAreas` is empty, as in 1.x, so geometry changes never rebuild
  Flying navigation on their own. Checked in the editor 2026-11-08 (MCP at 1bb1e15, `Lvl_FlyingOrdinary`, Update
  Navigation Automatically on): moving the wall 300 cm from Python queued its dirty area and Recast rebuilt 4 tiles,
  but Flying navigation did not rebuild in the next 15 s; `RebuildNavigation` then rebuilt it (control). Not checked:
  dragging in the viewport (same engine dirty-area path), World Partition maps.
- Always-resident coarse chunk manifest and routing through unloaded space.
- Incremental World Partition builds, and parallel chunk builds (pending the large-world measurement).
- Building at startup when no usable data is loaded (note: "use InitialBuild state"; kept deferred 2026-11-06).
- Chunk-state dump, per-chunk build hashes, grid selection settings.
- Chunked octree drawing updates (renderer milestone 4, with coarse chunk culling), deferred 2026-11-08; see
  Features for the measurement.
- Renderer milestones 5 and 6 (async descriptor building, performance hardening).
- FNS 64 fork features (reviewed above; none before beta).
- An immutable query settings copy for the engine's `FindPathAsync` route (scheduler review finding 2; documented
  instead).
- Engine parity: nav areas and filters, cost modifiers, async Behavior Tree path.
- Revisit the experimental labels after beta.
- A path test actor, like Nav3D's `ANav3DPathTest` (decided 2026-11-08: add after beta). See the Nav3D comparison
  under Investigation.
- The other Nav3D comparison candidates, deferred 2026-11-08: query settings on a filter class (overlaps finding 2),
  a pre-build estimate, a cone query for blocked voxels, and tactical reasoning (cover finding, perhaps through EQS).

## Open questions

All answered 2026-11-06.
