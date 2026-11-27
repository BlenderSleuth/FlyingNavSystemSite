# Flying Navigation System 2.0 beta: tester notes

Thanks for testing 2.0. It is a breaking upgrade from 1.x, so please read **Before you install** first.

The beta runs from Monday 16 November to Friday 4 December. 2.0 goes on Fab for Unreal Engine 5.9 when 5.9 is
released; 5.7 and 5.8 keep 1.x on Fab, and verified buyers can get 2.0 packages for 5.7 and 5.8 on Discord.

## Before you install

- **Test on a copy of your project, or one under source control.** If 2.0 is opened with a 1.x config and a level is
  saved, Unreal permanently deletes that level's `FlyingNavigationData` actor and its settings. The
  migration guide (**Before you open any level**) explains how to avoid it; the editor also warns
  you while the old config is present.
- **1.x navigation data is discarded on load.** Every level needs its Flying navigation rebuilt and resaved.
- **Supported:** Unreal Engine 5.7 and 5.8, Windows (Win64). Mac and Linux are not built or tested for the beta.

## Install

The guides are in the plugin's `Docs` folder once installed.

The beta is for verified buyers. Download the package from [OWNER: Discord channel] on Discord.

1. Close the editor.
2. Unzip the package for your engine version (5.7 or 5.8) into your project's `Plugins` folder, so you have
   `<YourProject>/Plugins/FlyingNavSystem/FlyingNavSystem.uplugin`.
3. If 1.x is also installed to the engine from Fab, keep it: it is still used by your other projects. Open the project
   and check **Edit > Plugins > Flying Navigation System** shows version **2.0.0**.
   [OWNER: confirm that the project copy takes precedence over the engine copy, before sending.]
4. Follow the migration guide, `Plugins/FlyingNavSystem/Docs/MIGRATION_2_0.md`, before opening or saving levels.

To go back to 1.x, delete `Plugins/FlyingNavSystem` from the project and revert your levels and config from source
control. Don't open levels saved with 2.0 in 1.x. If you need a fresh copy of the latest 1.x, ask in [OWNER: Discord channel].

## What to test

Your own projects matter most. These areas changed the most:

- **Migrating a 1.x project:** the config move, rebuilding, and anything the guide got wrong or left out.
- **Async pathfinding:** AI MoveTo, Behavior Tree MoveTo, EQS, and the async Blueprint nodes
  (migration guide: **Async pathfinding behavior changes**).
- **Level streaming and World Partition:** navigation chunks streaming with their levels, and the World Partition
  builder (`Docs/LEVEL_STREAMING.md`).
- **Packaged builds**, including octree drawing in a packaged build
  (`Docs/OCTREE_VISUALIZATION.md`).
- **Large worlds:** build time, memory, and query times. Numbers from real projects help.

## Known limitations

- **Recast's World Partition builder deletes Flying chunk actors.** Build Flying navigation after Recast. Opening a map
  whose Flying chunks are missing logs a warning and shows a notification.
- **Geometry changes don't rebuild Flying navigation**, in the editor (even with Update Navigation Automatically on) or
  at runtime. Rebuild after editing geometry: Build Paths, or Rebuild Navigation Data on the actor.
- **Nav areas and query filters are ignored**, and `CalcPathCost` returns the path length.
- **No async Behavior Tree or `AIMoveTo` path.**
- **World Partition streaming and the chunk side length are experimental.**
- **Too much geometry in one chunk:** if a chunk would need more than about 4 million leaf nodes, the build stops with
  a "too much geometry at this detail size" error and keeps the previous navigation, including chunks that would have
  fit. Increase Max Detail Size or use smaller chunks.
- **Builds at runtime finish silently:** with Force Rebuild On Load, nothing is logged when the build completes. Bind
  **On Flying Nav Generation Finished** on the navigation data to know when it is ready.
- **Octree drawing cost:** with drawing on, each chunk streaming in or out redraws every resident chunk, and every
  chunk is drawn whether on screen or not. Negligible on small maps; may hitch on very large ones.
- **World origin rebasing is not supported.**

## Reporting problems

[OWNER: where, e.g. the beta Discord channel or https://github.com/BlenderSleuth/FlyingNavSystemSupport/issues.]

Please include:

- engine version (5.7 or 5.8) and whether it happens in the editor, PIE, or a packaged build;
- steps to reproduce, ideally on a small map;
- the log (`<YourProject>/Saved/Logs`), and any `LogFlyingNavSystem` or `LogNavigation` warnings;
- whether the level uses level streaming or World Partition;
- for crashes, the crash report folder (`Saved/Crashes`).
