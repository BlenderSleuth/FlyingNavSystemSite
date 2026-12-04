# Troubleshooting

Find the problem you're having below. If you're upgrading a 1.x project, [Upgrading from 1.x](upgrading.md) covers the upgrade problems in more detail. For things the plugin doesn't support, like nav areas or crowds, see [Limitations](limitations.md).

## My AI isn't moving {#actor-not-moving}

There are quite a few things that can stop an AI from moving. These are the most common, in rough order of likelihood:

1. **There's no Flying navigation data in the level.** A `FlyingNavigationData` actor should appear when you add a Nav Mesh Bounds Volume. See [the actor doesn't appear](#not-spawning).
2. **The navigation isn't built, or isn't loaded yet.** Build it with `Build->Build Paths`. With level streaming or World Partition, the navigation for an area only exists once its level has loaded, which you can check with [Has Loaded Navigation Data](blueprint-nodes.md#data-built).
3. **`Default Agent Name` isn't a valid agent.** Set it to one of your agents or None in `Project Settings->Navigation System`. Path requests can fail if it specifies an agent that doesn't exist.
4. **The pawn is using the wrong navigation data.** Set `Preferred Nav Data` to `FlyingNavigationData` on its movement component, as in the [Quick Start](start.md#step-8-make-the-pawn). See [Flying and Recast agents in one project](upgrading.md#flying-and-recast-agents-in-one-project) for why.
5. **Nothing called the AI to move.** `AI Move To` and the `Move To` task find a path and follow it, but a path from the Find Path nodes needs a [Request Move](blueprint-nodes.md#request-move) node.
6. **The AI Controller has a crowd following component**, like `DetourCrowdAIController`. Crowds need Recast, so use a plain `AIController`.
7. **The goal is inside geometry.** If the goal can't be moved to free space next to it, the path fails instead of heading towards it, because `Require Navigable End Location` is on by default. This is new in 2.0: see [Partial paths](whats-changed.md#partial-paths).
8. **The goal is in unloaded space.** Move To checks its goal against the navigation before searching, which fails where no navigation is loaded. Turn off `Project Goal Location` on the `Move To` task. See [Paths towards unloaded space](whats-changed.md#paths-towards-unloaded-space).

To find out which, call [Get Pathfinding Result](blueprint-nodes.md#getpathfindingresult) on the path and print the result. Also check the log for `LogFlyingNavSystem` and `LogNavigation` warnings.

## Setup and agents

### The FlyingNavigationData actor doesn't appear in the level {#not-spawning}

A `FlyingNavigationData` actor should appear in the level for each Flying agent. If it doesn't, check that:

1. There's an agent in `Project Settings->Navigation System->Supported Agents` with `Nav Data Class` set to `FlyingNavigationData`.
2. The agent is ticked in `Supported Agents Mask`, both in `World Settings->Navigation System Config` and on the Nav Mesh Bounds Volume under `Navigation->Supported Agents`.
3. There's a Nav Mesh Bounds Volume in the level.
4. You've saved and reopened the level since changing the agents.

If you've upgraded from 1.x, check your agents aren't still in the old `FlyingNavigationSystem` config section. See [Before you open any level](upgrading.md#before-you-open-any-level).

### A ground character walks Flying paths, or a flying pawn uses Recast

Unreal picks the navigation data for a pawn by comparing its size with each agent's, unless the pawn says which one it wants. If a ground character and a Flying agent are the same size, the character can end up querying Flying navigation, or the other way round.

To fix it, set `Preferred Nav Data` under `Nav Movement->Movement Capabilities` on every pawn's movement component: `RecastNavMesh` for walking pawns, and `FlyingNavigationData` for flying ones. See [Flying and Recast agents in one project](upgrading.md#flying-and-recast-agents-in-one-project) for the details.

!!! warning "Two Flying agents of the same size"

    Unreal can only tell two agents with the same `Nav Data Class` apart by their size. If their `Agent Radius` and `Agent Height` are both within 5 units of each other, only one of them is used. Make sure each Flying agent's radius or height is different.

### `Looking for NavData using invalid FNavAgentProperties`

This warning is logged when a pawn's movement component doesn't know its size yet, which happens with a movement component added in Blueprint, like `FloatingPawnMovement`. Unreal can't match the pawn to an agent by size, so it might use the wrong navigation data.

Set `Preferred Nav Data` on the movement component, as in [step 8 of the Quick Start](start.md#step-8-make-the-pawn).

### Get Flying Navigation Data returns None {#getnavdata}

The pawn is matched to other navigation data, like a Recast navmesh. Set `Preferred Nav Data` to `FlyingNavigationData` on its movement component, as above.

## Errors after upgrading from 1.x

These are covered on the [Upgrading from 1.x](upgrading.md) page, so here's where to look for each one.

### "Navigation agents saved for FlyingNavigationSystem are ignored"

This notification, and an error in the log saying `Engine config still has a [/Script/FlyingNavSystem.FlyingNavigationSystem] section`, mean your agents are still in the 1.x config section. Move them before you save any level, or its `FlyingNavigationData` actor will be deleted. See [Before you open any level](upgrading.md#before-you-open-any-level).

### `Failed to find object 'Class /Script/FlyingNavSystem.FlyingNavigationSystem'`

Your config still sets `NavigationSystemClassName` to the 1.x `FlyingNavigationSystem` class, which no longer exists. It's not a problem as such, but delete the line to get rid of the warning. See step 5 of [Before you open any level](upgrading.md#before-you-open-any-level)

### `RegistrationFailed_AgentNotValid`

The level has a `FlyingNavigationData` actor that doesn't match any of your agents. This happens after upgrading with the agents in the old config section, or after changing an agent's settings. See [Changing agent settings](upgrading.md#changing-agent-settings).

### "Flying Navigation System 2.0 discarded the 1.x Flying navigation"

2.0 throws out any navigation built with 1.x, because it needs to generate new data for chunk streaming. Rebuild and resave every level that was built with 1.x. See [Rebuild and resave every level](upgrading.md#rebuild-and-resave-every-level).

## Building navigation

### A mesh blocks navigation when it shouldn't, or doesn't when it should {#blocking-mesh}

For a mesh to block Flying navigation, it requires all three of these:

1. `Collision->Can Ever Affect Navigation` enabled on the component.
2. `Physics->Simulate Physics` disabled.
3. `Navigation->Is Dynamic Obstacle` disabled on the Static Mesh *asset*.

Changing any of these makes the mesh stop blocking. In most cases, untick `Can Ever Affect Navigation` on the component in the level. `Is Dynamic Obstacle` changes every use of that mesh, so it's useful for meshes that should never block. You might need to reopen the level before rebuilding for the change to take effect.

Also, for consistency geometry that only touches a voxel still blocks it. See [Voxels, clearance and the grid](usage.md#clearance).

### My AI can't fly close to the floor

A floor that lies exactly on a voxel boundary, like one at z = 0, blocks the voxels on both sides of it. Free space starts a full voxel above the floor, so agents can't get closer than that.

Lower `Max Detail Size` to make the voxels smaller, or move the floor off the voxel boundary. See [Voxels, clearance and the grid](usage.md#clearance).

### Navigation didn't change after I edited the level

Changing the level geometry never rebuilds Flying navigation by itself, in the editor (even with `Update Navigation Automatically` on) or while the game runs. Rebuild it with `Build->Build Paths`. To rebuild while the game runs, set `Runtime Generation` to `Dynamic` and use the [rebuild nodes](blueprint-nodes.md#rebuild-navdata).

### "Too much geometry at this detail size" {#nodeindex}

The build stopped with an error like this:

```text
The Flying navigation chunk centered at (...) has too much geometry at this detail size: its leaf layer would need more than 4194304 nodes. Increase MaxDetailSize or use smaller navigation chunks.
```

A chunk would need more voxels than the octree can store. The whole rebuild is thrown away and the previous navigation is kept, including any chunks that would have fit.

Increase `Max Detail Size`, or make the chunks smaller: lower `Navigation Data Chunk Grid Size` in World Settings, or with World Partition, use a smaller runtime grid cell size. In 1.x, this was a crash with `Assertion failed: InNodeIndex < (1 << 22)`.

### Sphere collision pokes out of the voxels {#sphere}

Sphere collision is turned into a low-detail triangle mesh before it's rasterised, so parts of the sphere can poke out of the blocked voxels. Ticking [Use Agent Radius](usage.md#use-agent-radius) under the advanced `Generation` settings expands the geometry and covers the gaps.

## Level streaming and World Partition

See [Level Streaming](level-streaming.md) for the full rules. These are the problems you're most likely to see.

### A streaming level's navigation doesn't load

The log says `Flying navigation streaming level ... must have an identity transform for world-space storage`. Flying navigation is stored in world space, so a streaming level can't be moved, rotated or scaled when it loads. See [Streaming levels at an offset](upgrading.md#streaming-levels-at-an-offset).

### "Ignoring Flying navigation chunk ... it was built on a different grid"

A level's saved navigation was built with a different chunk size or grid from the navigation that's loaded, usually after changing `Navigation Data Chunk Grid Size`, or after rebuilding without saving every level. Rebuild with all the streaming levels loaded and visible, then save the persistent level and every changed sublevel.

### Rebuilding asks about hidden streaming levels

Hidden streaming levels are left out of the build and lose their saved navigation, as with Build Paths for Recast. Show them first to include them. To keep a level's navigation as it is, unload it instead of hiding it.

### "Flying navigation chunks are missing"

This notification appears when you open a World Partition map whose Flying navigation was built but has no chunk actors. Usually Unreal's own World Partition navigation builder deleted them: it deletes every navigation chunk actor, Flying ones included. Run the Flying builder after Unreal's builder. See [World Partition](level-streaming.md#world-partition).

### "Runtime grid ... must be a fixed 3D grid"

Flying navigation only streams with World Partition when the runtime hash's default grid is a fixed 3D grid, such as a 3D LHGrid in a Runtime Hash Set. 2D grids and the Runtime Spatial Hash stream in columns, so the builder stops with an error. See [World Partition](level-streaming.md#world-partition).

### Paths stop short at unloaded space

A path can't go into a chunk that isn't loaded. If partial paths are allowed, the path stops at the edge of the loaded navigation, and it's found again when more loads. If they aren't, the path fails. See [Paths towards unloaded space](whats-changed.md#paths-towards-unloaded-space).

### "World origin rebasing is not supported"

Flying navigation doesn't move when the world origin shifts, so after a shift every query is off by the shift. Turn off `Enable World Origin Rebasing` in World Settings. Large World Coordinates cover most of what rebasing was used for. See [World origin rebasing](whats-changed.md#world-origin-rebasing).

## Multiplayer

### `NavSys == nullptr` on clients

Navigation only exists on the server, unless `Allow Client Side Navigation` is on in `Project Settings->Navigation System`. Run AI pathfinding on the server, check `Has Authority` before moving an AI, and replicate the pawn's movement. See [Multiplayer](multiplayer.md).

## C++

### Missing include files or unresolved externals {#linking-error}

If you use the plugin's C++ API, your module needs to depend on `FlyingNavSystem`, and on `NavigationSystem` if you use Unreal's navigation types too. In your project's `.Build.cs` file:

```csharp
PublicDependencyModuleNames.AddRange(new string[] { "Core", "CoreUObject", "Engine", "InputCore", "NavigationSystem", "FlyingNavSystem" });
```

### A warning that per-agent query settings are ignored

The first call to `UNavigationSystemV1::FindPathAsync` with Flying navigation logs `A Flying Navigation path query ran off the game thread`. That route ignores the Flying Object Interface and uses the navigation data's `Default Query Settings`. Use `UFlyingNavFunctionLibrary::FindPathAsync` instead. See [Async queries](whats-changed.md#async-queries).

## Reporting a bug

If you're still stuck, open an issue on [GitHub](https://github.com/BlenderSleuth/FlyingNavSystemSupport/issues) or have a chat on the [Discord](https://discord.gg/hcJVQKCzNQ). It helps to include:

- your engine version, and whether it happens in the editor, in PIE or in a packaged build;
- steps to reproduce it, ideally on a small map;
- the log from `Saved/Logs`, especially any `LogFlyingNavSystem` or `LogNavigation` warnings;
- whether the level uses level streaming or World Partition;
- for a crash, the crash report folder in `Saved/Crashes`.
