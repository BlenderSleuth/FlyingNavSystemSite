# Blueprint Nodes

These nodes can be called from any Blueprint. Most of them are under `Flying Navigation` in the node menu. The rest belong to the `FlyingNavigationData` actor, so you'll need a reference to it first, from [Get Flying Navigation Data](#get-navdata).

You don't always need them: Unreal's own nodes, like `AI Move To` and the behavior tree `Move To` task, work with Flying navigation too. See the [Quick Start](start.md) for an example.

## Getting the navigation data

### Get Flying Navigation Data {#get-navdata}

Gets the `FlyingNavigationData` actor that a pawn uses, matched the same way as the pawn's own path requests. If the pawn uses other navigation data, like a Recast navmesh, it returns None.

Use an `Is Valid` node to check the result before using it:

![Get Flying Navigation Data from the controlled pawn, checked with Is Valid](images/blueprint-nodes/get-flying-navigation-data.png)

## Pathfinding

These nodes are under `Flying Navigation|Pathfinding`. Unreal's `Find Path To Location Synchronously` and `Find Path To Actor Synchronously` nodes also work with Flying navigation, but they search on the game thread, so a long search drops the frame rate. The asynchronous nodes below search on other threads instead.

### Find Path To Location Asynchronously {#pathfind-location}

Finds a path on another thread. The `Completed` pin fires once the path has been found, back on the game thread.

