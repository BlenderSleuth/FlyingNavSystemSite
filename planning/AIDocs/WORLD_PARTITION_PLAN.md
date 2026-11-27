# FlyingNavSystem World Partition Refactor

## Summary

Adopt Unreal's native `ANavigationDataChunkActor` streaming lifecycle while storing FlyingNavSystem data in `UFlyingNavigationDataChunk`. Preserve the existing monolithic SVO path for non-partitioned worlds.

World Partition support must treat volumetric streaming as a first-class case. In particular, a 3D `URuntimePartitionLHGrid` must produce independently streamable navigation chunks in X, Y, and Z rather than XY columns spanning a global Z envelope. Because Unreal's stock navigation builder still creates 2D navigation-data columns, add a plugin-owned World Partition builder with 3D iteration.

**Descoped from 2.0:** 2D grids (XY column chunks for a 2D LHGrid or an older 2D World Partition setup). The builder requires the runtime hash's default grid to be a fixed 3D grid and stops with an error naming the grid otherwise. The 2D items below are struck out or removed.

This refactor initially ships static baked chunks plus runtime streaming, but the generation and registry boundaries must support a later local runtime-generation scheduler without another data-model rewrite.

## Status (2026-10-30)

Status pass against the `world-partition` branch after the 2026-10-30 scope decisions. `REMAINING_WORK.md` tracks the open work. Items in this document carry a marker where their status is known:

- **Done**: implemented as written.
- **Changed**: implemented or decided differently; the note says how.
- **Deferred**: not in 2.0.

Unmarked items in sections that an Implementation Order step marks done were part of that step; they are not individually re-verified here.

## Architectural Decisions

### Keep each SVO cubic

- Keep `FSVOData` as a cubic octree. Its scalar `SideLength`, cubic node extents, 3D Morton encoding, eight-child hierarchy, layer construction, neighbor generation, raycasting, and projection logic all rely on cubic nodes.
- Do not add anisotropic or rectangular octree roots in this refactor. Power-of-two side ratios would still require per-axis depth or a forest of cubic roots, changing node addressing and most traversal code for little benefit to the target grid.
- Distinguish two bounds in every chunk:
  - **Storage bounds:** the aligned cube represented by the SVO.
  - **Owned bounds:** the exact region for which the chunk may answer navigation queries.
- A fully empty cubic region collapses efficiently in the sparse representation, although padding is not literally free when geometry or an ownership boundary forces subdivision. This is not an issue for 3D LHGrid cells, which are already cubes.
- Require every storage side to be an integer power-of-two voxel span at the selected resolution. Validate the SVO layer limit during the build and fail with an actionable error instead of silently changing resolution.

### Use fixed cubic navigation cells on a 3D LHGrid

- Detect the selected World Partition runtime partition in editor builds. On UE 5.8+, query `GetFixedGridInfo()`; on UE 5.7, use the public `GetCellSize()` and require explicit Flying settings for grid origin and confirmation that the grid is 3D because those values have no public accessor. Do not use private-property reflection. **Changed (088985d):** UE 5.7 reads the default grid's `Origin` and `bIs2D` through reflection instead of explicit settings (`WorldPartition.ChunkLattice`, `WorldPartition.Grid2DRejected`).
- For `URuntimePartitionLHGrid` with `bIs2D == false`:
  - Align navigation chunks to the LHGrid `Origin`.
  - Default the navigation chunk side to the LHGrid base `CellSize`.
  - Use an optional non-negative navigation grid-level setting so the side is `CellSize * 2^Level`; level 0 is the recommended default for maximum 3D streaming granularity. **Deferred:** chunks are always the base `CellSize` (level 0).
  - Build one cubic SVO for each relevant `(X, Y, Z)` navigation coordinate.
- Do not mirror the LHGrid's variable actor-placement levels as overlapping navigation SVOs. The loose hierarchy decides which cell owns source actors; navigation uses one non-overlapping fixed level so every point has one owning chunk and no duplicate graph data.
- Large actors assigned to coarser LHGrid levels are still geometry sources for every navigation chunk they overlap. Builder load bounds must include the generation halo so those actors are present when a base navigation cell is rasterized.
- ~~For a 2D LHGrid or older 2D World Partition setup, retain XY navigation chunks using `WorldSettings.NavigationDataChunkGridSize`, with each chunk covering the configured Flying navigation Z envelope.~~ Descoped from 2.0: 2D grids are rejected with an error.
- Reject ambiguous automatic selection when a world has multiple applicable runtime partitions. Add an explicit runtime-partition name override and log the discovered candidates. **Deferred:** the runtime hash's default grid is used; there is no override.
- Store explicit `GridOrigin` and optional `GridLevel` overrides in the Flying navigation configuration. On UE 5.8+, validate overrides against the discovered fixed-grid information; on UE 5.7, treat the explicit values as required build inputs and include them in the build-config hash. **Deferred;** UE 5.7 uses reflection instead (see above).

