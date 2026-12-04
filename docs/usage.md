# Usage

This page explains how the Flying Navigation System works and what each of its settings does. If you haven't set it up yet, start with the [Quick Start](start.md).

## Terminology {#terminology}

### Unreal Engine terms

#### Recast {#recast}

[Recast](https://github.com/recastnavigation/recastnavigation) is the navmesh library that ships with Unreal Engine. It's the normal navigation you'd use for walking characters.

#### Navigation system {#UNavigationSystem}

`UNavigationSystemV1` is owned by the world. It handles every navigation query and build request, and passes them to the right navigation data. FNS v2.0 doesn't need a custom navigation system class.

#### Navigation data {#ANavigationData}

`ANavigationData` is an actor that Unreal spawns in the level for each agent when there's a Nav Mesh Bounds Volume. `ARecastNavMesh` and `AFlyingNavigationData` are both navigation data: one builds a navmesh, the other builds Flying navigation.

#### Agents {#FNavAgentProperties}

Agents are set up in `Project Settings->Navigation System->Supported Agents`, and each pawn describes itself with `Nav Movement->Movement Capabilities` on its movement component. Unreal uses these to decide which navigation data a pawn uses. See [Flying and Recast agents in one project](upgrading.md#flying-and-recast-agents-in-one-project) for how that matching works and how to control it.

### Flying Navigation System terms

#### Octree {#Octree}

A data structure which partitions a 3D space by recursively subdividing a cube into eight subcubes. Each node has 0 or 8 children. A Sparse Voxel Octree (SVO) is an octree designed for space that's mostly empty: storage and computation are spent on the detailed areas, and not wasted on large open spaces.

[![Octree2](https://upload.wikimedia.org/wikipedia/commons/thumb/2/20/Octree2.svg/512px-Octree2.svg.png)](https://commons.wikimedia.org/wiki/File:Octree2.svg "WhiteTimberwolf, PNG version: Nü, CC BY-SA 3.0 <http://creativecommons.org/licenses/by-sa/3.0/>, via Wikimedia Commons")

In 1.x there was one octree for the whole level. In 2.0 there's one octree per [chunk](#chunk).

#### Nodes and SubNodes {#nodes}

A node of the octree is one of the subdivisions in the diagram above. It's easiest to picture it as a node of the tree on the right.

For memory efficiency, the smallest voxels are stored differently. Each leaf node is a 4x4x4 grid of SubNodes, stored in a 64-bit integer, so each SubNode uses 1 bit. `Actual Voxel Size` on the navigation data is the size of these SubNodes. For more on how this works, see [3D Flight Navigation Using Sparse Voxel Octrees](http://www.gameaipro.com/GameAIPro3/GameAIPro3_Chapter21_3D_Flight_Navigation_Using_Sparse_Voxel_Octrees.pdf) by Daniel Brewer.

#### Rasterisation {#rasterization}

The step of building the octree where voxels are tested against the level geometry to see whether they overlap it. Only geometry inside a Nav Mesh Bounds Volume is used. The result is a version of the level made entirely of voxels, where a voxel is either free or blocked.

#### Chunk {#chunk}

Flying navigation is built in cubes called chunks, each with its own octree. Chunks are built and stored separately, which is how navigation can stream in and out with levels.

#### Chunk grid {#chunk-grid}

Chunks sit on a grid fixed to the world origin. Each cell of the grid is one chunk. The cell size is `Navigation Data Chunk Grid Size` in World Settings, or with World Partition, the cell size of the runtime hash's grid. Moving or resizing the bounds never moves the grid (unlike 1.x).

#### Loaded and unloaded space {#loaded}

Pathfinding can only use chunks that are loaded. A chunk owned by a streaming level that isn't loaded is unloaded space: paths can't enter it, and raycasts hit where they reach it. See [Level Streaming](level-streaming.md).

#### Seam {#seam}

Where two chunks meet. Paths, raycasts and projection cross seams between loaded chunks as if the navigation were one piece.

## Voxels, clearance and the grid {#clearance}

Because the grid is fixed in the world, voxel boundaries fall at fixed positions, such as z = 0. Moving the bounds changes which chunks are built, but not where the voxels are.

Geometry that touches a voxel blocks it. A surface lying exactly on a voxel boundary, like a floor at z = 0, blocks the voxels on both sides of it, so free space starts a full voxel above the floor.

![A floor on a voxel boundary blocks the voxels above and below it, and a goal on the floor is moved up to the first free voxel](images/usage/voxel-clearance.svg)

Path endpoints are often in blocked space, because a pawn's location is measured from its feet. When the start or goal of a path is blocked, it's moved up by the pawn's half height, and if that's still blocked, to the nearest free voxel within [Project Point Extent](#project-point-extent). The default of one voxel is enough for a goal on a floor.

If your agents need to fly closer to surfaces, lower [Max Detail Size](#max-detail-size) or move the surface so it's not exactly on the voxel boundary.

## Navigation data settings

These are all on the `FlyingNavigationData` actor in your level, one for each Flying agent. In the editor, changing a Generation setting that affects the octree marks the navigation as needing a rebuild.

### Generation {#generation}

#### Clear Navigation Data {#clear-data}

Deletes the navigation this actor has built.

#### Rebuild Navigation Data {#rebuild-data}

Rebuilds the navigation, the same as `Build->Build Paths` in the toolbar. It needs `Update Navigation Automatically` turned on in Editor Preferences, so use Build Paths if that's disabled.

If any streaming levels are hidden, FNS asks before building. Hidden levels are left out of the build and lose their saved navigation, as with Build Paths.

#### Stop Rebuild {#cancel-rebuild}

Cancels the current rebuild.

#### Max Detail Size {#max-detail-size}

Size in Unreal Units (cm) of the smallest details that can be captured. The default is 256.

Smaller values let agents fit through smaller gaps and fly closer to surfaces, but the build takes longer and uses more memory.

#### Subdivisions {#subdivisions}

Number of layers each chunk's octree has, including the SubNode layers. Display only.

#### Actual Voxel Size {#actualvoxelsize}

Actual side length of the smallest voxels. Display only.

!!! info "How Subdivisions and Actual Voxel Size are calculated"

    Each chunk's octree is a cube the size of a [chunk grid](#chunk-grid) cell. Subdivisions is the lowest integer N such that `ChunkSize / 2^N <= MaxDetailSize`:

    ```cpp
    Subdivisions = FMath::CeilToInt(FMath::Log2(ChunkSize / MaxDetailSize));
    ```

    `Actual Voxel Size` is then `ChunkSize / 2^Subdivisions`, so it's always less than or equal to `Max Detail Size`. Subdivisions is at least 4 (plus [Thread Subdivisions](#ThreadSubdivisions)) and at most 15.

    For example, with the default chunk size of 102,400 cm and a `Max Detail Size` of 256, Subdivisions is 9 and `Actual Voxel Size` is 200.

#### Currently Built {#currently-built}

Shows whether the loaded navigation matches the current settings and can be used for pathfinding. Display only.

#### Multithreaded {#multithreaded}

Build on multiple threads (highly recommended). This is an advanced setting.

#### Thread Subdivisions {#ThreadSubdivisions}

How many times to subdivide each chunk at the start of the build, to run each part on its own thread. Each level is 8 times as many parts: 1 is 8, 2 is 64, and so on. It also raises the minimum Subdivisions by the same amount. This is an advanced setting.

#### Max Threads {#max-threads}

Maximum number of threads to use when rasterising. The default is one less than your CPU's thread count. If set to the available CPU threads or more, it can lock up your computer until the build is done. This is an advanced setting.

#### Use Agent Radius {#use-agent-radius}

Whether to expand the voxel collision test by the agent's `Agent Radius` (see `Project Settings->Navigation System`). This is an advanced setting.

This is useful for making sure large agents don't collide with objects. The build expands triangles along their normals to inflate the geometry by the agent radius. Use it with caution, as you don't want small agents to end up inside geometry.

!!! info "Max Detail Size can be a better option than Use Agent Radius"

    Instead of using this option, a larger `Max Detail Size` is a good and fast way to navigate a scene with a large agent. Remember, you can build more than one octree by adding more agents in `Project Settings->Navigation System->Supported Agents`.

!!! warning "BSP level geometry"

    BSP geometry with subtraction volumes can give inaccurate results with `Use Agent Radius`, because the resulting mesh isn't watertight.

#### Use Exclusive Bounds {#exclusive-bounds}

Whether to keep pathfinding inside the navigation bounds. This is an advanced setting.

On its own, this only blocks octree nodes that are entirely outside the bounds. A free octree node that's only partly inside the bounds is still navigable. This means that the allowed navigation volume can extend past the defined bounds by up to the size of one node. In entirely open space a whole chunk can be a single free node, so a chunk only partly overlapping with the defined bounds becomes an entirely navigable volume.

#### Use Precise Exclusive Bounds {#precise-exclusive-bounds}

Makes the bounds an exact boundary for `Use Exclusive Bounds`, by adding extra geometry at their edges. This only works with axis-aligned box bounds. This is an advanced setting.

### Streaming {#streaming}

#### World Partitioned {#world-partitioned}

Streams navigation with World Partition. The Flying navigation chunks match the cells of the runtime hash grid, which must be a 3D grid. It can only be enabled in a World Partition map. When it's disabled in a World Partition map the Flying navigation is always loaded.

#### Navigation Data Chunk Grid Size {#chunk-grid-size}

The side length of each chunk without World Partition. It's shown here but set in World Settings, and it's shared by every Flying navigation data in the level. It isn't used when `World Partitioned` is enabled.

See [Level Streaming](level-streaming.md) for how chunks are assigned to levels.

### Pathfinding {#pathfinding}

These are the `Default Query Settings`, used by every path query unless the AI Controller provides its own with the [Flying Object Interface](#interface).

#### Pathfinding Algorithm {#algorithm}

Algorithm to use for pathfinding.

- **A\*** is the fastest, but produces jagged paths, because it doesn't check line of sight.
- **Theta\*** is the slowest and finds the shortest path.
- **Lazy Theta\*** is faster but less accurate than Theta\*. This is the default, and recommended.

#### Allow Partial Paths {#partialpaths}

Whether to find a path when the goal can't be reached. Off by default.

A path can only be partial if both this and the query allow partial paths. Move To nodes allow partial paths by default, so unless you turn off `Allow Partial Path` on the node, this setting is the decider.

!!! danger "Warning!"

    Can cause a large performance hit, because the algorithm will search all of the available space before giving up. Not recommended.

#### Heuristic Scale {#heuristic-scale}

How much to scale the A\* heuristic by. High values can speed up pathfinding, at the cost of accuracy. All three algorithms use the distance to the goal as a heuristic to speed up the search. This scale weights the search towards or away from the heuristic:

```cpp
float TotalCost = TraversalCost + DistanceToGoal * HeuristicScale;
```

#### Use Unit Cost {#unit-cost}

Makes all nodes, regardless of size, the same cost. Speeds up pathfinding at the cost of accuracy (AI prefers open spaces).

By default, the cost to traverse a node is the distance between nodes, which can make the search spend a lot of time in dense areas looking for the best route. With every node the same cost, it can quickly find a path through open space without looking through the smaller nodes.

#### Use Node Compensation {#node-compensation}

Compensates node size even more, by multiplying node cost by 1 for a leaf node, and 0.2 for the root node:

```cpp
TotalCost *= (1.f - LayerProportion * 0.8f);
```

Where `LayerProportion` is 0 for a leaf node and 1 for the root node.

#### Max Iterations {#max-iterations}

The number of iterations to run the search for before giving up. The default of -1 means no limit. If `Allow Partial Paths` is on, the path found so far is returned, otherwise the query fails.

Use it to cap the cost of a partial path search that can't find its goal. 1,000,000 is a reasonable place to start testing.

#### Use Pawn Center For Path Following {#pawn-centre}

Moves the path points up so that flying pawns follow the path through their centre, rather than their feet. On by default.

The AI Controller's path following moves a pawn by its feet location, which is the bottom of its movement component's `UpdatedComponent` bounds. That's correct for walking, but a flying pawn would fly with its feet along the path. This option moves the path up to compensate.

This was spelled `Use Pawn Centre For Path Following` in 1.x.

#### Smooth Path {#smooth-path}

Turns the path into a curve, using a Catmull-Rom spline. Off by default.

The curve still passes through every point of the original path. Where a stretch of the curve between two points would go into blocked space, that stretch stays straight. The [Quick Start](start.md#step-12-smooth-the-path) shows a path before and after.

#### Smooth Path Sample Length {#smooth-path-sample-length}

The distance between the points of a smoothed path, in cm. Shorter samples give a smoother path with more points. The default is 100.

#### Debug Path Color {#debug-colour}

The colour used to draw paths when [Draw Debug Paths](#debug-paths) is on.

#### Project Point Extent {#project-point-extent}

How far, in voxels, to search around a blocked path endpoint for a free voxel to use instead. The default of 1 checks the voxels next to it, which is enough for a goal on a floor (see [Voxels, clearance and the grid](#clearance)). It goes up to 5. Raise it if you use `Use Agent Radius`, which can leave endpoints further inside the inflated geometry.

### Geometry {#geometry}

#### Clear Geometry Drawing {#clear-geometry}

Clears the lines drawn by Draw Geometry from the viewport. It calls `FlushPersistentDebugLines`, so it also clears any other persistent debug drawing.

#### Draw Geometry {#draw-geometry}

Draws the triangles that are used to rasterise the octree. Useful for checking `Use Agent Radius`, which expands the geometry.

### Display {#display}

It's best to try these settings with a large `Max Detail Size`, so the viewport updates quickly.

#### Enable Drawing {#enable-drawing}

Whether this navigation data draws itself when navigation is shown (press `P` in the viewport, or `Show->Navigation`).

With more than one agent, Unreal turns this on only for the navigation data of the `Default Agent Name`, and off for the rest. It isn't saved with the level, so that happens again every time the level opens. Tick it again after opening the level, or press `Alt+N` in the viewport to cycle which navigation data is drawn.

#### Draw Octree Nodes {#draw-nodes}

Whether to draw the nodes of the octree. Doesn't apply to SubNodes. Off by default.

#### Draw Octree SubNodes {#draw-subnodes}

Whether to draw the SubNodes of the octree. Doesn't apply to nodes. On by default.

#### Draw Only Overlapped SubNodes {#overlapped-subnodes}

Draw only the SubNodes that overlap geometry, which are the blocked ones. On by default.

#### Node Margin {#node-margin}

Amount to shrink each drawn voxel by, to make the drawing easier to read (absolute measure). Can be useful to prevent flickering with a high Wire Thickness.

#### Wire Thickness {#thickness}

Thickness of the voxel wireframe, relative to the voxel size. 1.0 is a solid box.

!!! danger "Warning!"

    Don't drag it like a slider: the viewport can lag if the octree is built with a small detail size. Type in a value instead.

#### Draw Debug Paths {#debug-paths}

Draw paths when they're found, for example when Move To runs. Editor only.

#### Allow Drawing In Game World {#game-drawing}

Allow the octree to be drawn in PIE or a game. Drawing still starts off when you play, so turn it on with the `Set Drawing Enabled` node or the `FlyingNav.Draw 1` console command. In PIE you also need `show Navigation` in the console. Packaged builds will ignore that command, but need the plugin built with `WITH_FLYING_OCTREE_RENDERING=1`. See [Octree Visualization](octree-visualization.md#in-pie-and-in-game).

!!! info "Removed in 2.0"

    `Colour By Connected`, `Draw Neighbour Connections`, `Draw Simplified Connections` and `Node Centre Radius` were removed with the new octree drawing. See [What changed in 2.0](whats-changed.md).

### Runtime settings

These are Unreal's own settings on the same actor, under `Runtime`, and they decide when Flying navigation is built:

- **Runtime Generation**: `Static` (the default) uses the navigation built in the editor. `Dynamic` lets it be rebuilt while the game runs, but only when something asks for the rebuild. `Dynamic Modifiers Only` is the same as `Static` for Flying navigation, which doesn't use modifiers. Level streaming needs `Static`, unless `World Partitioned` is enabled.
- **Force Rebuild On Load**: with `Dynamic`, builds the navigation when the level loads. This replaces `Build On Begin Play` from 1.x.

See [Runtime Generation](runtime-generation.md) for rebuilding while the game runs.

## Per-agent query settings {#interface}

By default, path queries use the `Default Query Settings` on the `FlyingNavigationData` actor. To give an agent its own settings, implement the `Flying Object Interface` on its AI Controller. It has one function, `Get Pathfinding Query Settings`, where you can make the settings structure (or split the return pin). These settings replace the defaults whenever this controller asks for a path.

![Get pathfinding query settings function](images/usage1.png)

`Get Pathfinding Query Settings` runs on the game thread when the path is requested, so it's safe to implement in Blueprint. It's used by Move To, the synchronous path nodes, and the `Find Path To Location Asynchronously` and `Find Path To Actor Asynchronously` nodes. 

!!! warning "Per Agent Settings and `FindPathAsync`"
    Calling the engine's `UNavigationSystemV1::FindPathAsync` directly from C++ can't run `Get Pathfinding Query Settings` and instead falls back to the default settings.

## Project and world settings {#project-settings}

Flying navigation is also affected by a few settings outside the navigation data:

| Where | Setting | What it does |
|---|---|---|
| `Project Settings->Plugins->Flying Navigation System` | `Deliver Pathfinding Results While Paused` | Whether async path results are delivered while the game is paused. They're still found either way. Off by default; 1.x always delivered them. |
| `Project Settings->Plugins->Flying Navigation System` | `Max Concurrent Pathfinding Queries` | How many async path queries run at once. Further requests wait in a queue. The default is 4. |
| `Project Settings->Navigation System->Agents` | `Supported Agents` | Each Flying agent needs `Nav Data Class` set to `FlyingNavigationData`. See the [Quick Start](start.md#step-2-add-a-flying-agent). |
| `Project Settings->Navigation System->Navigation` | `Default Agent Name` | Set it to a valid agent name or None, or path requests can fail. |
| `World Settings->Navigation` | `Navigation Data Chunk Grid Size` | The [chunk](#chunk-grid) size without World Partition. |

To turn on `World Partitioned` for every Flying navigation data in the project, add this to `DefaultEngine.ini`. Maps without World Partition ignore it:

```ini
[/Script/FlyingNavSystem.FlyingNavigationData]
bWorldPartitioned=True
```

## Checking memory usage {#memory-usage}

To see how much memory the loaded Flying navigation is using, type these in the console:

```text
obj list class=FlyingNavigationData
obj list class=FlyingNavigationDataChunk
```

The first shows the navigation loaded on each `FlyingNavigationData` actor. The second shows navigation stored in streaming levels and World Partition chunk actors. The `NumKB` column is the size in memory. For example, the Quick Start level uses about 80 KB at a `Max Detail Size` of 256, and about 1 MB at 50.

The `Get Loaded Navigation Chunk Count` node tells you how many chunks are loaded at runtime.

## Elsewhere in the docs

- [Level Streaming](level-streaming.md): building navigation for streaming levels and World Partition.
- [Octree Visualization](octree-visualization.md): drawing the octree, in the editor and in game.
- [Troubleshooting](troubleshooting.md): common problems and how to fix them.

<!-- Add links as the split-out pages are written: Blueprint nodes (V1 "Blueprint Functions"), C++ API (V1 "C++ API
     Reference"), Runtime generation (V1 "Runtime Generation"; the Runtime settings link above points to What changed
     until then), Multiplayer and dedicated servers (V1 "Network Replication"), Async pathfinding, Limitations (V1
     "Turning off bCompileRecast"). -->
