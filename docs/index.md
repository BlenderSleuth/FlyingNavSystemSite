# Flying Navigation System

A plugin for Unreal Engine to enable complex flying AI behavior.

!!! info "Flying Navigation System 2.0"

    This is the documentation for 2.0. Using 1.x? See the [1.x documentation](https://blendersleuth.github.io/FlyingNavSystemSite/v1/). Upgrading a project? See [Upgrading from 1.x](upgrading.md).

[Download Now](https://www.fab.com/listings/343a9376-61f1-43ec-9bd3-6fe8370df064){ .md-button .md-button--primary
target="_blank"}

## What it does

The Flying Navigation System adds 3D pathfinding for flying AI. It builds a sparse voxel octree of your level in the
editor, the same way you'd build a navmesh. The octree can then be queried to find paths through the level in full 3D.

It works with Unreal's navigation system, so the AI tools you already use work for flying agents too. The `AI Move To`
node, behavior trees and the find path nodes are all supported, and pathfinding can be accessed from Blueprint or C++.

![A flying drone following the player over the Third Person template level, with its path drawn in red](images/quickstart/16-playing.png)

## New in 2.0

- **Level streaming.** Navigation is built in chunks on a grid fixed to the world, and loads and unloads with its level.
- **World Partition (experimental).** Chunks follow the World Partition 3D grid and stream using World Partition cells.
- **A new async pathfinding scheduler**, which requires no setup.
- **Octree drawing in packaged builds**, which you can turn on and off while the game runs.
- **Grid snapping** for Nav Mesh Bounds Volumes, so neighbouring streaming levels don't claim the same chunk.

See [What changed in 2.0](whats-changed.md) for everything else.

## Which version do I get? {#which-version-do-i-get}

Fab distributes the pre-built plugin version that corresponds to your engine version:

| Engine version | On Fab |
|----------------|--------|
| 5.7            | 1.x    | 
| 5.8            | 1.x    | 
| 5.9 and later  | 2.0    | 

You can still use 2.0 on 5.7 or 5.8, and 1.x on 5.9. The source for both 1.x and 2.0 compile on 5.7, 5.8 and 5.9 in a
C++ project - just change the engine version in the `.uplugin`.

You can either compile it yourself from the Fab distributed source, or verified buyers can get a prebuilt version
on [Discord](https://discord.gg/hcJVQKCzNQ). They all support Windows, Mac and Linux.

## Documentation

- [**Quick Start**](start.md): Easy example to hit the ground running
- [**Upgrading from 1.x**](upgrading.md): What to do before opening a 1.x project in 2.0
- [**What changed in 2.0**](whats-changed.md): Every change that might affect your project
- [**Usage**](usage.md): How it works, and what every setting does
- [**Blueprint Nodes**](blueprint-nodes.md): Every node, with examples
- [**C++ API**](cpp-api.md): Paths, query settings and custom queries from C++
- [**Async Pathfinding**](async-pathfinding.md): A Move To task that finds its path on another thread
- [**Level Streaming**](level-streaming.md): Navigation that streams with levels and World Partition
- [**Runtime Generation**](runtime-generation.md): Building navigation while the game runs
- [**Multiplayer**](multiplayer.md): Flying AI in multiplayer games and on dedicated servers
- [**Octree Visualization**](octree-visualization.md): Drawing the octree, in the editor and in game
- [**Troubleshooting**](troubleshooting.md): If you're stuck, try here
- [**Limitations**](limitations.md): What it doesn't do, and the workarounds

<!-- - [**Showcase**](showcase.md): Screenshots and a downloadable demo scene -->

- [**License & Credits**](license.md): Licensed under the standard Unreal Engine EULA

## Support

If you need more help, ask on the [Discord](https://discord.gg/hcJVQKCzNQ) or open an issue
on [GitHub](https://github.com/BlenderSleuth/FlyingNavSystemSupport/issues).
See [Reporting a bug](troubleshooting.md#reporting-a-bug) for what to include.
