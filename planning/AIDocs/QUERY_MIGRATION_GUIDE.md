# Migrating Flying Navigation queries to the chunk registry

Prepared 12 September 2026 against the working tree on `world-partition`, based on commit `e5820e3`, including the current generator changes. This is an implementation guide, not an implementation or a build/runtime validation report.

**Status, 21 October 2026:** slices A to F are implemented; see the checklist in section 6 for what remains. The prose below still describes the September tree (for example `FMultiSVOGraph`, since dissolved into `FFlyingNavigationSnapshot`), but its links point to where that code lives now.

The target is to remove `AFlyingNavigationData::SVOData`, `BuildingSVOData`, and `SVODataLock`. Keep `FSVOData` as the storage and local-query representation of **each chunk**. A query captures the registry's immutable snapshot, resolves the relevant chunk or chunks, and uses their local SVO operations where appropriate.

Building and serialization are inputs to this migration. Their implementation is present in the current checkout; this guide does not redesign them. Recommendations below are proposals for you to choose and implement.

## 1. Reuse the query structure already present

| Existing piece | Responsibility after migration |
| --- | --- |
| `AFlyingNavigationData` | Unreal query entry points, query settings, endpoint adjustments, path objects and lifecycle notifications. |
| `FFlyingNavigationChunkRegistry` | Attach, replace, detach and publish resident chunks; expose a captured snapshot to readers. |
| `FFlyingNavigationSnapshot` | Hold chunk lifetimes, chunk lookup tables, common lattice and seam adjacency for one published state. |
| `FMultiSVOGraph` | Resolve world positions/references and perform queries that can cross chunks. |
| `FSVOData`, `FSVOGraph`, `FSVORaycast` | Storage, topology and geometric operations within one explicitly selected chunk. |

The intended flow is:

```text
Unreal / Blueprint query
    -> AFlyingNavigationData captures one snapshot
    -> FMultiSVOGraph resolves positions and traverses local/seam edges
    -> selected chunk's FSVOData / FSVOGraph / FSVORaycast
    -> result containing world node references and chunk dependencies
```

Do not move every query onto the mutable registry. Its header explicitly identifies `CaptureSnapshot()` as its only thread-safe method. The actor already exposes `CaptureNavigationSnapshot_ThreadSafe()`. Keep these as the acquisition boundary and extend the existing graph only where a query needs world-level behavior.

Sources: [registry and snapshot declarations](P:/FlyingNavSystem/FlyingNavSystemNav3D/Plugins/FlyingNavSystem/Source/FlyingNavSystem/Public/NavData/FlyingNavigationChunkRegistry.h:17), [graph interface, now on the snapshot](P:/FlyingNavSystem/FlyingNavSystemNav3D/Plugins/FlyingNavSystem/Source/FlyingNavSystem/Public/NavData/FlyingNavigationSnapshot.h:99), actor fields to remove (removed).

## 2. Establish the invariants before replacing callers

### One captured snapshot per logical query

Capture once before resolving endpoints. Use that same snapshot for endpoint correction, projection, connectivity, search, raycasts and result construction. A batch should likewise use one snapshot for its workload. Pass the graph or snapshot into internal helpers rather than having each helper recapture it.

`CaptureSnapshot()` briefly locks while copying the shared reference. Traversal does not need to hold the registry lock. A retained snapshot keeps its chunk data alive after detach or replacement. This solves data lifetime; it does not establish that the result is still current when delivered.

Do not replace the old validity guard in a worker query with `IsNavigationDataBuilt()` or `HasLoadedNavigationData()`: the registry method behind them asserts game-thread execution. Query the captured snapshot instead. Whether an empty snapshot produces a generic error or a specific missing-start reason is a result-policy decision; either way, it must not access the old SVO.

Source: [snapshot capture and game-thread metadata methods](P:/FlyingNavSystem/FlyingNavSystemNav3D/Plugins/FlyingNavSystem/Source/FlyingNavSystem/Private/NavData/FlyingNavigationChunkRegistry.cpp:364).