### Make immutable chunk revisions the generation boundary

- Refactor generation around an immutable `FFlyingSVOGenerationRequest` rather than mutable state on `AFlyingNavigationData`.
- Each request contains the chunk key, storage bounds, owned bounds, raster/gather bounds, inclusion bounds, voxel and agent settings, geometry snapshot, build-config hash, revision, cancellation token, and target source (`Baked` or `RuntimeGenerated`).
- Worker code must consume captured plain data and must not dereference streamed actors or other `UObject`s off the game thread.
- Generation produces an immutable `TSharedRef<const FSVOData>` plus boundary descriptors. Publishing or replacing a chunk is a game-thread registry operation.
- This same request/result path serves monolithic editor builds, World Partition baking, and the later local runtime generator.
- **Changed:** the request is `FFlyingSVOBuildRequest`, and cancellation is a token on the build instance. It has no build-config hash, revision or target source: a build settings hash on the navigation data replaces the per-chunk hash, and revisions and sources are deferred with runtime generation.

## Chunk Data and Identity

- Add `bIsWorldPartitioned` to `AFlyingNavigationData`, defaulting to false. **Done** as `bWorldPartitioned`. The first World Partition release supports static baking and runtime streaming only.
- Add `FFlyingNavigationChunkKey`, containing:
  - Runtime-partition name or stable grid identifier.
  - Navigation grid level.
  - Signed 64-bit X, Y, and Z coordinates.

  **Changed:** the key is the cell coordinate only (`FInt32Vector CellCoordinate`): one grid per dataset, at level 0, with 32-bit coordinates.
- Define chunk-key scope explicitly. The runtime registry is owned by one `AFlyingNavigationData` dataset, so the grid coordinates need only be unique within that dataset. Persist `NavigationDataName` and the supported-agent/build configuration with the payload, and reject chunks that target another dataset. If a future shared registry serves multiple navigation datasets, add a stable dataset identifier to the key before that change ships.
- Add `UFlyingNavigationDataChunk : UNavigationDataChunk`, containing:
  - One immutable serialized `FSVOData`.
  - Chunk key, storage bounds, and exact owned bounds.
  - Compact boundary-node descriptors for all six faces.
  - Voxel size, agent configuration, build-config hash, source type, and revision. **Changed:** no build-config hash, source type or revision (see the request status above).
  - Versioned, size-prefixed serialization and `NavigationDataName` ownership.
- Treat the serialized chunk key and build-config hash as authoritative. Actor labels and locations are diagnostic, not identity.
- Give all chunks in one navigation dataset a common world-aligned voxel lattice. Quantize seam descriptors in lattice coordinates rather than independently rounded world-space floats.
- Define each boundary descriptor as a traversable face patch containing its local `FSVOLink`, face direction, integer-lattice extent, leaf resolution, and any clearance information required by the supported agent. Include subnodes, support deterministic one-to-many matching where different leaf sizes meet, and create a seam only for a positive-area face overlap; edge-only and corner-only contact is not traversable.
- Gather geometry using a halo of at least one voxel plus agent radius. Rasterize the storage cube and force refinement of any traversable leaf that straddles an owned-bounds plane until the ownership boundary lies on child/voxel planes. Then apply deterministic half-open owned bounds, mark non-owned nodes unavailable, and finalize connectivity. This prevents both holes and duplicate ownership at seams.

## Editor Builder

