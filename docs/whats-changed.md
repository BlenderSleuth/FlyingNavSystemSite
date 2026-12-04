# What changed in 2.0

This page covers what's been updated in 2.0, starting with what's new. If you're upgrading a 1.x project, read [Upgrading from 1.x](upgrading.md) first: it has the steps you actually need to take.

## New in 2.0

- **Level streaming.** Navigation is built in chunks on a grid fixed to the world. Each streaming level stores and owns chunks (similar to Recast), so navigation loads and unloads with its level. See [Level Streaming](level-streaming.md).
- **World Partition (experimental).** Chunks follow the World Partition 3D grid and stream with the configured cells. Build them with `Build->Build Flying Navigation`, or with the builder commandlet. See [World Partition](level-streaming.md#world-partition).
- **Paths towards unloaded space.** A path to a goal in an unloaded chunk goes as far as possible within the loaded chunks, then a path being followed is re-queried when chunks are loaded.
- **A new async pathfinding scheduler.** It needs no setup. You can limit how many searches run at once, and choose whether path results arrive while the game is paused.
- **Octree drawing in packaged builds.** It's opt-in, and `Set Drawing Enabled` or the `FlyingNav.Draw` console command turns it on and off at runtime. See [Octree Visualization](octree-visualization.md).
- **Grid snapping** for Nav Mesh Bounds Volumes, so neighbouring streaming levels don't claim the same chunk.

## Async pathfinding

<!-- "Aborted requests never call back" moves to C++ changes: AbortAsyncFindPathRequest isn't Blueprint-callable. -->

In 1.x, async queries only ran over several frames if `Flying Navigation System` was selected as the navigation system class. Now in 2.0, a new scheduler runs queries in every project without any extra setup. This affects the `Find Path To Location Asynchronously` and `Find Path To Actor Asynchronously` nodes, and paths those nodes keep up to date. The built-in AI MoveTo, Behavior Tree MoveTo and EQS search synchronously, so they aren't affected.

What's different:

- **Path results wait while the game is paused.** They're still calculated as soon as possible, but they aren't delivered to the game thread until the game unpauses. 1.x delivered them while paused. To return to that behaviour, enable `Deliver Pathfinding Results While Paused` in `Project Settings->Plugins->Flying Navigation System`.
- **Path results arrive after most actors have ticked**, in the same frame the request was made or the next. 1.x delivered them before actors ticked, but at least two frames after the request was made. Because 2.0 starts each search immediately, results usually arrive at least a frame sooner.
- **`Get Pathfinding Query Settings` runs on the game thread** when you make the request. In 1.x it could run on a worker thread (woops), so a Blueprint implementation of the Flying Object Interface is now safe to use with async queries.

There's also a new setting on the same page: `Max Concurrent Pathfinding Queries` (4 by default) sets how many searches run at once. Any requests made beyond that wait in a queue.

## Pathfinding results

<!-- The error flags, CostLimit and QueryReason values move to C++ changes: none of them is Blueprint-visible. -->

### Partial paths

Disabling `Allow Partial Path` on a MoveTo is now respected. Before in 1.x, it was ignored and pathfinding only used the `Allow Partial Paths` property in the query settings. Now a path can only be partial if both allow it. MoveTo allows partial paths by default, so unless you've disabled it there the query settings are still the decider.

A goal inside blocking geometry now also respects `Require Navigable End Location`, which is enabled by default. If the goal can't be moved into adjacent free space, the query fails instead of returning a partial path towards it, to match the behaviour of Recast. To get the 1.x behaviour back, disable `Require Navigable End Location` on the Behavior Tree MoveTo task or the `Move To Location or Actor` node.

### Paths towards unloaded space

With streamed navigation, a path to a goal in an unloaded chunk goes as far as the loaded navigation allows, ending at the edge closest to the goal. If partial paths are allowed, that's what you'll get. When more chunks load, a path currently being followed is recalculated. This ensures that the agent carries on once the goal's chunk is loaded.

MoveTo projects its goal point onto navigation before searching, which that fails in unloaded space and causes the move to fail before any path is found. Recast behaves the same way with World Partition. To move towards unloaded space, turn off `Project Goal Location` on the Behavior Tree MoveTo task, or `Project Goal on Navigation` on `Move To Location or Actor`. The simpler `AI MoveTo` node always has this option enabled, so it can't be used for this purpose.

### Checking for loaded navigation

`Is Navigation Data Built` is deprecated in Blueprint: use `Has Loaded Navigation Data` instead, which does the same check but under a more precise name. With streamed navigation, both are true when at least one chunk is loaded, not necessarily when all navigation is resident. `Get Loaded Navigation Chunk Count` tells you how many chunks are loaded.

## Queries

<!-- ProjectPoint's ignored Extent argument and BatchRaycast node references go in "C++ changes". -->

### Path smoothing

Smoothed paths (`Smooth Path` in the query settings) are now raycasted against blocked voxels to prevent leaving free space. 1.x could return a curve that cut through geometry near corners.

The curve still passes through every point of the unsmoothed path. Each stretch between two points is sampled about `Smooth Path Sample Length` apart, and stays straight if its curve would enter blocked space. 

The standalone `Smooth Path` and `Smooth Path Points` nodes haven't changed and still don't check the navigation.

### Point projection

Projecting a point onto the navigation now finds free space in neighbouring chunks too. It also prefers space connected to the goal point, as was originally intended - a bug in 1.x made it prefer unconnected space. The search distance is still the navigation data's `Project Point Extent`, in voxels.

### Random points

`Get Random Point` now picks a point evenly from all loaded navigable space. 1.x favoured large open nodes, and could return a point inside geometry. It checks every loaded chunk on each call, so avoid calling it every frame in a large world.

`Get Random Point In Navigable Radius` and `Get Random Reachable Point In Radius` now fail for a negative radius, as they do when querying a Recast navmesh.

### Raycasts

A raycast (`Octree Raycast`, or the engine's navigation raycasts) now only reports a clear line-of-sight if the whole ray stays within navigable space. The Theta* and Lazy Theta* shortcuts follow the same rule.

- **A ray that leaves the navigation returns a hit at the exit point.** 1.x treated everything outside the octree as clear. A ray also returns a hit where it enters an unloaded chunk.
- **With `Use Exclusive Bounds`, a ray returns a hit where it leaves the excluded space.** 1.x treated large excluded areas as clear.
- **A zero-length ray acts as a point query** It reports a hit if the point is navigable. Every ray also returns a hit at its start point when no navigation is loaded, or when its end point is invalid.
- **A ray that misses reports its end as the hit location**, to match Recast's behaviour. 1.x left the hit location unchanged in this case.

## Generation

### Voxel grid and clearance near surfaces

In 1.x the octree was centred on the navigation bounds, so its voxels moved whenever the bounds changed. In 2.0 every chunk sits on one grid fixed to the world, centred on the world origin. Voxel boundaries fall at fixed world positions, such as z = 0, and moving or resizing the bounds no longer changes the navigation.

In 2.0 geometry that *just* touches a voxel now blocks it. This means that a surface lying exactly on a voxel boundary, like a floor at z = 0, blocks the voxels on both sides of it, and free space starts a full voxel above the surface. In 1.x it could start anywhere from zero to one voxel above. A path goal at floor level is in the blocked layer and gets moved up into the free voxel above, which is reached by the default `Project Point Extent` of one voxel.

If your agents need to fly closer to surfaces like this, you'll need to lower `Max Detail Size` or move the surface.

### Exclusive bounds

Without `Use Precise Exclusive Bounds`, `Use Exclusive Bounds` only blocks octree nodes that are entirely outside the navigation bounds. A free node that's partly inside the bounds stays free, so free space can end up extending past the bounds by up to the size of a free node. In open space a whole chunk can be one free node, so a chunk only partially within the bounds becomes entirely navigable. Turn on `Use Precise Exclusive Bounds` (axis-aligned box bounds only) to make the bounds an exact edge.

### Runtime generation

`Force Rebuild On Load` replaces `Build On Begin Play`, which is deprecated and hidden. A level or ini file that enables `Build On Begin Play` still works, because loading moves the setting across to the new property. Resave the level, and rename `bBuildOnBeginPlay` to `bForceRebuildOnLoad` in your ini files. Unlike `Build On Begin Play`, it also makes the editor rebuild navigation when it opens the level if `Update Navigation Automatically` is on.

The rest works as in 1.x: with `Runtime Generation` set to `Dynamic`, navigation is only rebuilt when something asks for it, and each rebuild rebuilds all of it. Moving, spawning or destroying geometry still doesn't rebuild navigation by itself.

### Too much geometry in a chunk

If a chunk would need more than 4,194,304 leaf nodes, the build now stops with an error instead of crashing:

```text
LogFlyingNavSystem: Error: The Flying navigation chunk centered at (...) has too much geometry at this detail size: its leaf layer would need more than 4194304 nodes. Increase MaxDetailSize or use smaller navigation chunks.
```

If this happens the whole rebuild is discarded and the previous navigation is kept. Increase `Max Detail Size`, or make the chunks smaller so that each chunk fits within the limit:

- Without World Partition, lower `Navigation Data Chunk Grid Size` in World Settings.
- With World Partition, chunks are the cells of the runtime grid, so lower that grid's `Cell Size` in its Runtime Hash Set settings instead. This also changes how the rest of the level streams.

## Octree drawing

2.0 has a new, much more memory efficient octree renderer. It draws nodes and sub-nodes only, so these 1.x options that are not compatible with the new renderer are gone: `Draw Neighbour Connections`, `Draw Simplified Connections`, `Node Centre Radius` and `Colour By Connected`. Values for these properties that are saved in your levels are ignored without a warning.

The other drawing options work as before, and the `Navigation` show flag (the P key) shows and hides the visualisation in the editor.

Drawing now also works in packaged builds. It's compiled out by default, so you have to opt in, then turn on `Allow Drawing In Game World` on the navigation data. At runtime, `Set Drawing Enabled` or the `FlyingNav.Draw 0|1` console command turns it on and off. Packaged builds ignore the `Navigation` show flag. See [Octree Visualization](octree-visualization.md) for the setup.

Drawing has a cost with streamed navigation. This is because each chunk that streams in or out redraws all loaded chunks, and every chunk is drawn whether it's on screen or not. The cost is negligible on small maps, but may cause rendering hitches on very large ones. The 2.0 renderer can still draw the octree voxel visualisation for much larger maps than the 1.x version.

## Removed and moved

### Apply Level Transform On Begin Play

This setting is gone. Navigation data is now always saved in world space, so a streaming level that's moved, rotated or scaled can't use its saved navigation. When the level streams in its navigation doesn't load and Unreal logs:

```text
LogFlyingNavSystem: Error: Cannot attach Flying navigation from (...): streaming level transform must be identity for world-space storage.
```

See [Level Streaming](level-streaming.md) for how streamed navigation works.

### Blueprint nodes moved

The Flying Navigation nodes keep their names and pins, but they've moved in the node menu if you're looking for them. Most were under `AI|Navigation`, and now they're under `Flying Navigation` for consistency: `Flying Navigation|Pathfinding` (the async path nodes, path following and smoothing), `Flying Navigation|Spline`, `Flying Navigation|Generation` (`Rebuild All Flying Navigation`) and `Flying Navigation|Debug`.

The nodes you call on a `FlyingNavigationData` actor haven't moved. They're under `Generation`, `Raycast` and `Display`, and `Rebuild Flying Navigation` is under `Utilities|Flow Control`. See [Blueprint Nodes](blueprint-nodes.md) for where each one is.

### World origin rebasing

World origin rebasing isn't supported in 2.0. 1.x moved its navigation when the world origin shifted, but 2.0 stores navigation immutably in world space and leaves it where it is. After a shift, every query (paths, raycasts, projection and random points) is off by the shift, and the log says:

```text
LogFlyingNavSystem: Error: (...): World origin rebasing is not supported. Flying navigation was not moved by (...) and no longer matches the world.
```

Large World Coordinates and World Partition cover most of what origin rebasing was used for. Turn off `Enable World Origin Rebasing` in World Settings, and remove any calls to `Set World Origin Location`.

## C++ changes

### Removed and renamed

`UFlyingNavigationSystem` is removed. Use `UNavigationSystemV1`, and remove any `Cast<UFlyingNavigationSystem>` checks. Its async functions are replaced by ones in `UFlyingNavFunctionLibrary`:

| `UFlyingNavigationSystem` (1.x) | `UFlyingNavFunctionLibrary` (2.0) |
|---|---|
| `FindPathAsyncMultiFrame` | `FindPathAsync` |
| `AbortAsyncFindPathRequestMultiFrame` | `AbortAsyncFindPathRequest` |
| `PostponeMultiFrameAsyncQueries` | Removed. Queries no longer block the game thread. |

Other removed and moved names:

| 1.x | 2.0 |
|---|---|
| `FAsyncPathFindingQueryMultiFrame` | Removed. |
| `FAsyncPathQueryHandle` | Moved to `FlyingNavSystem::FAsyncPathQueryHandle`. |
| `AFlyingNavigationData::GetSVOData()` | Removed. Use `CaptureNavigationSnapshot_ThreadSafe()`, which returns a `FFlyingNavigationSnapshotRef`. |
| `AFlyingNavigationData::`<br>`GetSyncPathfindingGraph()`,<br>`FSVOPathfindingGraph` | Removed. Pathfinding runs on the snapshot. |
| `TaskGraph.TaskPriorities.`<br>`NavTriggerAsyncQueriesMultiFrame` | Console variable removed. Delete it from your ini files. |

If you wrote custom queries against `FSVOData`, you'll need to rewrite them. Navigation data is now stored as a set of chunks, each with its own `FSVOData`. A snapshot holds all the loaded chunks plus the seams between them. Capture one snapshot per query and use it for everything in that query (capturing a snapshot just copies a shared ref, so it's efficient). A `NavNodeRef` from a 2.0 query now contains both the chunk and octree node link (`FFlyingWorldNodeRef`), so don't cast one straight into an `FSVOLink`.

### Async queries

`UFlyingNavFunctionLibrary::FindPathAsync` runs every query through the new scheduler.

- **Aborted requests never call back.** In 1.x, aborting a query that had already started still called its completion delegate. If you relied on that callback to clean up, clean up when you abort the query instead.
- **Calling `UNavigationSystemV1::FindPathAsync` directly still works**, but the whole query runs on a worker thread, so it uses the navigation data's `Default Query Settings` and ignores `IFlyingObjectInterface`. The first such query logs a warning, so you'll be notified if you run into this limitation. The worker also reads `Default Query Settings` and `Project Point Extent` as the query starts, so don't change them while these queries might be running. Use `UFlyingNavFunctionLibrary::FindPathAsync` to set per-agent settings.

### Path results

- **`FFlyingNavigationPath::QueryReason`** says why a path ended where it did, as an `EFlyingNavQueryReason`. For example, `UnloadedGoalFrontier` is a partial path towards a goal in a chunk that isn't loaded, and `LoadedDisconnected` means the goal can't be reached from the loaded navigation. Each value is described in `FlyingNavQueryTypes.h`.
- **Failed paths are flagged** with `IsErrorStartLocationNonNavigable` and `IsErrorEndLocationNonNavigable`, as Recast flags them.
- **The query's `CostLimit` is honoured.** The search skips any node whose estimated total cost is over it. A search stopped by the limit reports `BudgetExhausted` and returns a partial path if partial paths are allowed. 1.x ignored `CostLimit`. It's unlimited by default, so this only affects queries that explicitly set it.

### Projection and raycasts

- **`ProjectPoint` and `BatchProjectPoints` ignore their `Extent` argument.** 1.x treated it as a point to prefer projecting towards, but the engine passes a box extent there. The search distance is the navigation data's `Project Point Extent`.
- **`BatchRaycast` hits store a node reference**: the navigable node the ray was in when it hit, as Recast stores the last polygon. It's invalid when the ray hit at a start point that isn't navigable.