### Public node references always identify a chunk generation

`FFlyingWorldNodeRef` already packs a 32-bit `ChunkSnapshotID` and a 32-bit `FSVOLink` into `NavNodeRef`. Use that representation for every public `FNavLocation` and `FNavPathPoint` produced by navigation queries.

Add a single decoding counterpart to the existing packing operation. Never decode a public reference using only `FSVOLink(NodeRef)`: it truncates away the chunk identity. Bare local links remain appropriate inside a chunk and in serialized chunk topology.

Before indexing storage, validate the chunk ID, local null marker, layer and node index. For navigation references, also validate that the link represents an admissible free terminal node or subnode; account for completely free leaves and mixed leaves. `FSVOLink::IsValid()` only rejects its null sentinel, and `FMultiSVOGraph::IsReferenceValid()` currently adds only a chunk lookup. Neither is sufficient validation for arbitrary external references.

A replacement at the same chunk key gets a new ID. The old reference must fail against the new snapshot while remaining usable against the retained old snapshot. IDs are runtime identities within the owning navigation data, not serialized addresses.

Sources: [world-reference packing](P:/FlyingNavSystem/FlyingNavSystemNav3D/Plugins/FlyingNavSystem/Source/FlyingNavSystem/Public/NavData/FlyingNavigationSnapshot.h:43), [reference validation](P:/FlyingNavSystem/FlyingNavSystemNav3D/Plugins/FlyingNavSystem/Source/FlyingNavSystem/Public/NavData/FlyingNavigationSnapshot.h:116), [local accessors](P:/FlyingNavSystem/FlyingNavSystemNav3D/Plugins/FlyingNavSystem/Source/FlyingNavSystem/Public/SVO/SVOData.h:80).

### Chunk ownership and missing data have explicit meanings

There is a boundary mismatch to repair centrally: `FindChunkForPosition()` accepts inclusive bounds and returns the first match, while `FSVOData::GetNodeLinkForPosition()` rejects points on the root bounds using strict `IsInside`. At an exact shared face, the registry can select a chunk whose local lookup rejects the point; choosing the other chunk alone does not repair this.

Choose a deterministic ownership convention and make both lookup levels implement it, including voxel-index handling at boundaries. Half-open ownership is a reasonable option; the treatment of the outer maximum face remains a decision. Use actual chunk bounds so ordinary centered chunks, World Partition chunks and translated data retain their geometry. Avoid introducing a new world-position-to-key assumption as part of a simple lookup migration.

Distinguish **no resident chunk** from **a blocked position in a resident chunk**. `FMultiSVOGraph::FindPath()` currently derives `bGoalLoaded` from a valid free node reference, so blocked endpoints can receive unloaded reasons. Likewise, an unreachable goal does not prove that the best partial endpoint is a frontier adjacent to unloaded space. The snapshot knows residency, not what navigation exists in absent chunks.

Sources: [chunk ownership lookup](P:/FlyingNavSystem/FlyingNavSystemNav3D/Plugins/FlyingNavSystem/Source/FlyingNavSystem/Private/NavData/FlyingNavigationSnapshot.cpp:70), [local root-bound test](P:/FlyingNavSystem/FlyingNavSystemNav3D/Plugins/FlyingNavSystem/Source/FlyingNavSystem/Private/SVO/SVOData.cpp:138), [path failure classification](P:/FlyingNavSystem/FlyingNavSystemNav3D/Plugins/FlyingNavSystem/Source/FlyingNavSystem/Private/NavData/FlyingNavigationSnapshotPathfinding.cpp:436).

## 3. Complete consumer inventory

Line links identify the inspected working tree and will move as you implement.