- Add a `FlyingNavSystemEditor` module with `UFlyingWorldPartitionNavigationDataBuilder`.
- Use origin-aligned volumetric iteration, compatible with `IterativeCells` semantics, for a 3D LHGrid. ~~`IterativeCells2D` for column-based navigation~~ is descoped from 2.0.
- Do not assume Unreal's generic iterative builder grid shares the LHGrid origin: generic `IterativeCells` regions are anchored at world origin. Implement a custom loading mode or override the builder run/loading logic so 3D iteration regions are anchored to the selected navigation-grid origin. Each navigation chunk is written by exactly one iteration, determined by its owned-bounds center, while the loaded region expands by the raster/gather halo. If an engine-version adapter must use the generic iterative grid, its overlap must cover both grid-origin misalignment and the generation halo, with the same deterministic ownership rule.
- Derive the aligned iteration size from an integer number of navigation chunks. Clip iteration to the union of Flying navigation bounds rather than traversing unused world height.
- Discover relevant navigation chunk coordinates from actor descriptors and navigation bounds without loading the whole world. A chunk is relevant when its owned bounds intersect a supported Flying navigation volume.
- Within each loaded builder region:
  - Capture geometry once on the game thread.
  - Dispatch independent SVO requests under a global worker and memory limit. **Deferred:** the builder builds one chunk at a time; each build rasterizes across `MaxThreads`.
  - Save completed chunks incrementally so a large 3D bake does not retain the entire result set.
- Create or update native `ANavigationDataChunkActor` external actors with exact 3D `DataChunkActorBounds`. This allows a 3D LHGrid to assign and stream chunk actors by their volumetric bounds.
- Explicitly assign every created chunk actor to the selected runtime grid with the engine's runtime-grid API, set its location from the owned-bounds center for diagnostics, and validate the cooked actor descriptor's runtime partition and volumetric bounds.
- Do not use `UActorPartitionSubsystem`'s XY cell coordinate as the identity for 3D chunks. Locate existing Flying chunks by `FFlyingNavigationChunkKey`, because multiple chunks may share X/Y while differing in Z.
- Use separate native chunk actors for 3D Flying cells. Do not add a vertically bounded Flying payload to a Recast XY-column actor because one actor has one streaming-bounds value for all payloads. Payload co-location is allowed only when the actor bounds and streaming identity are genuinely identical.
- Preserve Recast and other navigation payloads already present in a legitimately shared actor; replace only the matching Flying chunk. Delete an actor only when it has no remaining navigation payloads.
- Provide a clean mode that removes only FlyingNavSystem chunks and preserves unrelated payloads and actors. **Done:** `-CleanPackages` on the Flying builder.
- Support deterministic incremental rebuilds: a requested dirty/build region expands by the halo, rebuilds only intersecting owned chunks, and updates the immediately adjacent seam descriptors. **Deferred.**
- Treat builder ordering as an integration contract: every standard Recast rebuild or clean that can recreate native navigation chunk actors must be followed by the Flying builder. Prefer a project command or orchestration script that always enforces the sequence and detects missing Flying payloads after Recast finishes. **Changed:** no orchestration script. The ordering is documented in `LEVEL_STREAMING.md`, and opening a map whose built Flying data has no Flying chunk actors warns in the editor (1e936ec). Recast's builder deleting Flying chunk actors is a known 2.0 limitation.
- Document running the Flying builder after Unreal's standard Recast builder:

  ```text
  -run=WorldPartitionBuilderCommandlet -Builder=FlyingWorldPartitionNavigationDataBuilder
  ```

- Implement the standard navigation hooks:
  - `SupportsStreaming`
  - `FillNavigationDataChunkActor`
  - `OnStreamingNavDataAdded`
  - `OnStreamingNavDataRemoved`
  - `GetWorldPartitionNavigationDataBuilderOverlap`

  **Done** except `GetWorldPartitionNavigationDataBuilderOverlap`: the Flying builder expands each pass's load bounds by its own overlap (half a cell plus the gather radius).

## Runtime Registry and Streaming