`Pathfinding Context` can be a pawn, a controller or a navigation data actor. It decides which navigation data is used, and lets a controller provide its own query settings with the [Flying Object Interface](usage.md#interface). If it's empty, the default navigation data is used. With more than one agent in your project, use the controlled pawn or the navigation data to make sure the right one is chosen.

The node only works with Flying navigation. If the context uses Recast, it logs a warning and `Completed` fires straight away with no path; use the synchronous nodes for Recast.

A few things to know about when `Completed` fires:

- **Results arrive on a later frame**, never during the call.
- **Results aren't delivered while the game is paused.** The search still runs, and `Completed` fires when the game is unpaused. To deliver them while paused, as 1.x did, turn on `Deliver Pathfinding Results While Paused` in `Project Settings->Plugins->Flying Navigation System`.
- **If the Blueprint that called the node is destroyed** before the search finishes, the search is cancelled and `Completed` never fires.

### Find Path To Actor Asynchronously {#pathfind-actor}

The same as Find Path To Location Asynchronously, but the path follows the `Goal Actor`. When the goal actor moves further than `Tether Distance` (default 50) from the end of the path, the path is found again, also on another thread. Keep a reference to the returned path to use the updates.

For example, to make an AI find a path to the player and follow it:

![Find Path To Actor Asynchronously from the controlled pawn to the player, then Request Move on success](images/blueprint-nodes/find-path-to-actor.png)

### Get Pathfinding Result {#getpathfindingresult}

Takes a path from any of the path nodes and returns how the search went:

| Result | Meaning |
|---|---|
| `Success` | A path was found. If partial paths are allowed, it might stop short of the goal. |
| `Fail` | Partial paths aren't allowed and the goal can't be reached: it's blocked, in a part of the navigation the start isn't connected to, or the search reached `Max Iterations`. |
| `Error` | The search couldn't run. The start is blocked or has no loaded navigation, the goal has no loaded navigation and partial paths aren't allowed, the goal is blocked and the query requires a navigable end location, or the search was cancelled. |
| `Invalid` | No result yet, while an async search is still running. |
| `Null` | There's no path at all. Check the log, and check `Default Agent Name` in Project Settings is a valid agent or None. |
| `RecastError` | The path came from Recast, not Flying navigation. Check your Recast agents aren't being picked for this pawn. |

Use a `Switch on EPathfindingResult` node to handle each case, as in the example above.

### Is Position A Valid Endpoint {#valid-endpoint}

Checks whether a position is in free space in the pawn's navigation, so it can be used as the start or goal of a path. It returns false if the position is blocked, has no loaded navigation, or the pawn doesn't use Flying navigation.

With `Allow Blocked` on, a blocked position also counts, as long as it has loaded navigation.

### Request Move {#request-move}

Makes an AI Controller follow a path from any of the path nodes, such as the async nodes. It returns the move's request ID, or an invalid one if the controller or path isn't valid.

Use it for paths you've found yourself. `AI Move To` and the `Move To` task find their own paths.

### Set Navigation Path Points {#nav-path-points}

Replaces the points of a path with your own array, so you can change a path in Blueprint before following it. For example, to keep a path at a fixed height, set the Z of each point and pass the array back in.

The new points aren't checked against the navigation.

### Smooth Path and Smooth Path Points {#smooth-path}

`Smooth Path` turns a path into a curve with a centripetal Catmull-Rom spline, then samples a point every `Sample Length` (default 100) along it. `Smooth Path Points` does the same to an array of points.

Unlike the [Smooth Path](usage.md#smooth-path) query setting, these nodes don't check the curve against the navigation, so it can cut through geometry near corners. For AI that follows paths, use the query setting instead.

### Get Actor Feet Location and Get Actor Feet Offset {#feet-location}

`Get Actor Feet Location` returns where a pawn's movement component says its feet are: the bottom of its root component's bounds. Without a movement component, it returns the actor location. `Get Actor Feet Offset` returns the offset from the feet to the actor location.

Path following moves pawns by their feet, which is why [Use Pawn Center For Path Following](usage.md#pawn-centre) exists. These nodes are useful if you move a pawn along a path yourself.

### Get Pathfinding Query Settings {#query-settings}

The function of the Flying Object Interface. See [Per-agent query settings](usage.md#interface).

## Generation

These nodes rebuild Flying navigation while the game runs. In a game, they only do anything if the navigation data's `Runtime Generation` is `Dynamic` (see [Runtime settings](usage.md#runtime-settings)). Each rebuild rebuilds all of the navigation, and moving geometry never starts one by itself.

!!! danger "Warning: Dynamic Rebuilding"

    Using a small detail size and a detailed level can cause a performance hit when rebuilding. Use with caution (and profiling). Turning off `Allow Drawing In Game World` helps.

### Rebuild All Flying Navigation {#rebuild-all-flying-nav}

Rebuilds every Flying navigation data in the world. It returns straight away, and the build runs in the background. Use [Rebuild Flying Navigation](#rebuild-navdata) to rebuild one navigation data and know when it's done.

### Rebuild Navigation Data and Rebuild Flying Navigation {#rebuild-navdata}

These rebuild one navigation data, so call them on the result of Get Flying Navigation Data.

- **Rebuild Navigation Data** (under `Generation`) returns straight away, before the build is done.
- **Rebuild Flying Navigation** (under `Utilities|Flow Control`) waits, and its `Completed` pin fires once the build finishes or is stopped. In a game with `Runtime Generation` set to `Static`, it fires straight away without rebuilding. Calling it again from the same node while it's waiting does nothing.

You can also bind `On Flying Nav Generation Finished` on the navigation data, which fires whenever a build finishes.

For example, to rebuild the navigation when an AI starts and check it worked:

![Rebuild Flying Navigation on the controlled pawn's navigation data, then Has Loaded Navigation Data](images/blueprint-nodes/rebuild-flying-navigation.png)

### Stop Rebuild {#stop-rebuild}

Cancels the current rebuild. `Rebuild Flying Navigation`'s `Completed` pin still fires, so check [Has Loaded Navigation Data](#data-built) to be sure there's navigation to use.

A rebuild doesn't replace the navigation until it's finished, so a cancelled rebuild keeps the old navigation. So does a rebuild that fails because a chunk has too much geometry (see [What changed](whats-changed.md#too-much-geometry-in-a-chunk)).

### Has Loaded Navigation Data {#data-built}

Whether there's navigation loaded to use for pathfinding and raycasts. With level streaming or World Partition, this means at least one chunk is loaded, not all of them.

It replaces `Is Navigation Data Built`, which still works but is deprecated.

### Get Loaded Navigation Chunk Count {#chunk-count}

How many [chunks](usage.md#chunk) of navigation are loaded right now. With streaming, you can use it to wait for navigation to load before asking for paths.

### Currently Built Voxel Size {#built-voxel-size}

Returns the voxel size of the loaded navigation, or 0 if none is loaded.

## Raycasts

### Octree Raycast {#raycast}

A fast raycast against the navigation, called on the navigation data. Returns true if the ray hit, with the hit in `Hit Location`.

In 2.0, the ray only misses if it stays in navigable space the whole way. It hits where it leaves the navigation, or reaches unloaded space, as well as where it hits blocked voxels. If it misses, `Hit Location` is the end of the ray. See [Raycasts](whats-changed.md#raycasts) for all the rules.

## Debug

### Draw Nav Path {#draw-navpath}

Draws a path from any of the path nodes. `Path Offset` moves the drawing by a fixed amount, and `Persistent` keeps it on screen between frames. For a path from Find Path To Actor Asynchronously, it also draws the tether distance around the end of the path. Development builds only.

### Set Drawing Enabled {#set-drawing-enabled}

Turns the octree drawing on or off while the game runs, called on the navigation data. It also needs [Allow Drawing In Game World](usage.md#game-drawing), and in packaged builds `WITH_FLYING_OCTREE_RENDERING=1`. The `FlyingNav.Draw` console command does the same for every Flying navigation data. See [Octree Visualization](octree-visualization.md).

## Splines

These nodes are under `Flying Navigation|Spline`. They make a Catmull-Rom spline object, for moving something along a smooth curve yourself instead of following a path.

### Make Catmull Rom Spline {#cr-spline-functions}

Makes a centripetal Catmull-Rom spline through `Path Points`, which needs at least 2 points. Returns None if it can't.

### Spline functions {#spline-functions}

These are called on the spline object:

- **Generate Spline**: refills the spline with new points. Returns whether the spline is valid.
- **Sample Spline By Parameter**: the point at `T`, from 0 (the first point) to 1 (the last point). Values outside that range are clamped.
- **Sample Spline By Distance**: the point a distance along the curve, in cm, clamped to its ends.
- **Find Parameter For Distance**: the `T` for a distance along the curve.
- **Equidistant Samples**: points every `Sample Length` along the curve.
- **Get Arc Length**: the approximate length of the curve.

For example, to move an actor along a path at a steady speed, make a spline from the path points, then on each tick add the distance travelled and use `Sample Spline By Distance`.

## Editor utilities: grid snapping {#grid-snapping}

These are editor-only nodes under `Flying Navigation|Snapping`, for Editor Utility Blueprints. They line Nav Mesh Bounds Volumes up with the [chunk grid](usage.md#chunk-grid), so that bounds in different streaming levels don't claim the same chunk. See [Level Streaming](level-streaming.md) for why that matters.

- **Snap Volume To Grid**, **Snap Selected Volumes**, **Snap Volumes In Level** and **Snap All Volumes In World** snap volumes, with undo.
- **Snap Box To Grid**, **Is Box Snapped To Grid**, **Get Overlapping Cell Coordinates** and **Do Boxes Share Cells** work on boxes, for example to check that two levels' bounds don't share a cell.

`Snap Mode` decides how a volume snaps: `Expand to Enclose Cells` (the default) grows it to cover every cell it touches, `Round to Nearest Boundary` moves each side to the nearest cell boundary, and `Shrink to Inside Cells` shrinks it to the cells fully inside it (at least one). Leave `Chunk Side Length` at 0 to use the level's own grid.

The `FlyingNav.SnapSelectedVolumes` and `FlyingNav.SnapAllVolumes` console commands do the same in the editor.