| Consumer | Required migration |
| --- | --- |
| [`FindPath`](P:/FlyingNavSystem/FlyingNavSystemNav3D/Plugins/FlyingNavSystem/Source/FlyingNavSystem/Private/NavData/FlyingNavigationData.cpp:1605) | Remove the old SVO validity gate. Capture once before endpoint adjustment and reuse the existing multi-SVO search. Preserve result flags, reasons and dependencies. |
| [`ModifyPathEndpoint`, now on the snapshot](P:/FlyingNavSystem/FlyingNavSystemNav3D/Plugins/FlyingNavSystem/Source/FlyingNavSystem/Private/NavData/FlyingNavigationSnapshot.cpp:363) | Resolve the target, half-height candidate and projection candidates through the same snapshot. Each candidate may belong to a different chunk. |
| [`ProjectPoint`](P:/FlyingNavSystem/FlyingNavSystemNav3D/Plugins/FlyingNavSystem/Source/FlyingNavSystem/Private/NavData/FlyingNavigationData.cpp:1104) | Finish the partial conversion. Replace remaining actor-SVO reads, inspect neighboring chunks when needed, and return a world reference on both direct and projected success. |
| [`BatchProjectPoints`, both overloads](P:/FlyingNavSystem/FlyingNavSystemNav3D/Plugins/FlyingNavSystem/Source/FlyingNavSystem/Private/NavData/FlyingNavigationData.cpp:1120) | Share one capture; replace the single-octree extent fallback; honor the selected projection contract and each work item's limits/validity. |
| [`IsNodeRefValid`](P:/FlyingNavSystem/FlyingNavSystemNav3D/Plugins/FlyingNavSystem/Source/FlyingNavSystem/Private/NavData/FlyingNavigationData.cpp:1114) | Decode a world reference and perform checked validation against the current snapshot. |
| [`DoesNodeContainLocation`](P:/FlyingNavSystem/FlyingNavSystemNav3D/Plugins/FlyingNavSystem/Source/FlyingNavSystem/Private/NavData/FlyingNavigationData.cpp:1183) | Decode and validate first, then obtain bounds from that reference's chunk. Do not reselect a chunk from location alone. |
| [`TestPath`](P:/FlyingNavSystem/FlyingNavSystemNav3D/Plugins/FlyingNavSystem/Source/FlyingNavSystem/Private/NavData/FlyingNavigationData.cpp:1770) | Replace single-SVO component equality with world reachability. Initialize/report visited-node output; partial success must not mean the goal is reachable. |
| [`GetRandomPoint`](P:/FlyingNavSystem/FlyingNavSystemNav3D/Plugins/FlyingNavSystem/Source/FlyingNavSystem/Private/NavData/FlyingNavigationData.cpp:1070) | Sample free space across resident chunks and return the selected chunk's world reference. Define sampling weights explicitly. |
| [`GetRandomReachablePointInRadius`](P:/FlyingNavSystem/FlyingNavSystemNav3D/Plugins/FlyingNavSystem/Source/FlyingNavSystem/Private/NavData/FlyingNavigationData.cpp:1080) | Resolve candidates in any resident chunk and prove connection to the origin through the world graph. |
| [`GetRandomPointInNavigableRadius`](P:/FlyingNavSystem/FlyingNavSystemNav3D/Plugins/FlyingNavSystem/Source/FlyingNavSystem/Private/NavData/FlyingNavigationData.cpp:1092) | Resolve sphere samples through the snapshot. A candidate need not be connected to the origin. |
| [`OctreeRaycast`, all wrappers](P:/FlyingNavSystem/FlyingNavSystemNav3D/Plugins/FlyingNavSystem/Source/FlyingNavSystem/Private/NavData/FlyingNavigationData.cpp:1787) | Route through one multi-chunk segment operation; the static and additional-results wrappers already converge on the instance overload. |
| [`BatchRaycast`](P:/FlyingNavSystem/FlyingNavSystemNav3D/Plugins/FlyingNavSystem/Source/FlyingNavSystem/Private/NavData/FlyingNavigationData.cpp:1222) | Share a snapshot and the same segment operation. Initialize outputs for zero-length rays and misses as well as hits. |
| [`IsPositionAValidEndpoint`](P:/FlyingNavSystem/FlyingNavSystemNav3D/Plugins/FlyingNavSystem/Source/FlyingNavSystem/Private/FlyingNavFunctionLibrary.cpp:768) | Remove the temporary invalid `FSVOData` stub. Resolve the owner chunk and perform its local lookup, preserving the intended `bAllowBlocked` behavior. |
| [`CalcPathLength`, cost and combined variants](P:/FlyingNavSystem/FlyingNavSystemNav3D/Plugins/FlyingNavSystem/Source/FlyingNavSystem/Private/NavData/FlyingNavigationData.cpp:1149) | They already delegate to `FindPath`; retain this route. Guard an absent result path before dereferencing it and define outputs on failure/partial results. |
| [`NeedsRebuild`](P:/FlyingNavSystem/FlyingNavSystemNav3D/Plugins/FlyingNavSystem/Source/FlyingNavSystem/Private/NavData/FlyingNavigationData.cpp:1023) | Replace the old validity/layer test with registry-aware state while preserving generator pending-work handling. An empty streamed registry is not proof that persistent data needs rebuilding. |
| [`ApplyWorldOffset`](P:/FlyingNavSystem/FlyingNavSystemNav3D/Plugins/FlyingNavSystem/Source/FlyingNavSystem/Private/NavData/FlyingNavigationData.cpp:1205) | Route the offset to the registry; retain superclass/debug handling. The registry's existing offset implementation has an immutability limitation described below. |
| [`LogMemUsed`](P:/FlyingNavSystem/FlyingNavSystemNav3D/Plugins/FlyingNavSystem/Source/FlyingNavSystem/Private/NavData/FlyingNavigationData.cpp:1828) | Sum resident chunk payloads from a snapshot. Remove actor-owned build-buffer accounting; any in-flight build accounting belongs with the generator/build instance. |
| [`OnOctreeGenerationFinished`](P:/FlyingNavSystem/FlyingNavSystemNav3D/Plugins/FlyingNavSystem/Source/FlyingNavSystem/Private/NavData/FlyingNavigationData.cpp:1582) | Delete obsolete swap comments and the commented `UpdateCurrentNavData` call. Publication already happens through `SetChunks`. |

