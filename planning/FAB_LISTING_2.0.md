# Fab listing and beta announcement for 2.0

## Description

A navigation system for flying AI agents, with full 3D pathfinding. Use it to build flying AI that can navigate under bridges, around cities and through epic space battles. It's capable of pathfinding in large worlds, as processing time is concentrated in detailed areas.

In 2.0, navigation is built in chunks on a grid fixed to the world, so it streams in and out with your levels, and with World Partition (experimental). With multithreaded building and asynchronous pathfinding, your flying AI needn't break the frame budget. The deep integration into the existing navigation system means AI Move To, the behavior tree Move To task and EQS all work with it, so you'll be up and running in no time.

Features:

- Full 3D pathfinding on a sparse voxel octree, with A*, Theta* and Lazy Theta*
- Level streaming and World Partition (experimental) support
- Async pathfinding nodes, which search on other threads
- Navigation built in the editor, or rebuilt at runtime
- Path smoothing
- Per-agent pathfinding settings
- Works in multiplayer, including client-side navigation
- Octree visualisation in the editor, and optionally in packaged builds
- Full source code

The Flying Navigation System does not interfere with Unreal's default Recast navmesh, which can be used at the same time.

If you own 1.x, 2.0 is a free update. Fab gives you 2.0 for Unreal Engine 5.9 onwards, and 1.x for 5.7 and 5.8. Before upgrading a project, read Upgrading from 1.x in the documentation: navigation built with 1.x needs to be rebuilt.

Documentation: https://blendersleuth.github.io/FlyingNavSystemSite/

## Changelog

### 2.0.0

Navigation built with 1.x isn't compatible with 2.0, so rebuild and resave your levels after upgrading. See Upgrading from 1.x in the documentation.

New:

- Navigation is built in chunks on a grid fixed to the world, and streams with levels
- World Partition support (experimental), with a builder commandlet
- Paths to a goal in unloaded space go as far as the loaded navigation, and are recalculated when more loads
- A new async pathfinding scheduler, which needs no setup. Added `Max Concurrent Pathfinding Queries` and `Deliver Pathfinding Results While Paused`
- A new, much more memory efficient octree renderer, which can also draw in packaged builds (opt-in)
- Grid snapping for Nav Mesh Bounds Volumes
- `Has Loaded Navigation Data` and `Get Loaded Navigation Chunk Count` nodes

Changed:

- The `FlyingNavigationSystem` class is removed. Use the default `NavigationSystemV1`
- `Force Rebuild On Load` replaces `Build On Begin Play`
- `Is Navigation Data Built` is deprecated. Use `Has Loaded Navigation Data`
- Disabling `Allow Partial Path` on a Move To is now respected
- Goals inside geometry respect `Require Navigable End Location`, as with Recast
- The Blueprint nodes have moved to the `Flying Navigation` category in the node menu
- `Get Pathfinding Query Settings` now runs on the game thread for async queries

Fixed:

- Smoothed paths could cut through geometry near corners
- Raycasts treated space outside the navigation as clear
- Point projection preferred space that wasn't connected
- `Get Random Point` favoured large nodes, and could return a point inside geometry
- A chunk with too much geometry crashed the build. It now stops with an error and keeps the previous navigation
- Changing an agent's settings could crash a streamed level
- Pawns could get stuck at the start of a path when their eye height was raised

Removed:

- `Apply Level Transform On Begin Play`
- World origin rebasing support
- The `Draw Neighbour Connections`, `Draw Simplified Connections`, `Node Centre Radius` and `Colour By Connected` drawing options

The full list, including C++ changes, is on the What changed in 2.0 page.

## FAQ

**I own 1.x. Do I have to pay for 2.0?**
No, 2.0 is a free update. Fab gives you 2.0 for Unreal Engine 5.9 onwards, and 1.x for 5.7 and 5.8.

**Will updating break my project?**
Navigation built with 1.x has to be rebuilt in 2.0, and a few settings and C++ functions have changed. Upgrading from 1.x in the documentation lists what to do for your project. Back up your project, or commit it to source control, before upgrading.

**Can I keep using 1.x?**
Yes. Updating in the launcher never moves a project from 1.x to 2.0, and 1.x stays available for 5.7 and 5.8.

**Do I need C++?**
No. Everything can be set up in the editor and Blueprint, and the Quick Start in the documentation doesn't use any C++. There's a C++ API if you want it.

**Does it work with level streaming and World Partition?**
Yes. Navigation streams in and out with its level. World Partition support is experimental, and needs a 3D runtime grid.

**Does it work with behavior trees and AI Move To?**
Yes. AI Move To, Move To Location or Actor, the behavior tree Move To task and EQS all work with it. They search on the game thread, so for long searches use the async path nodes.

**Can my AI avoid moving objects?**
Not automatically. Navigation isn't rebuilt when geometry moves, but you can rebuild it at runtime when something changes.

**Does it work in multiplayer?**
Yes. The server finds the paths, and clients can have their own navigation with `Allow Client Side Navigation`.

**Which platforms are supported?**
Windows, Mac and Linux. Mobile and consoles aren't officially tested or supported.

**Where do I get help?**
Check the Troubleshooting page in the documentation first. You can also ask on Discord (https://discord.gg/hcJVQKCzNQ), or report a bug on GitHub (https://github.com/BlenderSleuth/FlyingNavSystemSupport/issues).

## Discord beta announcement

**Flying Navigation System 2.0 beta**

Hi everyone,

The beta for Flying Navigation System 2.0 is ready, and the 2.0 documentation is now live: https://blendersleuth.github.io/FlyingNavSystemSite/

2.0 is a large update. The main changes are:
- Navigation data is split into chunks, so it works with level streaming and World Partition
- Async pathfinding, so long searches don't hold up the game thread
- Better support for generating navigation at runtime, and for multiplayer

The full list is on the What changed in 2.0 page, and if you're coming from 1.x, the Upgrading page walks through what you need to change.

2.0 will be a free update for everyone who owns 1.x, and the beta is open to anyone who has bought the plugin. To join, DM me your Fab order number (or a screenshot of the plugin in your Fab library, with any payment details hidden), and I'll give you the Beta Tester role. That unlocks the beta channel, where the builds are.

The beta builds are for Unreal Engine [versions]. Please back up your project before upgrading: navigation built with 1.x isn't compatible with 2.0, so you'll need to rebuild it and resave your levels.

If you find a bug, post it in [bug report channel] with your engine version, what you expected, and what happened. A small project that reproduces it helps a lot.

I'm hoping to release 2.0 on Fab in [timeframe]. Thanks for testing it.

Ben
