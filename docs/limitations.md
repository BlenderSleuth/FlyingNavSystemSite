# Limitations

These are the things Flying Navigation System doesn't do, and how to work around them where you can. If something isn't working the way it should, see [Troubleshooting](troubleshooting.md) instead.

## AI and movement {#ai-implementation}

The plugin only performs pathfinding. It doesn't have its own movement components or behavior tree tasks. Use Unreal's, like `FloatingPawnMovement` and the `Move To` task, or build your own. The [Quick Start](start.md) shows how they fit together.

Crowds aren't supported for flying agents, because Unreal's crowd system needs a Recast navmesh. Use a plain `AIController` rather than `DetourCrowdAIController`.

`AI Move To`, `Move To Location or Actor` and the behavior tree `Move To` task all search for their path on the game thread, so a long search drops the frame rate. For long searches, use the [async path nodes](blueprint-nodes.md#pathfind-location) and follow the path with [Request Move](blueprint-nodes.md#request-move). [Async Pathfinding](async-pathfinding.md) shows how to wrap them in a custom behavior tree task.

## Pathfinding

### Navigation areas, modifiers and filters {#navarea}

Navigation areas, modifier volumes and query filters aren't supported. Every free voxel costs the same to cross, and `Calc Path Cost` returns the length of the path. The [query settings](usage.md#pathfinding) can bias the search towards larger, more open nodes.

### Per-agent settings with the engine's async route

If you call `UNavigationSystemV1::FindPathAsync` directly from C++, the query runs on a worker thread, so it ignores the [Flying Object Interface](usage.md#interface) and uses the navigation data's `Default Query Settings`. Use `UFlyingNavFunctionLibrary::FindPathAsync`, or the async Blueprint nodes, to use per-agent settings. See [Async queries](whats-changed.md#async-queries).

### Pathfinding performance {#performance}

A 3D search covers far more space than a search on a navmesh, so finding the absolute shortest path isn't always affordable. The [algorithm and cost settings](usage.md#pathfinding) trade accuracy for speed, and [Max Iterations](usage.md#max-iterations) puts a cap on how long one search can run.

The async path nodes run their searches on other threads, but only `Max Concurrent Pathfinding Queries` at once (4 by default). Further requests wait in a queue. See [Project and world settings](usage.md#project-settings).

## Building navigation

### Changing geometry {#runtime}

Changing the level geometry never rebuilds Flying navigation by itself, in the editor (even with `Update Navigation Automatically` on) or while the game runs. There's no way to rebuild only the part that changed: every rebuild rebuilds all of the navigation.

That means moving objects, like moving platforms, and simulated physics bodies aren't taken into account. Place a blocking volume anywhere a moving object might be, so the AI keeps clear of the whole area.

To rebuild while the game runs, set `Runtime Generation` to `Dynamic` and use the [rebuild nodes](blueprint-nodes.md#rebuild-navdata). Nothing is logged when a build at runtime finishes, so bind `On Flying Nav Generation Finished` on the navigation data if you need to know.

### One navigation data per agent {#octree}

Each Flying agent has one `FlyingNavigationData` actor, built in chunks across all the bounds in the world, with one `Max Detail Size` and one set of settings. To navigate with different detail sizes, or for differently sized pawns, add more Flying agents in `Project Settings->Navigation System->Supported Agents`. Each agent's radius or height needs to be different, or Unreal can't tell them apart (see [Troubleshooting](troubleshooting.md#a-ground-character-walks-flying-paths-or-a-flying-pawn-uses-recast)).

### Too much geometry in one chunk

A chunk can hold at most 4,194,304 of the smallest nodes. If a chunk needs more, the whole build stops and the previous navigation is kept. Increase `Max Detail Size` or use smaller chunks. See [Troubleshooting](troubleshooting.md#nodeindex).

### Turning off bCompileRecast {#compile-recast}

The plugin uses Unreal's Recast code to gather the level geometry, so it won't compile with `bCompileRecast = false`. If this is something you need, please open an issue on [GitHub](https://github.com/BlenderSleuth/FlyingNavSystemSupport/issues).

## Level streaming and World Partition {#streaming}

Flying navigation streams with levels and World Partition (see [Level Streaming](level-streaming.md)), with these limits:

- **Streaming levels need an identity transform.** A level itself can't be moved, rotated or scaled when it loads, because navigation is stored in world space.
- **Each chunk belongs to one level.** Bounds in two streaming levels can't cover the same chunk cell. The [grid snapping](blueprint-nodes.md#grid-snapping) nodes help line them up.
- **Paths can't go through unloaded space.** They stop at the edge of the loaded navigation.
- **World Partition streaming is experimental**, and so is its chunk size. It needs a fixed 3D runtime grid: 2D grids and the older Runtime Spatial Hash aren't supported.
- **Unreal's World Partition navigation builder deletes Flying chunk actors**, so run the Flying builder after it.
- **World origin rebasing isn't supported.** Flying navigation doesn't move when the origin shifts. Large World Coordinates cover most of what rebasing was used for.

## Octree drawing {#viewport-performance}

The octree drawing is designed to draw large octrees quickly, but there are two costs worth noting:

- **Changing the drawing is done on the game thread.** Each time the navigation is rebuilt, or a `Display` setting changes, the drawing is regathered, which can lag with a small `Max Detail Size`. Try display settings with a larger detail size first.
- **Every chunk is drawn, and streaming redraws all of them.** Chunks are drawn whether they're on screen or not, and each chunk that streams in or out redraws every loaded chunk. This is negligible on small maps, but can hitch on very large ones.

Drawing in a game is off by default, so these only matter in a game if you turn it on. See [Octree Visualization](octree-visualization.md).

## Platforms

Flying Navigation System supports Windows, Mac and Linux. Mobile platforms and consoles aren't officially tested or supported. In packaged builds, the octree can only be drawn if the plugin is built with `WITH_FLYING_OCTREE_RENDERING=1`, which is disabled by default.

If there's something you need that isn't here, [request a feature on GitHub](https://github.com/BlenderSleuth/FlyingNavSystemSupport/issues).