Already converted: serialization, `SetChunks`, `GetFlyingBounds`/`GetBounds`, built-state/voxel-size accessors, streaming attach/detach, and the renderer's snapshot acquisition. The renderer now uses the correct actor accessor; no compatibility accessor is needed. The local `SVOData` variables in builders, chunk storage, rendering and tests are legitimate and should remain.

## 4. Suggested implementation slices

### Slice A — Position and reference operations

Implement world-reference decoding, checked validation and consistent chunk-boundary lookup first. Migrate `IsNodeRefValid`, `DoesNodeContainLocation` and the Blueprint endpoint helper. These give you small observable queries that expose wrong chunk selection before pathfinding complicates the result.

**Check:** two chunks containing identical local links produce distinct public references; both round-trip to the correct bounds. Detach/replacement invalidates only the affected IDs in the current snapshot. Malformed links fail without indexing out of range. Test exact seams, edges, corners and negative coordinates.

### Slice B — Connectivity, endpoint adjustment and projection

Local `NodeComponent` IDs are meaningful only within their SVO. Never compare their integer values across chunks.

There are two viable ways to provide world connectivity:

| Approach | Cost and consequence |
| --- | --- |
| Reuse the existing multi-SVO search, requiring a complete result | Smallest first implementation. Repeated projection/random candidates can make repeated searches expensive. Use settings that make connectivity checks predictable, and report budget exhaustion honestly. |
| Search a graph of `(chunk ID, local component ID)` joined by seam edges | Cheaper for repeated connectivity queries, with additional snapshot data/logic to maintain. Add this when those queries justify it. |

My recommendation is to start by reusing search. A matching local component is a valid positive shortcut for two nodes in the same chunk. A **different** local component is not a definitive negative: a route can leave that chunk and re-enter through another chunk. Cross-chunk failure also cannot be inferred merely from the absence of a direct seam between the endpoint chunks.

