# Quick Start

## Before you start

In this tutorial we'll build a flying drone that follows the player around the Third Person template level. It uses Unreal Engine 5.9 and Flying Navigation System 2.0, but the steps are the same on 5.7 and 5.8.

<!-- Check against the Fab/launcher flow for 5.9 before release. -->

Install the plugin to your engine from your Fab library. Fab has 2.0 for Unreal Engine 5.9 and later. For 5.7 and 5.8, see [which version do I get?](index.md#which-version-do-i-get)

If you're upgrading a 1.x project, read [Upgrading from 1.x](upgrading.md) instead. This tutorial starts from a new project.

## Part 1: Set up the project

### Step 1: Create a project and enable the plugin

Create a new project from the `Third Person` template, with `Blueprint` selected. You don't need a variant.

Open `Edit->Plugins`, search for "Flying", and enable `Flying Navigation System`. Check that it says version 2.0.0, then restart the editor.

![The Plugins window with Flying Navigation System 2.0.0 enabled](images/quickstart/02-enable-plugin.png)

### Step 2: Add a Flying agent

Head over to Project Settings, then `Engine->Navigation System`. Under `Agents`, add two entries to `Supported Agents`:

1. `Walker`, for the player character. Set `Nav Data Class` to `RecastNavMesh`, `Agent Radius` to 42 and `Agent Height` to 192, to match the template character's capsule.
2. `FlyingAgent`, for the drone. Set `Nav Data Class` to `FlyingNavigationData`, `Agent Radius` to 50 and `Agent Height` to 100.

You can also change the `Color` of each agent to tell them apart in the debug drawing.

![Two supported agents: Walker using RecastNavMesh and FlyingAgent using FlyingNavigationData](images/quickstart/03-agents.png)

!!! warning "Default Agent Name"

    Also make sure to set the `Navigation->Default Agent Name` to a valid name or None. Pathfinding requests will sometimes fail if an invalid name is set.

!!! info "`Nav Data Class` vs `Preferred Nav Data`"

    `Nav Data Class` decides which navigation data actor Unreal creates for the agent. Setting it also sets the agent's `Preferred Nav Data` to match. If you only change `Preferred Nav Data`, Unreal still creates a Recast navmesh for that agent.

### Step 3: Keep the player character on Recast

Unreal picks a navigation agent for each pawn by comparing sizes, so it's good practice to tell each pawn which one it uses. Open `BP_ThirdPersonCharacter`, select the `Character Movement` component, and under `Nav Movement->Movement Capabilities` set `Preferred Nav Data` to `RecastNavMesh`.

![Preferred Nav Data set to RecastNavMesh on the character's movement component](images/quickstart/04-character-nav-props.png)

Compile and save. See [Flying and Recast agents in one project](upgrading.md#flying-and-recast-agents-in-one-project) for more on how pawns are matched to agent types.

## Part 2: Build the navigation

### Step 4: Add a Nav Mesh Bounds Volume

Open `Lvl_ThirdPerson` and place a `Nav Mesh Bounds Volume` from the Place Actors panel (it's under `Volumes`).

A `FlyingNavigationData-FlyingAgent` and a `RecastNavMesh-Walker` actor should appear in the Outliner.

![The Outliner showing both navigation data actors next to the bounds volume](images/quickstart/05-bounds-and-actors.png)

!!! warning "If you can't find it"

    You might need to save and reopen the level after placing the bounds volume for the navigation data actors to spawn. If the Flying one still doesn't appear, check that `FlyingAgent` is ticked under `World Settings->Navigation System Config->Supported Agents Mask` and under the volume's `Navigation->Supported Agents`.

### Step 5: Set up the bounds

Move and scale the volume to cover the level, with plenty of height for flying. For the template level, a location of (0, 0, 700) and a scale of (21, 21, 8) covers everything.

![The bounds volume scaled to fit the Third Person level](images/quickstart/06-bounds-sized.png)

!!! info "The chunk grid in V2"

    Flying navigation is built in cubic chunks on a world-space fixed grid. The size of each chunk is `Navigation Data Chunk Grid Size` in World Settings. Moving or resizing the bounds doesn't shift the voxels (as V1 would have), and only geometry inside the bounds blocks voxels. See [Level Streaming](level-streaming.md) for how chunks are saved with levels.

### Step 6: Build and view the octree

Click `Build->Build Paths` in the main toolbar. Press `P` in the level viewport to show navigation, and you should see the blocked voxels drawn around the level geometry:

![The blocked voxels drawn around the level](images/quickstart/07-octree-built.png)

If nothing shows, select the `FlyingNavigationData-FlyingAgent` actor and ensure that `Enable Drawing` is ticked.

`Max Detail Size` on the navigation actor sets the size of the smallest detail captured by the octree. It's 256 by default. Lower it if your drone needs to fly through narrower gaps, but the build gets slower and the octree uses more memory.

![Max Detail Size and Enable Drawing on the FlyingNavigationData actor](images/quickstart/08-max-detail-size.png)

!!! warning "Rebuild after editing the level"

    Changing the level geometry doesn't rebuild Flying navigation by itself, in the editor or at runtime. You'll need to run `Build Paths` again after you edit the level to update the octree.

## Part 3: Build a flying AI

### Step 7: Create the assets

This is a standard Unreal AI setup, with an AI Controller running a Behavior Tree. Our drone will follow the player wherever they go.

Create a folder for the drone (we'll use `FlyingAI`) and add:

- An `AIController` Blueprint called `AIC_Follower`.
- A Blackboard called `BB_Follower` (`Right Click->Artificial Intelligence`).
- A Behavior Tree called `BT_Follower` (`Right Click->Artificial Intelligence`).
- A `Pawn` Blueprint called `BP_FlyingFollower`.

![The four AI assets in the FlyingAI folder](images/quickstart/09-assets.png)

### Step 8: Make the pawn

Open `BP_FlyingFollower`. Add a `Sphere Collision` component, set its `Sphere Radius` to 50 and its collision preset to `Pawn`, then drag it onto `DefaultSceneRoot` to make it the root. This keeps the drone out of the floor and walls.

Add a few static meshes to the blueprint to make the drone look interesting, and untick `Collision->Can Ever Affect Navigation` on each one. Otherwise the drone blocks its own navigation the next time you build.

Then add a `FloatingPawnMovement` component.

![The drone's components: a Sphere Collision root with two meshes, and a FloatingPawnMovement](images/quickstart/10-pawn-components.png)

Select `FloatingPawnMovement`, and under `Nav Movement->Movement Capabilities` set `Preferred Nav Data` to `FlyingNavigationData`. This is how the drone gets its paths from Flying navigation instead of Recast.

![Preferred Nav Data set to FlyingNavigationData on the FloatingPawnMovement component](images/quickstart/11-pawn-nav-props.png)

Click `Class Defaults`. Set `Pawn->AI Controller Class` to `AIC_Follower`, and tick `Use Controller Rotation Pitch` and `Use Controller Rotation Yaw` so the drone turns to face along its path. Set `Auto Possess AI` to `Placed in World or Spawned`, so drones you spawn while playing get a controller too.

![AI Controller Class and the Use Controller Rotation options in Class Defaults](images/quickstart/11b-pawn-class-defaults.png)

Last, set `Camera->Base Eye Height` to 0.

![Base Eye Height set to 0 in Class Defaults](images/quickstart/11c-pawn-eye-height.png)

!!! info "Why Base Eye Height?"

    A pawn tells navigation its location with its centre minus `Base Eye Height`, which is 64 by default. For this drone that's below its centre, so when it's near the floor the drone registers as residing in blocked space and the search fails. With 0, the drone's centre is used as you'd expect.

Compile and save.

### Step 9: Set up the blackboard and controller

Open `BB_Follower` and add a new `Object` key called `TargetActor`. Set its `Base Class` to `Actor`.

![The TargetActor key with Base Class set to Actor](images/quickstart/12-blackboard.png)

In the Event Graph of `AIC_Follower` run the behavior tree and set the player as the target on `Event BeginPlay`:

1. Add `Run Behavior Tree` with `BTAsset` set to `BT_Follower`. This also sets up the blackboard from the tree's `Blackboard Asset`.
2. Add `Set Value as Object`. Connect its `Target` to `Get Blackboard` (with `Self` as the target), its `Object Value` to `Get Player Pawn`, and its `Key Name` set to `TargetActor`.

![The controller's Event Graph: Run Behavior Tree, then Set Value as Object with the player pawn](images/quickstart/13-controller-graph.png)

Compile and save.

### Step 10: Build the behavior tree

Open `BT_Follower` and set its `Blackboard Asset` to `BB_Follower` in the Details panel.

From `Root`, add a `Sequence` with two tasks:

1. `Wait`, with `Wait Time` set to 0.5, so the drone picks a new path twice a second.
2. `Move To`, with `Blackboard Key` set to `TargetActor` and `Acceptable Radius` set to 200, so it stops short of the player instead of flying into them.

![The behavior tree: Root, Sequence, Wait and Move To](images/quickstart/14-behavior-tree.png)

!!! info "The Move To node"

    That's right, Flying navigation uses the *same* Move To node as walking AI! The pawn's movement component decides which navigation data the node uses, which we set in step 8. The node searches for its path on the game thread, so for large levels look at the async path nodes too.

On the `Move To` node, untick `Allow Partial Path`.

![Move To with Allow Partial Path unticked and Acceptable Radius set to 200](images/quickstart/15-move-to-details.png)

!!! warning "Turn off Allow Partial Path"

    A partial path will only be found if both the Move To node and the navigation data's query settings allow it. With it disabled, an unreachable target fails quickly instead of searching the whole level. A target standing on the floor (like the player) is still fine, because the goal location is automatically moved to the free voxel above it.

### Step 11: Play

Drag `BP_FlyingFollower` into the level, a few metres above the floor, and press Play. Run around, and the drone should follow you over and around the level geometry.

![The drone following the player over the middle of the level, with its path drawn in red](images/quickstart/16-playing.png)

!!! info "Debug path drawing"

    To see the paths the drone finds, tick `Draw Debug Paths` on the `FlyingNavigationData-FlyingAgent` actor. This only works in the editor.

!!! success "Congratulations!"

    You've made your first flying AI!

## Part 4: Going further

### Step 12: Smooth the path

The path is made of straight lines between voxels. To turn it into a curve, select the `FlyingNavigationData-FlyingAgent` actor and tick `Smooth Path` under `Default Query Settings`. `Smooth Path Sample Length` sets the distance between the points on the curve.

![The same path with Smooth Path off and on](images/quickstart/17-smooth-before-after.png)

The curve still passes through every point of the original path. Where a section of curve would go into blocked space, that stretch stays straight.

### Step 13: Try the pathfinding algorithms

`Pathfinding Algorithm`, also under `Default Query Settings`, has three options:

- **A\***: the fastest, but paths are jagged because it follows voxel to voxel.
- **Theta\***: the slowest, and finds the shortest paths.
- **Lazy Theta\***: faster than Theta\*, with paths that are nearly as short. This is the default.

These settings apply to every query on the navigation data. To give a pawn its own settings, implement the [Flying Object Interface](usage.md#interface) on its AI Controller and return them from `Get Pathfinding Query Settings`.

## Where to next?

- [Usage](usage.md) covers every setting on the navigation data, and the Blueprint path nodes for finding paths without a behavior tree.
- [Level Streaming](level-streaming.md) explains how Flying navigation works with streaming levels and World Partition.
- If something isn't working, try [Troubleshooting](troubleshooting.md).
