# Runtime Generation

By default, Flying navigation is built in the editor and saved with the level. This page is for building it while the game runs instead, for procedural levels or for opening up a new area of the map.

## The three ways to build Flying navigation {#modes}

There are three ways to build and save Flying navigation, chosen with the `Runtime Generation` option in the `Runtime` category of the `FlyingNavigationData` actor:

1. **Built in the editor and saved with the level.** This is `Static`, the default. Use it whenever the level geometry doesn't change, and always with streaming levels.
2. **Built once when the level loads.** Set `Runtime Generation` to `Dynamic` and tick `Force Rebuild On Load`. This is for procedural levels, where the geometry isn't known until the game runs. See [Building when the level loads](#force-rebuild-on-load).
3. **Built on demand.** Set `Runtime Generation` to `Dynamic`, then rebuild from Blueprint or C++ when something changes, like a door opening. See [Rebuilding while the game runs](#rebuilding).

With `Dynamic`, none of the navigation is saved in streaming levels: it's all kept in the persistent level. See [Level Streaming](level-streaming.md#streaming-levels).

!!! info "Dynamic Modifiers Only"

    `Dynamic Modifiers Only` is the same as `Static` for Flying navigation, which doesn't use navigation modifiers.

## Building when the level loads {#force-rebuild-on-load}

To build the navigation when the level loads, set `Runtime Generation` to `Dynamic` and tick `Force Rebuild On Load`, both in the `Runtime` category.

Until the build finishes, path requests use the navigation saved with the level, if there is any, and fail if there isn't. Nothing is logged when a build finishes in a game, so to know when it's ready, bind `On Flying Nav Generation Finished` on the navigation data, or check [Has Loaded Navigation Data](blueprint-nodes.md#data-built) before asking for paths.

`Force Rebuild On Load` also makes the editor rebuild the navigation when it opens the level, if `Update Navigation Automatically` is on.

!!! info "Build On Begin Play"

    `Force Rebuild On Load` replaces 1.x's `Build On Begin Play`. Levels and ini files that use the old setting still work, because it's moved across when the level loads. Resave the level, and rename `bBuildOnBeginPlay` to `bForceRebuildOnLoad` in your ini files.

## Rebuilding while the game runs {#rebuilding}

With `Runtime Generation` set to `Dynamic`, rebuild the navigation whenever the level changes in a way that matters to your AI. Get the navigation data with [Get Flying Navigation Data](blueprint-nodes.md#get-navdata), then call one of the [rebuild nodes](blueprint-nodes.md#rebuild-navdata) on it:

- Rebuild Flying Navigation waits until the build is done, so you can carry on from its `Completed` pin.
- Rebuild Navigation Data returns straight away.
- Rebuild All Flying Navigation rebuilds every Flying navigation data in the world.

For example, when a door opens, wait until it has finished moving then rebuild so your agent can fly through the doorway:

![A DoorFinishedOpening event that gets the drone's Flying navigation data, calls Rebuild Flying Navigation, and prints a message when it's completed](images/runtime-generation/door-rebuild.png)

While it rebuilds:

- **The old navigation stays in use until the new one is finished**. It's then replaced all at once. A build that's stopped or fails keeps the old navigation (see [Troubleshooting](troubleshooting.md#nodeindex)).
- The navigation is built on worker threads, but joining the chunks together at the end happens on the game thread. This can take a moment with very large levels.
- Paths that are being followed are queried again once the new navigation is loaded (the same as with Recast).

Rebuilding at runtime doesn't work for World Partition navigation that streams (`World Partitioned` enabled), which can only be built in the editor. See [World Partition](level-streaming.md#world-partition).

## Moving objects {#moving-objects}

Moving, spawning or destroying geometry never rebuilds Flying navigation by itself, in the editor or while the game runs. Constantly moving objects, like moving platforms, can't be taken into account at all. Recast has the same limitation.

Instead, place a Blocking Volume over everywhere a moving object can go, and build the navigation with it in place. Your AI agent will avoid the whole volume.

## Performance

Every rebuild covers all the navigation, so it takes longer with larger bounds and a smaller `Max Detail Size`.

!!! danger "Warning: Dynamic Rebuilding"

    Using a small detail size and a detailed level can cause a performance hit when rebuilding. Use with caution (and profiling).

To keep rebuilds quick:

- Turn off `Allow Drawing In Game World`, because the drawing is rebuilt on the game thread too and you probably don't need it.
- Use `Multithreaded`, and set `Max Threads` to leave room for the rest of your game. See [Generation](usage.md#generation).
- Keep the bounds tight around the space your flying agents need.
