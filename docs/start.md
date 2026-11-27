# Quick Start

<!-- Skeleton from QUICKSTART_PLAN.md. HTML comments don't render: they hold the notes for each section and the
     planned screenshots (put them in images/quickstart/). The V1 copy is in git history and in V1/start.html. -->

## Before you start

<!-- Supported engine versions and platforms.
     Install from Fab: Library > Install to Engine.
     1.x users: link to the upgrade page (not written yet), because this tutorial assumes a fresh project. -->

## Part 1: Set up the project

### Step 1: Create a project and enable the plugin

<!-- Third Person template, Blueprint. Edit > Plugins > search "Flying" > enable > restart.
     📷 01-new-project.png: the project browser with Third Person selected.
     📷 02-enable-plugin.png: the Plugins window showing version 2.0.0. -->

### Step 2: Add a Flying agent

<!-- Project Settings > Navigation System > Agents > Supported Agents.
     Agent 0: Recast, for the character. Agent 1: FlyingAgent, with Preferred Nav Data = FlyingNavigationData.
     📷 03-agents.png: both agents expanded, Preferred Nav Data visible. -->

!!! warning "Default Agent Name"

    <!-- Keep the V1 warning: set Navigation > Default Agent Name to a valid name or None. -->

!!! info "`Nav Data Class` vs `Preferred Nav Data`"

    <!-- Keep the V1 callout if it still holds in 5.8. -->

### Step 3: Keep the player character on Recast

<!-- Without this, Unreal picks the agent by size and the character can walk Flying paths.
     Preferred Nav Data = RecastNavMesh on Character Movement > Nav Movement > Nav Agent Props (works on every engine version).
     📷 04-character-nav-props.png -->

!!! info "Unreal Engine 5.8 and later: Can Fly"

    <!-- The alternative: Can Fly on the Flying agent and on flying pawns. Link to the Agents guide once it exists. -->

## Part 2: Build the navigation

### Step 4: Add a Nav Mesh Bounds Volume

<!-- Place it from the Place Actors panel. FlyingNavigationData-FlyingAgent and RecastNavMesh actors appear.
     📷 05-bounds-and-actors.png: the Outliner showing both navigation data actors. -->

!!! warning "If you can't find it"

    <!-- Keep the V1 callout: reload the level; check the Supported Agents masks. -->

### Step 5: Size the bounds

<!-- Scale the volume to cover the level, with height for flying.
     📷 06-bounds-sized.png -->

!!! info "The chunk grid"

    <!-- Replaces the V1 "one cube centred on the bounds" callout. Navigation is built in cubes on a grid fixed to the
         world origin, sized by World Settings > Navigation Data Chunk Grid Size. Moving or resizing the bounds doesn't
         shift the voxels. Only geometry inside the bounds counts. Link to level streaming. -->

### Step 6: Build and view the octree

<!-- Build > Build Paths, or Rebuild Navigation Data on the FlyingNavigationData actor. P toggles the drawing.
     Max Detail Size: smaller means more detail and a slower build; state the default.
     📷 07-octree-built.png
     📷 08-max-detail-size.png -->

!!! warning "Rebuild after editing the level"

    <!-- Geometry changes don't rebuild Flying navigation automatically, in the editor or at runtime. -->

### Step 7: Stop the player blocking navigation

<!-- Check first whether the Third Person character blocks Flying voxels; drop this step if it doesn't.
     If it does: turn off Can Ever Affect Navigation, then rebuild. -->

## Part 3: Build a flying AI

### Step 8: Create the assets

<!-- AIC_Follower (AIController), BB_Follower (Blackboard), BT_Follower (Behavior Tree), BP_FlyingFollower (Pawn).
     📷 09-assets.png -->

### Step 9: Make the pawn

<!-- Static meshes with Can Ever Affect Navigation off. Add FloatingPawnMovement.
     Nav Movement > Nav Agent Props > Preferred Nav Data = FlyingNavigationData.
     AI Controller Class = AIC_Follower; Auto Possess AI; Use Controller Rotation options.
     📷 10-pawn-components.png
     📷 11-pawn-nav-props.png -->

!!! info "Why Preferred Nav Data matters here"

    <!-- A movement component added in Blueprint has no agent size when the controller possesses the pawn, which logs
         "Looking for NavData using invalid FNavAgentProperties". Preferred Nav Data fixes it. -->

### Step 10: Set up the blackboard and controller

<!-- TargetActor key (Object, base class Actor).
     Begin Play: Use Blackboard, set TargetActor to the player pawn, Run Behavior Tree.
     Copy-pasteable Blueprint text, regenerated in 5.8.
     📷 12-blackboard.png
     📷 13-controller-graph.png -->

### Step 11: Build the behavior tree

<!-- Set the Blackboard Asset. Sequence > Wait > Move To (TargetActor).
     📷 14-behavior-tree.png
     📷 15-move-to-details.png -->

!!! info "The Move To node"

    <!-- Keep the V1 point: it's the same Move To node walking AI uses. -->

!!! warning "Turn off Allow Partial Path"

    <!-- 2.0 rules: the query's flag overrides the navigation data's setting; a goal inside geometry fails instead of
         returning a partial path. A goal on the floor is moved to the free voxel above it, so following the player works. -->

### Step 12: Play

<!-- Place the pawn and press Play.
     📷 16-playing.png (or a GIF): the drone chasing the character, with a debug path. -->

!!! info "Debug path drawing"

    <!-- Draw Debug Paths on the navigation data (editor only). -->

!!! success "Congratulations!"

    <!-- Your flying AI is following you. -->

## Part 4: Going further

### Step 13: Smooth the path

<!-- FlyingNavigationData > Default Query Settings > Smooth Path, then Smooth Path Sample Length.
     Where the curve would hit geometry, that stretch stays straight.
     📷 17-smooth-before-after.png -->

### Step 14: Try the pathfinding algorithms

<!-- A*, Theta*, Lazy Theta* (default): one line each, then link to Benchmarks.
     Optional: per-pawn settings with the Flying Object Interface (GetPathfindingQuerySettings). -->

## Where to next?

<!-- Agents guide, async pathfinding (Blueprint path nodes without a behavior tree), level streaming and World Partition,
     navigation data settings, troubleshooting. Only Usage and Troubleshooting exist so far. -->

- [Usage](usage.md)
- [Troubleshooting](troubleshooting.md)