Keep the existing endpoint preference order if it is still desired: accept a free point, try the pawn half-height offset, then nearby projection. Resolve every candidate globally. Missing residency must not be silently treated as known solid geometry or repaired by jumping to a distant chunk.

Projection needs a contract decision. FNS deliberately renamed Unreal's `Extent` argument to `ConnectedComponentPoint`. UE 5.8 still passes an extent, and the overload without one uses `FNavigationProjectionWork::ProjectionLimit`. This is confirmed in the installed engine and the [Epic projection documentation](https://dev.epicgames.com/documentation/en-us/unreal-engine/API/Runtime/NavigationSystem/ANavigationData/ProjectPoint?application_version=5.5) and [batch documentation](https://dev.epicgames.com/documentation/unreal-engine/API/Runtime/NavigationSystem/ANavigationData/BatchProjectPoints?lang=en-US).

Choose either a narrow migration that retains the FNS-specific convention and records the engine-integration limitation, or restore the engine contract while keeping connectivity preference as an internal endpoint-projection input. I recommend restoring the engine contract, but it is a behavior/API decision for you. Do not disguise it as a mechanical field replacement.

For either choice, candidates must be resolved across all relevant resident chunks. Selecting only the chunk containing the original point fails when that point is just outside coverage or the nearest free candidate is across a seam. The final returned position and reference must describe the same location. The current implementation checks a snapped candidate but returns an offset from the original unsnapped point; revalidate the actual returned position.

**Check:** free, blocked and absent endpoints; a valid candidate across a seam; half-height correction crossing a chunk boundary; disconnected components connected via a third chunk; batch/scalar agreement; projection limits and returned-location containment.

### Slice C — Public pathfinding and path tests

Retain `FMultiSVOGraph::FindPath()`. Remove the obsolete validity gate and supply the same snapshot used by endpoint adjustment. `TestPath` should report full reachability, not merely `NavResult == Success`, because partial paths also currently use that result code.

Resolve these result details during the wrapper migration:

- Reconcile Unreal's `Query.bAllowPartialPaths` with `FSVOQuerySettings::bAllowPartialPaths`; currently only the latter reaches the graph. Explicit caller refusal must be respected. Also record how `bRequireNavigableEndLocation` should interact with the existing unloaded-goal policy.
- Distinguish blocked endpoints, absent chunks, disconnected loaded navigation and exhausted search budgets. Do not label every failed node lookup as unloaded.
- Reset a reused path before assigning its new points, partial status, reason and `UsedChunks`. Ensure failed/retried queries do not expose metadata from an earlier success.
- Preserve the failure reason even when no successful path is produced. The current wrapper copies `QueryReason` only on success.
- Keep path-length/cost wrappers using this route, with valid failure outputs instead of assuming a non-null path.

Use A* with smoothing disabled for the first end-to-end check. This is a test configuration, not a proposal to silently change the shipped algorithm. Both Theta* variants currently call A*, and `HasLineOfSight()` returns false; completing those algorithms is a separate parity step.

Check geometry as well as graph reachability: `BuildPath()` currently connects node positions directly. Positive-area seam adjacency proves connectivity, but a straight segment between arbitrary endpoints or differently sized node centers need not cross their shared opening. Test narrow/asymmetric openings and add a valid crossing waypoint or other geometric treatment where required.

**Check:** public `FindPath` and `TestPath` across two chunks, one blocked seam, a three-chunk route, same-node endpoints, a budget-limited query, missing/blocked goals with both partial policies, and an existing path being repathed. Verify that a successful path's segments stay in navigable space.

### Slice D — Multi-chunk raycasts and algorithm parity

Keep `FSVORaycast` as the local primitive. It tests a finite segment against one chunk, so a world operation can first inspect intersected chunk bounds, call the local raycaster, and select the earliest hit along the original segment. Registry array order is not ray order.

Decide what the public navigation raycast means in missing space:

| Policy | Meaning |
| --- | --- |
| Occupancy-only | Report obstacles in resident chunks. A miss says nothing about unrepresented space. This is closer to the local raycaster's current contract. |
| Navigability | Report the first obstacle **or loss of resident free-space coverage**. This prevents a clear result across an unloaded gap. |

Whichever public contract you select, pathfinding line-of-sight needs continuous navigable coverage of the segment. Checking only the two endpoint chunks, or OR-ing obstacle results over loaded chunks, cannot establish this. Even endpoints in the same chunk must be tested against that chunk's geometry.

A straightforward first implementation can gather intersected chunk intervals, sort them along the ray, detect uncovered gaps, and reuse local raycasts. This avoids introducing a spatial index before it is needed. Handle zero-length and axis-parallel rays, exact boundary starts, missing intervals and the nearest hit consistently for scalar and batch calls.

Once that primitive is correct, use it for Theta*/Lazy Theta* visibility. Track every chunk traversed by accepted shortcut segments, including chunks containing no path waypoint, so dependency tracking remains correct.

Smoothing also needs attention: `SmoothPathPoints(TArray<FNavPathPoint>&)` rebuilds points from vectors, discarding node references, and does not validate the spline against navigation. Either retain unsmoothed valid paths until smoothing is supported, or validate the final segments and reconstruct reference/dependency information using the captured snapshot. Account for the existing pawn-feet offset: a path-following position may deliberately differ from its navigable center position.

Sources: [local raycaster](P:/FlyingNavSystem/FlyingNavSystemNav3D/Plugins/FlyingNavSystem/Source/FlyingNavSystem/Private/Query/SVORaycast.cpp:405), [line-of-sight check (were stubs)](P:/FlyingNavSystem/FlyingNavSystemNav3D/Plugins/FlyingNavSystem/Source/FlyingNavSystem/Private/NavData/FlyingNavigationSnapshotPathfinding.cpp:154), [smoothing conversion](P:/FlyingNavSystem/FlyingNavSystemNav3D/Plugins/FlyingNavSystem/Source/FlyingNavSystem/Private/FlyingNavFunctionLibrary.cpp:860).

### Slice E — Random queries

For radius queries, reuse the current bounded sphere-sampling approach but resolve each candidate through the snapshot. Navigable sampling only requires a free candidate; reachable sampling additionally needs a valid origin and world connectivity. Keep the radius constraint on the returned position, reject invalid inputs, and return false when attempts are exhausted. A bounded sampler can miss sparse valid space; preserve or explicitly change that existing limitation.

For unrestricted `GetRandomPoint`, choose the distribution consciously. The current power-biased node selection is already approximate; selecting chunks uniformly introduces another bias when their free volumes differ. A direct walk over free terminal nodes weighted by their actual volume is one option without a persistent cache. Reuse `GetExtentForLink`/`GetNodeBoxForLink` so mixed-leaf subnodes are sampled at voxel size rather than full leaf extent. Whatever scheme you choose must cover all eligible chunks and return a matching world reference.

**Check:** a sample in another chunk within radius, an unreachable free island accepted only by the navigable query, an invalid reachable origin, sparse/empty space, zero/negative radius policy, and subnode samples staying inside their selected free volume. Use deterministic fixtures/seeds where useful; do not assert that a bounded sampler always succeeds.

### Slice F — Result freshness and mutation integration

`UsedChunks` and `ReferencesChunk()` already exist, but the latter currently has no consumers. Attach/detach/`SetChunks` wrappers only forward mutations, and `StaleSnapshot` is declared without an implemented result path. Treat these as unfinished integration, not existing protection.

On the game thread, compare a completed path's full `{Key, ChunkSnapshotID}` dependencies against the current snapshot before accepting it. Invalidate/repath active paths when a used chunk is removed or replaced. A change to an unrelated chunk need not invalidate a successful path. Decide separately whether newly loaded chunks should trigger a retry of partial or previously failed queries; successful-path dependencies alone cannot express that policy.