- Maintain a game-thread-owned registry keyed by `FFlyingNavigationChunkKey`. Pathfinding captures a complete immutable `FMultiSVOQuerySnapshot`, containing strong references to every participating `FSVOData`, chunk attachment IDs and revisions, owned/storage bounds, a loaded-chunk spatial lookup, immutable seam adjacency, frontier metadata, composite connectivity state, uniform dataset settings, and a registry epoch. No query may read mutable seam or registry state after capturing its snapshot.
- Assign each attachment a monotonically increasing 32-bit `ChunkAttachmentId`. Reserve zero as invalid and define wraparound as a fatal/rebuild-required condition rather than allowing aliasing. Pack the attachment ID with the existing 32-bit `FSVOLink` into a 64-bit composite node reference, add compile-time width assertions, and reject stale IDs. References remain session-local and must never be serialized into gameplay state.
- When baked and runtime-generated revisions share a key, expose only the selected current revision to new snapshots. Existing queries retain their captured revision until completion or explicit cancellation.
- On attach or replacement, match lattice-quantized descriptors on every touching face and construct transient bidirectional seam links. Support all six directions and different node sizes at a seam.
- Publish attachment, replacement, detachment, seam adjacency, frontier state, and composite connected components atomically as one new snapshot epoch. Chunk-local component IDs remain local; the snapshot either supplies transient cross-chunk component connectivity or omits any early connectivity rejection that cannot be answered correctly.
- On detach, remove the chunk from future snapshots and invalidate active `FFlyingNavigationPath` instances that reference it so normal observers can request repathing. An in-flight query may safely finish against its retained snapshot, but before publishing its result it must compare the captured epoch/revisions with the current registry. If any referenced chunk was detached or replaced, cancel or invalidate the result instead of delivering an immediately stale path.
- Represent loaded-empty chunks explicitly and keep them distinct from unloaded chunks. Loaded-empty chunks contribute checked spatial coverage even when they contain no traversable nodes, which allows raycasts to distinguish verified empty space from an unloaded gap.
- Treat unloaded navigation space as unavailable. Queries fail when no loaded start node exists. The first release searches only the currently loaded connected island and does not infer routes through unloaded chunks.
- Define partial-path behavior for an unloaded destination explicitly:
  1. Resolve the start against a loaded chunk; fail if no loaded start node exists.
  2. Retain the requested goal as a world position even when it has no loaded end node.
  3. Treat free nodes on chunk faces as frontier candidates when the build made a chunk beyond that face (recorded per chunk in `FSVOData::NeighborChunkFaces`) and it is not resident.
  4. Search loaded topology with the unloaded goal as a virtual node joined by every frontier node, at the cost of reaching a point just inside its frontier face plus a straight line on to the goal; the search stops when it reaches the virtual goal.
  5. If `bAllowPartialPaths` is true, return a path to that frontier point classified as `UnloadedGoalFrontier`; otherwise fail. If no frontier is reachable, or the goal is loaded but disconnected, retain the best-explored-node partial-path semantics with `LoadedDisconnected`.
- A potential future feature may add a small always-resident chunk manifest containing bounds and coarse adjacency. That manifest could support global coarse routing through unloaded regions and inform streaming requests without retaining individual SVO payloads. It is not required, generated, loaded, or queried in the first release.
- Keep streaming state independent from geometry-generation state. Loading a baked chunk must never implicitly trigger generation in the first release.

## Query Refactor and Compatibility

- Replace the single-SVO graph assumption with a graph snapshot exposing node position, size, neighbors, projection, ownership, and multi-chunk raycasting.
- Keep local SVO neighbor traversal unchanged; add seam neighbors through the transient boundary map.
- Run A*, Theta*, and Lazy Theta* over composite node references, preserving cross-chunk path quality instead of routing through one selected portal per chunk.
- Move heuristic, traversal-cost, node-compensation, and line-of-sight operations from `FSVOQuerySettings`' single `FSVOData` pointer to the graph interface.
- Create pathfinding graph state per query, removing the shared sync/async graph mutex.
- Carry the existing multi-frame time and expansion budgets into composite searches so query cost remains bounded as the loaded island grows. Report budget exhaustion separately from unreachable and unloaded-frontier results.
- Update projection, random-point queries, `TestPath`, connectivity checks, debug rendering, memory reporting, world offsets, and raycasts to operate over loaded chunks. Weight random selection by traversable volume rather than uniformly by chunk. Multi-chunk raycasts return the closest obstruction and fail closed at unloaded gaps.
- ~~Keep chunk keys and lattice coordinates stable in unshifted logical world coordinates. Apply world-origin offsets consistently to runtime positions, bounds, spatial lookup, and raycasts when publishing a new snapshot; never derive a different key after rebasing.~~ **Changed:** world origin rebasing is unsupported in 2.0. `ApplyWorldOffset` logs an error and leaves Flying navigation unmoved (`Streaming.WorldOriginShiftUnsupported`; `MIGRATION_2_0.md`).
- Preserve current Blueprint pathfinding APIs. In World Partition mode:
  - Preserve `IsNavigationDataBuilt` for compatibility but document that it means at least one compatible chunk is loaded, not that the global navigation world is resident. Add a more precise `HasLoadedNavigationData` or chunk-state enum for new callers. **Done:** documented, plus `HasLoadedNavigationData`; no chunk-state enum.
  - `CurrentlyBuiltVoxelSize` reports the uniform dataset resolution and becomes invalid if incompatible chunks are detected. **Changed:** moot, because chunks on another grid are rejected with a warning (58a4f9b).
  - Add `GetLoadedNavigationChunkCount` and a chunk-state diagnostic dump. **Done:** `GetLoadedNavigationChunkCount`. **Deferred:** the dump.
