# Upgrading from 1.x

2.0 is a big update, with two major changes: 

1. To make level streaming and World Partition support possible, navigation is now built in chunks on a fixed grid. 
1. A new scheduler runs async pathfinding for better thread safety and control. The custom `FlyingNavigationSystem` class that handled this before is gone - it was a hack anyway.

2.0 also contains a lot of cleanup and a fair few bug fixes.

For most projects, upgrading means rebuilding your navigation and resaving your levels, because new chunk adjacency data needs to be built. 

!!! warning "Updating the Engine config"
    
    If you ever set `NavigationSystemClassName` to `FlyingNavigationSystem` in your Engine config, read [Before you open any level](#before-you-open-any-level) first. Skipping it can delete the navigation actors from your levels. Setting `FlyingNavigationSystem` in World Settings is fine, as this will revert to the default `NavigationSystemV1`.

## Which version do I get?

Fab picks the version from your engine: 5.7 and 5.8 get 1.x, and 5.9 onwards gets 2.0. Clicking Update in the launcher will never move a project from 1.x to 2.0. The [table on the home page](index.md#which-version-do-i-get) shows where to get prebuilt binaries for each engine version.

<!-- 1.x compiles on 5.9, and the 1.x source with 5.9 support ships on Fab (in the 5.7 and 5.8 files) when 2.0
     releases (Ben, 2026-11-29). -->


!!! warning "Upgrading to Unreal Engine 5.9"

    Upgrading a project to 5.9 also means upgrading to 2.0, unless you compile 1.x for 5.9 yourself in a C++ project.

<!-- Sections still to write, from the approved outline. Sections 8 to 12 of the outline (async pathfinding, pathfinding
     results, query changes, generation changes, removed and moved) go on a separate "What changed in 2.0" page.
     The facts for these are in the plugin repo's git history: Docs/MIGRATION_2_0.md (AI-written; facts only). -->

## Before you open any level

<!-- The editor's "Open the migration steps" link lands here, so keep this heading's text. -->

You only need this section if your Engine config has this section category: 

```
[/Script/FlyingNavSystem.FlyingNavigationSystem]
```

To check, search your project's `Config` folder for `FlyingNavigationSystem`. If nothing comes up, you can skip this section. If the only match is a `NavigationSystemClassName` line, just do step 5.

!!! danger "Don't save any levels yet"

    `FlyingNavigationSystem` doesn't exist in 2.0, so Unreal ignores the agents saved in its section. Without its agent, each level's `FlyingNavigationData` actor is rejected when the level loads, and saving the level deletes the actor along with all of its settings.

While the section is there, the plugin logs a `LogFlyingNavSystem` error and the editor shows a notification at startup. Opening a level then logs:

```text
LogNavigation: Warning: NavData RegistrationFailed_AgentNotValid, NavData instance contains navmesh that doesn't support any of expected agent types (...)
LogNavigation: Warning: UNavigationSystemV1::ProcessRegistrationCandidates ... will be removed. This warning will disapear once the map is saved.
```

To fix it:

1. Close the editor.
2. Open `Config/DefaultEngine.ini`, and any other Engine ini that has the section (such as platform overrides), and find `[/Script/FlyingNavSystem.FlyingNavigationSystem]`.
3. Move every line in it to `[/Script/NavigationSystem.NavigationSystemV1]`, creating that section if it isn't there. These are usually the `+SupportedAgents=...` and `SupportedAgentsMask=...` lines.
    - If both sections set the same key, keep the old section's value, since that's the one 1.x was using.
    - `+SupportedAgents` lines from both sections add together, so remove any agent you don't want, such as an unused default Recast agent.
4. Delete the now-empty `[/Script/FlyingNavSystem.FlyingNavigationSystem]` header.
5. Under `[/Script/Engine.Engine]`, delete `NavigationSystemClassName=/Script/FlyingNavSystem.FlyingNavigationSystem`. Otherwise every startup logs a harmless `Failed to find object` warning.
6. Open the editor and check that `Project Settings->Navigation System->Agents` lists your flying agent before you open any levels.

### If a level was already saved without its navigation actor

Revert the level from source control, fix the config, and reopen it.

No source control? First, fix the config and reopen the level. As long as it has a Nav Mesh Bounds Volume, Unreal creates a new `FlyingNavigationData` actor for it. Second, its settings are back to their defaults, so set them up again and rebuild. Third, get source control 🫠.

## Do I need to do anything?


Find your project in the table. Smaller behaviour changes, such as to raycasts, smoothing and random points, are listed in [What changed in 2.0](whats-changed.md).

| If your 1.x project... | What to do |
|---|---|
| Has Flying navigation built with 1.x | **Required:** [rebuild and resave every level](#rebuild-and-resave-every-level) |
| Has a `[/Script/FlyingNavSystem.FlyingNavigationSystem]` section in an Engine ini | **Required:** follow [Before you open any level](#before-you-open-any-level) first |
| Has `NavigationSystemClassName=/Script/FlyingNavSystem.FlyingNavigationSystem` in an Engine ini | Delete the line ([step 5](#before-you-open-any-level)) |
| Selects `FlyingNavigationSystem` in a level's World Settings | Nothing, it's switched to `NavigationSystemV1` for you |
| Has Flying and Recast agents | Check [how pawns pick their navigation](#flying-and-recast-agents-in-one-project) |
| Logs `RegistrationFailed_AgentNotValid` after changing an agent's settings | Set up the replacement navigation data, then rebuild and save: see [changing agent settings](#changing-agent-settings) |
| Uses the async Blueprint nodes (`Find Path To Location Asynchronously`, `Find Path To Actor Asynchronously`) | Nothing, but read the [async pathfinding changes](whats-changed.md#async-pathfinding) |
| Uses `UFlyingNavigationSystem`, `FindPathAsyncMultiFrame`, `FAsyncPathQueryHandle`, `GetSVOData` or `GetSyncPathfindingGraph` in C++ | Update your code: see [C++ changes](whats-changed.md#c-changes) |
| Calls `Is Navigation Data Built` | Replace it with `Has Loaded Navigation Data` (the old node is deprecated) |
| Enables `Build On Begin Play` | Nothing, it moves to `Force Rebuild On Load` when the level loads. Resave the level, and rename `bBuildOnBeginPlay` to `bForceRebuildOnLoad` in any ini files |
| Used the drawing options on the navigation data | Some are removed: see [octree drawing](whats-changed.md#octree-drawing) |
| Used `Apply Level Transform On Begin Play` | It's removed: see [streaming levels at an offset](#streaming-levels-at-an-offset) |
| Uses world origin rebasing | **Not supported** in 2.0: see [world origin rebasing](whats-changed.md#world-origin-rebasing) |
| Needs agents to fly close to floors | Read about the [voxel grid](whats-changed.md#voxel-grid-and-clearance-near-surfaces) |

## Rebuild and resave every level

2.0 doesn't read navigation built with 1.x and throws it away when the level loads. Your `FlyingNavigationData` settings are kept, so it's only the built octree that's lost. Until you rebuild, flying agents won't find any paths.

When a level built with 1.x loads it logs:

```text
LogFlyingNavSystem: Warning: Skipping incompatible SVO data version 2 (supported 4); navigation must be rebuilt
```

The editor also shows a notification naming the level. It'll keep popping up each time you open a level built with 1.x until it is rebuilt and saved.

To rebuild a level, use `Build->Build Paths`, then save it. You can also click `Rebuild Navigation Data` on the `FlyingNavigationData` actor, but that needs `Update Navigation Automatically` turned on in Editor Preferences (as usual).

If a level streams in sublevels, load and show all of them before rebuilding, then save the persistent level and all modified sublevels. See [Level Streaming](level-streaming.md) for how navigation streaming works in 2.0.

## Streaming levels at an offset

`Apply Level Transform On Begin Play` is gone. 2.0 saves navigation in world space, so a streaming level that's moved, rotated or scaled can't use navigation saved with it.

If your streaming levels aren't actually moved, the setting wasn't doing anything and 2.0's level streaming covers them. Rebuild with the sublevels loaded and save them, as above.

If you load levels at a transform, for example rooms placed with `Load Level Instance`, there's no direct replacement in 2.0 so stay on 1.x for that project to maintain the existing behaviour or migrate to the new fixed grid streaming setup. 

## Flying and Recast agents in one project

Navigation data selection works the same as in 1.x. However, it has always been temperamental, so I thought it worth explaining explicitly. The algorithm changed slightly in Unreal Engine 5.8.

With more than one agent type, Unreal has to work out which navigation data each pawn uses. It does this in `UNavigationSystemV1::GetNavDataForProps`, from the `Movement Capabilities` on the pawn's movement component:

1. It first looks for an agent the same size as the pawn, within 5 cm on both radius and height.
2. If there isn't one, it picks the closest fit, preferring radius similarity over height similarity.

Both steps skip an agent whose navigation data class doesn't match the pawn's `Preferred Nav Data`, if it's set. The algorithm doesn't match against anything else on the pawn, so a ground character can end up on Flying navigation just because it's the right size. For example, with a Flying agent of radius 35 and a Recast agent of radius 42, a character with radius 35 will attempt to walk Flying paths.

To stop this, set `Preferred Nav Data` under `Nav Movement->Movement Capabilities` on each pawn's movement component (`Character Movement` for a Character):

- Ground pawns: `RecastNavMesh`
- Flying pawns: `FlyingNavigationData`

### Keep `Can Fly` the same on agents and pawns

<!-- Verified 2026-11-29 on UE 5.8.4 (FlyingNavSystemMCP, Lvl_FlyingWP, FNSTest.AgentMatch; Flying agent 35/144 with
     Can Fly on, Walker 42/192 with it off): a ground pawn of 35/144 got Flying and one of 35/180 got Recast; a flyer
     of 42/192 got Recast; Preferred Nav Data picked the right data in every case. -->

From 5.8, Unreal also skips agent types where the pawn's `Can Fly` doesn't match the agent type when performing the similarity filter in step 2. A ground pawn that's the same size as your Flying agent still matches it in step 1, so use `Preferred Nav Data` to differentiate agents in general. Just make sure `Can Fly` is the same on your Flying agent and on every flying pawn in 5.8, because unless they're exactly the agent type's size, they get the navigation data of your `Default Agent Name` instead.

!!! info
    `Can Fly` is only ever set by you in the editor. Unreal never enables it by itself, not even the Flying mode in `Character Movement`.

### Pawns with a movement component added in Blueprint

When an `AIController` possesses a pawn on spawn, the pawn doesn't have a size yet. If a movement component is added to a pawn in a Blueprint, such as a Blueprint Pawn with `FloatingPawnMovement`, the lack of size on spawn results in the log:

```text
LogNavigation: Warning: Looking for NavData using invalid FNavAgentProperties.
```

and the pawn using the smallest agent's navigation data, which might be Recast. Both can be fixed by setting `Preferred Nav Data` to `FlyingNavigationData`, because Unreal then matches the pawn by its navigation data class instead of its size.

### World Partition

With World Partition and both types of agents, always build Flying navigation after Recast. Unreal's navigation builder deletes every navigation chunk actor, Flying ones included, and still reports success. Running the Flying builder after Recast puts them back without touching Recast's. See [World Partition](level-streaming.md#world-partition) for the builder commands.

## Changing agent settings

If you change a Flying agent's settings in Project Settings, such as its radius, navigation built for the old settings no longer matches any agent. When its level loads, Unreal logs:

```text
LogNavigation: Warning: NavData RegistrationFailed_AgentNotValid, NavData instance contains navmesh that doesn't support any of expected agent types.
```

and throws that navigation away. In 1.x this crashed the game when it happened in a streamed level. 2.0 handles it safely, but the warning comes back every time until you clean up.

<!-- Verified 2026-11-29 on UE 5.8.4 (FlyingNavSystemMCP, a copy of Lvl_FlyingOrdinary without External Actors, agent
     radius changed 35 -> 50 in memory): opening the level logged both warnings and the actor was replaced at once by
     one with default settings (Max Detail Size 100 -> 256). Build Paths, save and reopen: no warning, one built actor. -->

To fix the warning and restore pathfinding, open each level with the old navigation. Unreal replaces the old `FlyingNavigationData` actor with a new one straight away, but the new one has reverted to the default settings. Set them up again, then rebuild and save the level.

With External Actors (one file per actor), Unreal Engine 5.7 and earlier can keep the old actor's file even after the actor is gone from the level. Epic tracks this as UE-229996 and reports it fixed in 5.8. If the warning keeps coming back, delete the old actor's file from the level's `__ExternalActors__` folder.

## Going back to 1.x

<!-- On 5.9, Fab has no 1.x, so going back there means compiling the 1.x source in a C++ project (see the comment
     under "Which version do I get?"). -->

If 2.0 doesn't work out for your project, you can go back:

1. Close the editor.
2. If you installed 2.0 in your project's `Plugins` folder, delete `Plugins/FlyingNavSystem`. Put a 1.x version back, available on UE 5.7 or 5.8 on Fab. 
3. Revert your levels and config from source control to their 1.x versions.

Don't open levels saved with 2.0 with 1.x enabled, because 1.x doesn't understand the new navigation format and will crash.

!!! Info
    If you need a copy of the latest 1.x built for UE 5.9, verified buyers can ask on [Discord](https://discord.gg/hcJVQKCzNQ) or you can compile it yourself from a 5.7 or 5.8 distribution. The source is compatible, just update or remove the `"EngineVersion":` line from the `.uplugin` file.

<!-- Verified 2026-11-29 on UE 5.8.4: a copy of Lvl_FlyingOrdinary in 2.0 with its FlyingNavigationData deleted and the
     level saved no longer contains the 2.0 custom version, and loads in 1.0.23 (Dev58, -game) with no errors, spawning
     its navigation at runtime. The unmodified 2.0 level crashed 1.0.23 with "Serial size mismatch" on
     FlyingNavigationData. Streamed chunks were not tested; UFlyingNavigationDataChunk::Serialize also writes the 2.0
     version, so chunk data would need removing too. -->

### If you can't revert a level

For a level that doesn't stream its navigation, you can remove the 2.0 navigation instead of reverting:

1. Before removing 2.0, open the level and delete its `FlyingNavigationData` actor.
2. Save the level.
3. Remove 2.0 from the project and put a 1.x version back as above. 
4. Open the level with 1.x. Unreal creates a new `FlyingNavigationData` actor, which has the default settings, so set them up again. Then rebuild and save.

Levels that stream navigation chunks with sublevels or World Partition keep 2.0 data in their chunks. You'll need to revert those instead.