Cover all delivery routes: synchronous use, the actor's async observation callback, ordinary `UNavigationSystemV1` async requests, and the custom multi-frame queue. Validating only `DispatchAsyncQueriesResultsMultiFrame()` leaves ordinary engine async delivery uncovered. The engine's dispatcher directly invokes the stored query delegate.

The graph itself should consume plain values and immutable SVO data. The current actor `FindPath()` still invokes a Blueprint interface, reads pawn/component state, creates/updates paths and can draw debug data from its async route. Snapshot ownership does not make those operations thread-safe. For complete async integration, gather UObject-dependent settings/geometry on the game thread, perform graph work with captured inputs, and apply results on the game thread. Keep existing teardown/counter synchronization until every route has been audited.

Sources: [observed-path tick (replaces the actor async callback)](P:/FlyingNavSystem/FlyingNavSystemNav3D/Plugins/FlyingNavSystem/Source/FlyingNavSystem/Private/NavData/FlyingNavigationData.cpp:598), [streaming mutation handlers](P:/FlyingNavSystem/FlyingNavSystemNav3D/Plugins/FlyingNavSystem/Source/FlyingNavSystem/Private/NavData/FlyingNavigationData.cpp:1238), [scheduler launch (replaces multi-frame execution)](P:/FlyingNavSystem/FlyingNavSystemNav3D/Plugins/FlyingNavSystem/Source/FlyingNavSystem/Private/Query/FlyingNavPathfindingScheduler.cpp:280), [scheduler delivery](P:/FlyingNavSystem/FlyingNavSystemNav3D/Plugins/FlyingNavSystem/Source/FlyingNavSystem/Private/Query/FlyingNavPathfindingScheduler.cpp:343).

**Check:** hold snapshot A, replace/detach a used chunk, finish the query against A, reject its result against the current snapshot. Confirm A remains readable. Verify unrelated replacement does not invalidate a complete path, and repeat through both async systems and active path following.

## 5. Remove the fields and close out non-query consumers

After migrating the inventory, delete the three actor fields and all their lock scopes. Keep registry snapshot locking and generator/task synchronization. Remove obsolete commented single-SVO code rather than leaving it as a misleading reference.

Handle `NeedsRebuild` as build state, not free-space availability. The current registry helper means “at least one resident entry”; it cannot distinguish an intentional empty build from no build, or temporarily absent streamed chunks from missing persistent data. Preserve this limitation explicitly or use available build lifecycle state; do not introduce a rebuild loop whenever streaming unloads all chunks.

> **Done (90c0b40), decided 2026-10-30.** `NeedsRebuild` uses build lifecycle state only: the persisted
> `bHasBeenBuilt` marker, or for data saved before the marker, at least one resident chunk, plus pending generator work.
> It stays cheap and persisted only and never looks for chunk actors, because the engine calls it through
> `IsNavigationDirty` for its on-screen messages. Consequences:
> - Chunks removed after a build still read as built: Recast's World Partition builder deleting them, deleted or
>   reverted chunk packages, or sublevels resaved without their navigation. The only signal is the editor warning when
>   a World Partition map opens (1e936ec); in game, queries treat the missing chunks as unloaded space.
> - Changing generation settings is detected in the editor: the build saves a hash of the settings that change its
>   output (`BuildSettingsHash`), and `NeedsRebuild` is true while the current settings hash differently. Data built
>   before the hash existed reads as needing a rebuild. Chunks in streamed sublevels built under older settings are not
>   detected; the registry rejects only chunks on another grid.
> - Under World Partition this matters little to users: the engine hides "NAVMESH NEEDS TO BE REBUILT" in partitioned
>   worlds, and Recast reports needing a rebuild there too.

For `ApplyWorldOffset`, the ownership replacement is a registry call, but the existing registry method mutates `FSVOData::Layout` shared by published snapshots and does not recompute cached registry bounds or publish a new state. Offset-safe immutable publication remains a separate deferred concern. Do not describe rebasing or translated level instances as supported by the snapshot migration until that is resolved and tested. Neither retaining the obsolete actor SVO nor silently ignoring offsets is a completed migration.

