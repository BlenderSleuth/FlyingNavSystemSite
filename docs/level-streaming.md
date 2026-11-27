# Grid-aligned level chunk streaming

The level build/storage and attach/detach integration is implemented. Payload and callback lifecycle behavior is
covered by automation, and an editor build, save and reload, and streaming in PIE and in a packaged Development build
were validated in a project map.

Use one persistent FlyingNavigationData actor with static runtime generation. Build navigation with the desired
streaming levels loaded and visible. Put navigation bounds in the levels that should own the corresponding chunks, and
save those levels after building.

Chunks are cubes of World Settings' **Navigation Data Chunk Grid Size** (at least 1000 cm), with cell (0,0,0) centered
on the world origin; every Flying navigation data actor in the map uses this size. Chunks intersecting a streaming
level's navigation bounds are stored in that level's NavDataChunks array. A whole chunk has exactly one owner:
overlapping bounds from different streaming levels must not claim the same cell. Unclaimed chunks remain persistent. A rebuild replaces saved chunks in every loaded level, visible or hidden; unload a
level to retain its existing bake. A hidden level's navigation bounds are unregistered, so a rebuild leaves its cells
out and clears its saved chunks, as Recast does. The Rebuild Navigation Data button therefore asks first when streaming
levels are hidden, as Build Paths does; Yes All shows them and continues.

Stored payloads use world coordinates directly for static zoning. Streaming levels must have an identity transform;
rotation, scale, translations, and world-origin rebasing are unsupported. On streaming load, stored chunks attach
directly into the navigation registry without transient copies. Two loaded levels cannot occupy the same navigation cell.

The persistent actor's inline archive naturally excludes resident level-owned chunks based on outer level ownership,
so unloading the level actually removes its navigation without requiring auxiliary tracking arrays. World Partition
retains its existing external chunk-actor build and storage path.

Build and save the persistent map and all modified sublevels together when migrating existing inline-only navigation.
Navigation is baked from the geometry visible during the build; levels whose geometry affects the same chunk must be
streamed together or use separate cells.

After changing the navigation cell size or source geometry, rebuild the affected levels before streaming them together.
Newly stored level chunks replace earlier data for the same navigation actor name; chunks for other navigation actors
are retained.

Save every modified sublevel after building. A sublevel left unsaved keeps its old chunks on disk: if the cell size
or grid changed they are rejected with a warning when the level streams in, but if only other build settings changed,
such as the agent radius, they attach without one.

## World Partition

With `bWorldPartitioned` set on the FlyingNavigationData actor, chunks are the cells of the World Partition runtime
hash's default grid. That grid must be a fixed 3D grid, such as a 3D LHGrid in a Runtime Hash Set, which is the tested
setup. 2D grids and the Runtime Spatial Hash, which stream in XY columns, are not supported: the builder stops with an error.

Default the flag on for every Flying navigation data actor in the project's `Config/DefaultEngine.ini`, as is usual
for Recast's `bIsWorldPartitioned` (**IsWorldPartitionedNavMesh**):

```ini
[/Script/FlyingNavSystem.FlyingNavigationData]
bWorldPartitioned=True
```

Otherwise each Flying navigation data actor the editor creates, for example when you add a Flying agent, starts with it
off. The flag only applies in partitioned worlds: elsewhere it is cleared when the actor spawns or loads and can only be
edited in partitioned worlds, so non-partitioned maps in the same project keep their navigation.

With the flag off in a partitioned world, the actor's navigation is resident, like a non-partitioned Recast navmesh:
built in the editor, saved in the actor and always loaded. The editor loads the navigable world before building it.

Build with the World Partition builder commandlet:

```text
-run=WorldPartitionBuilderCommandlet -Builder=FlyingWorldPartitionNavigationDataBuilder
```

Always run it after Unreal's World Partition navigation builder (`-Builder=WorldPartitionNavigationDataBuilder`),
including after a Recast clean. That builder deletes every navigation chunk actor, Flying ones included, and reports
success. This is a known limitation of 2.0: Flying chunk actors derive from Unreal's navigation chunk actor, which
Unreal's builder treats as its own. Running the Flying builder afterwards restores them and leaves Recast's chunk actors
untouched.

When a map with built Flying navigation but no Flying chunk actors opens in the editor, a notification and an Output
Log warning say so. Nothing else does: the warning is editor-only, the navigation data still reports itself as built,
and a cooked build of the map has no Flying navigation.

### Dedicated servers

By default a dedicated server keeps every World Partition cell loaded (`wp.Runtime.EnableServerStreaming=0`), so all
Flying navigation chunks are resident and server-side AI can path anywhere the navigation was built, at the cost of
server memory for all of it.

With server streaming enabled (`wp.Runtime.EnableServerStreaming=1`, plus `wp.Runtime.EnableServerStreamingOut=1` to
unload cells), the server loads only the cells near its streaming sources, such as players. Flying navigation then
behaves as in a standalone game: chunks outside those cells are unloaded space, and paths towards them are partial.
Server-side AI away from players needs a streaming source of its own, such as a World Partition Streaming Source
component.

Clients have no navigation unless the project enables **Allow Client Side Navigation**. Without it, Flying queries on a
client fail and log `NavSys == nullptr`.

## Grid Snapping Utility

To prevent border-straddling errors where neighboring streaming levels inadvertently claim the same discrete navigation
cell, `NavMeshBoundsVolume` actors can be snapped directly to the navigation chunk grid.

By default the utilities use the world's chunk grid, which needs no built navigation: the World Partition runtime hash's
grid when the map streams World Partition chunks, otherwise cubes of World Settings' Navigation Data Chunk Grid Size
centered on the world origin. Passing a chunk side length instead previews the non-World Partition grid of that size.

- **Editor Console Commands**:
  - `FlyingNav.SnapSelectedVolumes`: Snaps all currently selected `NavMeshBoundsVolume` actors in the viewport/outliner
    to the active chunk grid, rebuilding brush geometry and setting unrotated/unscaled transforms with undo/redo support.
  - `FlyingNav.SnapAllVolumes`: Snaps all `NavMeshBoundsVolume` actors in the active world.
- **Editor Blueprint Utility**:
  - `UFlyingNavGridSnappingUtility` provides Blueprint and Python callable functions: `SnapVolumeToGrid`,
    `SnapSelectedVolumes`, `SnapVolumesInLevel` and `SnapAllVolumesInWorld` for volumes, and `SnapBoxToGrid`,
    `IsBoxSnappedToGrid`, `GetOverlappingCellCoordinates` and `DoBoxesShareCells` for boxes, for example to check that
    two streaming levels' bounds share no cell.
- **Snapping Modes**:
  - `ExpandToEnclose` (default): Expands bounds outward so that every cell touched by the volume is enclosed.
  - `RoundToNearest`: Rounds bounds extents to the nearest cell boundary planes.
  - `ShrinkToInside`: Shrinks bounds to strictly include internal cells (or at least one cell).