- Continue loading existing monolithic SVO data when World Partition mode is disabled. Enabling it requires a chunk rebuild; incompatible versions or build hashes are skipped with an actionable warning. **Changed:** chunks on another grid are skipped with an actionable warning, and a build settings hash on the navigation data makes `NeedsRebuild` report settings changes in the editor.

## Preparing for Local Dynamic Runtime Generation

The dynamic generator is deferred, but this refactor must establish the following extension points:

**Deferred** with runtime generation (decided 2026-10-30), except where marked.

- Add a game-thread dirty-region API that maps an `FBox` to affected chunk keys without immediately deciding how work is scheduled.
- Keep geometry capture behind a source interface so editor actor-descriptor gathering and future runtime collision/navigation-octree gathering feed the same immutable request format.
- Store a source type and revision in each registry entry. A future runtime result can replace the baked revision for one key without mutating either payload in place.
- Make seam rebuilding local: replacing one chunk recomputes only its six faces and affected neighbors.
- Keep connectivity/component data chunk-local plus transient across seams. Do not bake a global component ID that would require rebuilding the whole loaded graph after a local change.
- Separate generation, publication, and retirement. A future scheduler can coalesce dirty bounds, enforce time/memory budgets, cancel superseded jobs, and publish completed revisions atomically.
- Retain baked data as a fallback while a runtime replacement is building or if it fails. The later feature can choose policy explicitly rather than losing navigation during regeneration.
- Include revision IDs in cached paths and reject or repath when any referenced chunk revision is replaced. **Done** through chunk snapshot IDs, which do the revision job for invalidation (late results: 79c4449).
- Treat dedicated-server streaming as an explicit integration dependency. Server-authoritative AI requires server-side World Partition streaming sources, supplied either by players/gameplay or a future Flying navigation source provider; rendering-driven client residency is not sufficient. **Done:** validated 2026-10-30 in PIE with a dedicated server, with server streaming off and on; documented in `LEVEL_STREAMING.md`.

## Implementation Order

1. **Done, changed:** Introduce chunk keys, storage/owned bounds, serialization versions, build hashes, and immutable generation request/result types while keeping monolithic generation working. No per-chunk build hashes (see above).
2. **Done:** Refactor rasterization, hierarchy, connectivity, cancellation, and geometry capture to operate on the request/result boundary.
3. **Done:** Add the runtime chunk registry, complete immutable graph snapshots, composite node references, snapshot-level connectivity, and stale-reference/result validation.
4. **Done:** Refactor all pathfinding and navigation queries to the multi-chunk graph, including explicit unloaded-goal frontier handling and query budgets, initially using manually attached test chunks.
5. **Done:** Add exact six-face patch descriptors, boundary refinement/ownership rules, and local attach/detach/replacement seam construction. Descriptors and ownership rules first; local seam construction added 2026-11-02 in 52f1f05, with sweep patch matching in a32dd55 (`REMAINING_WORK.md` section 2): an attach or detach rebuilds only the seams on the changed chunk's faces; connected components are rebuilt over (chunk, local component) pairs, which stays linear in resident chunks but cheap (0.67 ms per attach with 4096 resident, from 238 ms).
6. **Done, changed:** Implement ~~the 2D builder path and~~ the native chunk-actor lifecycle, preserving existing monolithic and Recast behavior and enforcing builder ordering. The 2D builder path is descoped from 2.0. Builder ordering is documented and checked in the editor, not enforced (see Editor Builder).
7. **Done:** Add 3D LHGrid discovery, origin-aligned custom volumetric iteration, runtime-grid assignment, 3D external-actor identity, and vertical streaming tests.
8. **Partly done:** Add incremental build/clean workflows, diagnostics, cook coverage, dedicated-server coverage, ~~world-origin rebasing~~, and performance budgets. Done: clean (`-CleanPackages`), diagnostics, a packaged build of the test scenarios, and dedicated-server coverage. Deferred: incremental builds. Rebasing is unsupported. Performance budgets: none; benchmarks report only (`Benchmark.FlyingNav.*`: four query benchmarks, `AttachCost`, `LoadedMemory` and `PatchCounts`).
9. **Deferred:** Expose the dirty-region and revision-publication extension points, but do not implement runtime geometry scheduling or the optional always-resident coarse manifest in this release.