For memory reporting, distinguish current resident payload bytes from total live memory, which can include retired snapshots retained by queries, registry indices/seams and builds in progress. Removing the old two-buffer sum is necessary; designing a comprehensive memory profiler is not.

The first-chunk read in `Serialize` is display metadata, not a query fallback. Shared lattice properties can come from snapshot lattice metadata; per-chunk properties need an explicit aggregation rule. Do not expose a “first SVO” accessor to simplify the migration.

Source: existing offset mutation (removed; rebasing is unsupported).

## 6. Validation and completion criteria

Reuse the existing test module and fixtures. The boundary-patch test proves seam adjacency, and the registry serialization test proves payload round-trip behavior. Neither currently exercises the public multi-chunk query route.

Start with one two-chunk fixture exercised through public `FindPath`, reference validation and containment. Extend coverage alongside each slice, using the checks above.
Existing starting points: [test fixtures](P:/FlyingNavSystem/FlyingNavSystemNav3D/Plugins/FlyingNavSystem/Source/FlyingNavSystemTests/Private/FlyingNavSystemTestFixtures.h:15), [seam tests](P:/FlyingNavSystem/FlyingNavSystemNav3D/Plugins/FlyingNavSystem/Source/FlyingNavSystemTests/Private/FlyingNavigationBoundaryPatchTests.cpp:40), [registry serialization test](P:/FlyingNavSystem/FlyingNavSystemNav3D/Plugins/FlyingNavSystem/Source/FlyingNavSystemTests/Private/FlyingNavSystemBaselineTests.cpp:177). If testing graph methods directly from the separate test module, check their DLL exports; `FMultiSVOGraph` currently has no API export annotation.

- [x] Actor fields and active references to `SVODataLock`/`BuildingSVOData` are gone; no first-chunk compatibility path replaces them.
- [x] Every public query operates from one retained snapshot and succeeds/fails with documented outputs on an empty registry. *(Tested in `Query.EmptyRegistry`, `Query.WorldReferences` and `Query.Raycast`: random points return no point, projection and `TestPath` fail, `CalcPathLength`/`Cost`/`LengthAndCost` return `Error` with 0, raycasts hit at the start, and references and endpoints are rejected.)*
- [x] Public query references include chunk identity; decoding validates storage before access.
- [x] Projection, connectivity, raycasts and random queries work across seams and respect their chosen contracts.
- [x] A* works through the public API. Algorithm and smoothing parity are either completed or explicitly listed as limitations.
- [x] Used-chunk replacement invalidates current references, in-flight results and active paths through all supported delivery routes. *(Scheduler results and observed paths: tested. The engine's `UNavigationSystemV1::FindPathAsync`: delivered paths are invalidated and repathed, and queued queries search the current chunks (`Scheduler.EngineFindPathAsync`). A path that becomes ready after its snapshot was replaced, as an engine result can, is checked against the current snapshot on the next tick (`Scheduler.LateResultInvalidation`). `AITask_MoveTo` path following: exercised in PIE only.)*
- [x] Full editor/module compilation and relevant automation tests pass; no reliance on Live Coding alone for removed actor members.
- [x] A two-chunk ordinary-world build/save/reload/query cycle works through the navigation system. (2026-10-30, `Lvl_FlyingOrdinary` in the MCP project, in the editor and in PIE.)
- [x] World Partition attach/detach and path following are exercised in PIE if streaming support is part of this milestone. *(2026-10-22 in the MCP project's `Lvl_FlyingWP`: streaming invalidation and repath, also while paused, and MoveTo across seams and towards unloaded space; see `MANUAL_TEST_CHECKLIST.md`. Streaming also ran in a packaged build and on a dedicated server, 2026-10-30.)*
- [x] Deferred offset behavior is recorded separately from validated snapshot behavior. *(Rebasing is unsupported; see `MIGRATION_2_0.md`.)*

This guide was checked against the current FNS sources and installed UE 5.8 headers/dispatch code. No product code was changed, and compilation, automation, PIE, streaming and query performance were not run for this guide.
