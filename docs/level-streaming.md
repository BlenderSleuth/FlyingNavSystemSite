# Level Streaming

Flying navigation is built in separate [chunks](usage.md#chunk), which allows it to load and unload with the owning level (like Recast navmeshes do). There are two ways to stream chunks: inside streaming levels, which load into a persistent level, or with [World Partition](#world-partition) cells.

If your project doesn't use either, all the navigation is always loaded and available. You don't need anything on this page.

## How chunks are stored {#chunks}

Chunks are cubes on a [grid](usage.md#chunk-grid) fixed to the world, with the chunk at cell (0, 0, 0) centred on the world origin. Without World Partition, each chunk is `Navigation Data Chunk Grid Size` across, which is set in World Settings and shared by every Flying navigation data in the level. It's 102,400 cm by default, and at least 1000 cm. With World Partition, chunks are the cells of its grid instead.

When you build the octree, each chunk is stored in the level it belongs to:

- A chunk overlapped by a streaming level's Nav Mesh Bounds Volumes is saved in that streaming level. The chunk loads and unloads with the level.
- A chunk overlapped by no streaming level's bounds touch is saved in the persistent level. The chunk is always loaded.
- A chunk can only have one owner, so bounds in two streaming levels can't touch the same chunk. [Grid snapping](#grid-snapping-utility) lines up bounds with the chunks.

![A grid of chunks seen from above, with the chunks touched by streaming level A's bounds saved in A, those touched by streaming level B's bounds saved in B, the rest saved in the persistent level, and one chunk touched by both, which isn't allowed](images/level-streaming/chunk-ownership.svg)

## Streaming levels {#streaming-levels}

### Setting it up

1. Keep one `FlyingNavigationData` actor for each Flying agent in the persistent level, with `Runtime Generation` set to `Static`.
2. Put Nav Mesh Bounds Volumes in the streaming levels that should own each area, and [snap them to the grid](#grid-snapping-utility).
3. Load and show every streaming level, then click `Build->Build Paths`.
4. Save the persistent level and every streaming level that changed.

The same steps move an existing project's navigation into streaming levels: build with all of the streaming levels loaded, then save all the levels at once.

### Rebuilding {#rebuilding}

Rebuilding replaces the saved chunks in every loaded level, whether it's shown or hidden. A few things follow from that:

- Hidden levels lose their navigation. A hidden level's bounds aren't counted, so a hidden level's chunks are left out of the build and its saved navigation is cleared (the same as Recast). `Build Paths` and `Rebuild Navigation Data` ask first when any levels are hidden, and `Yes All` shows them all and carries on with the build.
- To keep a level's navigation as it is, unload the level instead of hiding it before you rebuild.
- Navigation is only built from the geometry that's currently loaded. If geometry from one level affects a chunk owned by another level, load both levels when you build or keep the levels in separate chunks.
- Each Flying agent's chunks are stored separately, so rebuilding one navigation data leaves the other agents' chunks alone.

### Changing the grid or the geometry

After changing `Navigation Data Chunk Grid Size` or the level geometry, rebuild with the affected levels loaded before you stream them together.

Make sure you save every level that changed. A streaming level you don't save keeps its old chunks. If the chunk size changed, they're ignored when the level streams in, with a warning that starts `Ignoring Flying navigation chunk`. But if only another setting changed, like the agent radius, the old chunks load without any warning.

### Limits

- Streaming levels need an identity transform. Navigation is stored in world space, so a level can't be moved, rotated or scaled when it loads. See [Streaming levels at an offset](upgrading.md#streaming-levels-at-an-offset).
- `Runtime Generation` can't be `Dynamic`. Dynamic navigation is built while the game runs, so none of it is saved in streaming levels.
- World origin rebasing isn't supported.

See [Limitations](limitations.md#streaming) for the rest.

## World Partition {#world-partition}

!!! warning "Experimental"

    World Partition streaming is experimental in 2.0, and how its chunks are sized and built may change in later 2.x versions.

### Setting it up

Turn on `World Partitioned` in the `Streaming` category of the `FlyingNavigationData` actor. It can only be turned on in a World Partition map.

The World Partition runtime hash's default grid needs to be a fixed 3D grid, such as a 3D LHGrid in a Runtime Hash Set. Each cell of that grid is a chunk, so the grid's cell size is the chunk size. 2D grids and the Runtime Spatial Hash stream in columns, so they aren't supported. The build stops with an error if it detects an unsupported setup.

To turn on `World Partitioned` for every Flying navigation data in your project, like Recast's `Is World Partitioned Navmesh`, add this to `DefaultEngine.ini`. Maps without World Partition ignore it:

```ini
[/Script/FlyingNavSystem.FlyingNavigationData]
bWorldPartitioned=True
```

With `World Partitioned` disabled in a World Partition map, the navigation is saved in the persistent level and always loaded (the same as a Recast navmesh without World Partition).

### Building

Build with `Build->Build Flying Navigation` in the editor, or with the World Partition builder commandlet:

```text
-run=WorldPartitionBuilderCommandlet -Builder=FlyingWorldPartitionNavigationDataBuilder
```

!!! warning "Always build Flying navigation after Unreal's default World Partition Navigation Builder"
    This includes after cleaning Recast's navigation. Unreal's builder deletes every navigation chunk actor, including Flying chunk actors, and still reports success. Building Flying navigation afterwards puts them back and leaves Recast's alone.

A few other things to know:

- Specifying `-CleanPackages` with the Flying builder deletes every Flying chunk actor but leaves Recast's alone.
- A runtime data layer that's loaded in the editor is always included in the build. A data layer that isn't loaded is only included if it's listed in `Base Navmesh Data Layers` (the same as with Unreal's own builder).
- Each chunk actor holds every Flying agent's navigation for its cell (relevant to multi-agent setups).

### Missing chunk actors

When you open a World Partition map whose Flying navigation has been built but has no chunk actors, the editor shows a notification and logs a warning:

```text
(navigation data) was built, but (map) has no Flying navigation chunk actors. Unreal's World Partition navigation builder deletes them; run -Builder=FlyingWorldPartitionNavigationDataBuilder after it.
```

Nothing else warns you. The navigation data still says it's built, and a cooked build of the map has no Flying navigation. Build Flying navigation again to fix it.

### Dedicated servers {#dedicated-servers}

A dedicated server only loads the World Partition cells near its streaming sources if server streaming is on. See [Dedicated servers](multiplayer.md#dedicated-servers) on the Multiplayer page.

## Paths into unloaded space {#unloaded-space}

Paths can only go through chunks that are loaded. Unloaded chunks are treated as blocked space. Where a path's goal is in [unloaded space](usage.md#loaded):

- With partial paths allowed, the path goes as far as it can through the loaded chunks. A path that's being followed is queried again when more chunks load, to take advantage of the newly loaded navigation.
- Without partial paths, the path fails.
- `Move To` checks the goal against the navigation before searching, which fails in unloaded space. To move towards unloaded space, turn off `Project Goal Location` on the behavior tree `Move To` task, or `Project Goal on Navigation` on `Move To Location or Actor`. `AI Move To` always checks, so it can't be used for this.
- Raycasts hit where they reach unloaded space.

To wait for navigation to load, use [Has Loaded Navigation Data](blueprint-nodes.md#data-built) or [Get Loaded Navigation Chunk Count](blueprint-nodes.md#chunk-count).

## Grid snapping {#grid-snapping-utility}

To keep bounds in neighboring streaming levels from overlapping the same chunk, snap them to the chunk grid. Select the Nav Mesh Bounds Volumes and run `FlyingNav.SnapSelectedVolumes` in the console, or `FlyingNav.SnapAllVolumes` for every volume in the level. Both can be undone.

Snapping uses the level's chunk grid (or the World Partition grid when it streams with World Partition). Snapping works without any built data. For the snap modes and the Editor Utility Blueprint nodes, see [Grid snapping](blueprint-nodes.md#grid-snapping).