## Test Plan

**Status (2026-10-30):** the automated suite has 99 tests and passes on UE 5.7 and 5.8. Not covered, by decision: build-hash rejection and source/revision round-trips (no per-chunk hashes or revisions), multiple world-origin shifts (rebasing unsupported), and incremental rebuilds and dynamic-readiness (deferred). UE 5.7 uses reflection rather than explicit settings. Open validation gaps, including performance, are listed in `REMAINING_WORK.md` section 3.

- **SVO invariants:** cubic storage bounds, power-of-two voxel span, forced refinement at ownership planes, deterministic half-open owned-bound exclusion without holes or duplicates, layer-limit rejection, empty-cell compression, and world-grid alignment.
- **Serialization:** version rejection, build-hash rejection, 64-bit signed chunk coordinates, source/revision round-trip, and stale composite references.
- **Grid mapping:** positive and negative LHGrid coordinates, non-zero origin, level 0 and configured higher levels, UE 5.7 explicit settings, UE 5.8 auto-discovery and override validation, rejection of 2D grids, edge-clipped navigation bounds, and multiple-partition selection errors.
- **Seams:** all six faces, equal and mixed node sizes, deterministic one-to-many face-patch matching, subnodes, blocked faces, no edge/corner-only traversal, descriptor quantization, attach/detach/replacement idempotency, and missing vertical neighbors.
- **Navigation:** same-chunk and cross-chunk paths for A*, Theta*, and Lazy Theta*; vertical paths; an unloaded start; an unloaded goal with partial paths allowed and denied; deterministic selection among multiple loaded frontiers; loaded-but-disconnected partial paths; endpoint projection; volume-weighted random points; snapshot-level connectivity; query-budget exhaustion; and multi-cell raycasts across loaded-empty and unloaded regions.
- **Streaming:** independent chunks above and below the same XY coordinate, complete-snapshot safety during unload/replacement, result-publication races, stale path invalidation/repath notification, server-side streaming sources on a dedicated server, ~~multiple world-origin shifts~~, and bounded memory as a 3D streaming source moves.
- **Editor integration:** build, incremental rebuild, and Flying-only clean on 3D partitioned maps; non-zero LHGrid origin with iteration boundaries that would otherwise be misaligned; cooked runtime-grid and volumetric-bounds validation; separate 3D FNS and Recast actors; save/reload external actor packages; cook; and stream cells in PIE. Test Recast build -> Flying build -> Recast rebuild -> Flying rebuild and verify the documented orchestration contract.
- **Dynamic-readiness:** replace one baked chunk with a synthetic runtime revision, keep an in-flight snapshot alive safely, rebuild only local seams, fall back after a failed replacement, and coalesce dirty-region-to-key mapping.
- **Regression:** existing non-partitioned static and dynamic generation, serialization, level transforms, drawing, and Blueprint helpers.
- **Performance:** bake time and peak memory, empty versus geometry-heavy SVO size, attach/replacement seam time, query time across many chunks, and loaded-memory scaling in X/Y/Z.
- Compile and test against UE 5.7 and 5.8. Keep version-gated adapters for earlier supported engine branches where the World Partition builder or runtime-partition APIs differ.

## Release Constraints

- First release: static bake plus runtime streaming; no runtime geometry regeneration.
- World Partition chunk streaming requires a fixed 3D grid as the runtime hash's default grid; 2D grids are not supported.
- First-release pathfinding is resident-island pathfinding: unloaded chunks are unavailable, and no global route or streaming request is inferred through them. The optional always-resident bounds/coarse-adjacency manifest is a future feature.
- `FSVOData` remains cubic and its local node representation remains unchanged.
- 3D mode uses one non-overlapping fixed navigation grid level, even though the LHGrid uses multiple loose hierarchy levels for source actors.
- Navigation chunk actors use exact volumetric streaming bounds; no engine-source modification is required.
- World Partition node references are session-local and are not serialized into gameplay state.
- Recast and Flying builder ordering is part of the supported build workflow, and 3D Flying payloads do not share Recast XY-column actors.
- Dedicated servers require appropriate server-side World Partition streaming sources for the navigation chunks needed by authoritative AI.
- World origin rebasing is unsupported: Flying navigation logs an error and does not move.
- Supported engines: UE 5.7 and 5.8.
