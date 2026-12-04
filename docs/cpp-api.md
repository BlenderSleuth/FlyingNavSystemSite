# C++ API

Most C++ projects only need Unreal's own navigation API, like `UNavigationSystemV1`, `AAIController` and `FPathFindingQuery`, which works with Flying navigation the same way it works with Recast. This page covers what the plugin adds on top. If you're upgrading C++ code from 1.x, check out [C++ changes](whats-changed.md#c-changes) first.

The headers are in `Source/FlyingNavSystem/Public` in the plugin folder. Most of the types that are new in 2.0 are in the `FlyingNavSystem` namespace.

## Setting up your module {#setup}

Add `FlyingNavSystem` to your module's dependencies in its `.Build.cs` file, along with `NavigationSystem` and `AIModule` if you use them:

```csharp
PublicDependencyModuleNames.AddRange(new string[] { "Core", "CoreUObject", "Engine", "NavigationSystem", "AIModule", "FlyingNavSystem" });
```

## Finding paths {#finding-paths}

### Synchronous paths

`UNavigationSystemV1::FindPathSync` and the other engine path functions work as usual, and run the query on the game thread. Use the pawn or its controller as the query's owner, so the right navigation data and [per-agent settings](#interface) are used:

```cpp
#include "FlyingNavFunctionLibrary.h"
#include "NavigationSystem.h"

FNavPathSharedPtr AMyFlyingController::FindPathTo(const FVector& Goal)
{
    UNavigationSystemV1* NavSys = FNavigationSystem::GetCurrent<UNavigationSystemV1>(GetWorld());
    AFlyingNavigationData* NavData = UFlyingNavFunctionLibrary::GetFlyingNavigationData(GetPawn());
    if (!NavSys || !NavData)
    {
        return nullptr;
    }

    const FPathFindingQuery Query(this, *NavData, GetPawn()->GetNavAgentLocation(), Goal);
    const FPathFindingResult Result = NavSys->FindPathSync(GetPawn()->GetNavAgentPropertiesRef(), Query);
    return Result.IsSuccessful() ? Result.Path : nullptr;
}
```

### Asynchronous paths {#async}

To run the pathfinding query on another thread, use `UFlyingNavFunctionLibrary::FindPathAsync`. It takes the same query, and calls the passed-in delegate on the game thread with the path result once it's ready:

```cpp
void AMyFlyingController::RequestPathTo(const FVector& Goal)
{
    UNavigationSystemV1* NavSys = FNavigationSystem::GetCurrent<UNavigationSystemV1>(GetWorld());
    AFlyingNavigationData* NavData = UFlyingNavFunctionLibrary::GetFlyingNavigationData(GetPawn());
    if (!NavSys || !NavData)
    {
        return;
    }

    FPathFindingQuery Query(this, *NavData, GetPawn()->GetNavAgentLocation(), Goal);
    PathQuery = UFlyingNavFunctionLibrary::FindPathAsync(NavSys,
                                                         GetPawn()->GetNavAgentPropertiesRef(),
                                                         Query,
                                                         FNavPathQueryDelegate::CreateUObject(this, &AMyFlyingController::OnPathFound));
}

void AMyFlyingController::OnPathFound(uint32 QueryID, ENavigationQueryResult::Type Result, FNavPathSharedPtr Path)
{
    PathQuery = FlyingNavSystem::FAsyncPathQueryHandle::InvalidHandle;
    if (Result == ENavigationQueryResult::Success)
    {
        GetPathFollowingComponent()->RequestMove(FAIMoveRequest(Path->GetDestinationLocation()), Path);
    }
}
```

Here `PathQuery` is a `FlyingNavSystem::FAsyncPathQueryHandle` member. To cancel the request, pass it to `UFlyingNavFunctionLibrary::AbortAsyncFindPathRequest`.

A few things to note:

- The search runs on the pathfinding scheduler, a world subsystem that requires no extra setup. It runs at most `Max Concurrent Pathfinding Queries` searches at once, and the rest wait their turn. See [Project and world settings](usage.md#project-settings).
- The delegate is called on the game thread, on a later frame. It also isn't called while the game is paused, unless `Deliver Pathfinding Results While Paused` is on.
- An aborted request never calls the result delegate, so you'll need to clean anything up when you abort, not in the delegate.
- Don't call `UNavigationSystemV1::FindPathAsync` directly. It still works, but the whole query runs on a worker thread, so to remain thread safe it ignores [per-agent settings](#interface) and logs a warning the first time. See [Async queries](whats-changed.md#async-queries).

## Query settings {#query-settings}

`FSVOQuerySettings` holds the pathfinding settings for a query. Its fields match the `Default Query Settings` on the navigation data, and [Usage](usage.md#pathfinding) explains each one:

| Field | Setting |
|---|---|
| `PathfindingAlgorithm` | [Pathfinding Algorithm](usage.md#algorithm) |
| `bAllowPartialPaths` | [Allow Partial Paths](usage.md#partialpaths) |
| `HeuristicScale` | [Heuristic Scale](usage.md#heuristic-scale) |
| `bUseUnitCost` | [Use Unit Cost](usage.md#unit-cost) |
| `bUseNodeCompensation` | [Use Node Compensation](usage.md#node-compensation) |
| `MaxIterations` | [Max Iterations](usage.md#max-iterations) |
| `bUsePawnCenterForPathFollowing` | [Use Pawn Center For Path Following](usage.md#pawn-centre) |
| `bSmoothPath` | [Smooth Path](usage.md#smooth-path) |
| `SmoothPathSampleLength` | [Smooth Path Sample Length](usage.md#smooth-path-sample-length) |
| `DebugPathColor` | [Debug Path Color](usage.md#debug-colour) |

A default-constructed `FSVOQuerySettings` has the same defaults as a new navigation data.

### Per-agent settings with IFlyingObjectInterface {#interface}

To give an agent its own query settings, implement `IFlyingObjectInterface` on the query's owner, usually the AI Controller, and override `GetPathfindingQuerySettings_Implementation`:

```cpp
#include "FlyingObjectInterface.h"

UCLASS()
class AMyFlyingController : public AAIController, public IFlyingObjectInterface
{
    GENERATED_BODY()

public:
    virtual FSVOQuerySettings GetPathfindingQuerySettings_Implementation() const override
    {
        FSVOQuerySettings Settings;
        Settings.PathfindingAlgorithm = EPathfindingAlgorithm::ThetaStar;
        Settings.bSmoothPath = true;
        return Settings;
    }
};
```

It's called on the game thread when the path is requested, so it's safe to read game state. Move To, the synchronous path functions, the async Blueprint nodes and `UFlyingNavFunctionLibrary::FindPathAsync` all use it. See [Per-agent query settings](usage.md#interface) for the Blueprint version.

## Path results {#path-results}

Paths found with Flying navigation are a `FlyingNavSystem::FFlyingNavigationPath`, which you can get with `Path->CastPath<FlyingNavSystem::FFlyingNavigationPath>()`. Its `QueryReason` says why the path ended where it did:

| `EFlyingNavQueryReason` | Meaning |
|---|---|
| `None` | The result hasn't been delivered yet. |
| `Success` | A complete path to the goal. |
| `UnloadedStart` | The start is in [unloaded space](level-streaming.md#unloaded-space). The query fails. |
| `UnloadedGoal` | The goal is in unloaded space and partial paths aren't allowed. The query fails. |
| `UnloadedGoalFrontier` | The goal is in unloaded space. The partial path takes the best route towards it, and is found again when chunks load. |
| `LoadedDisconnected` | The goal can't be reached through the loaded navigation. With partial paths allowed, the path ends at the closest point found; otherwise the query fails. |
| `BudgetExhausted` | The search stopped at `MaxIterations` or the query's `CostLimit`. With partial paths allowed, the path ends at the closest point found; otherwise the query fails. |
| `StaleSnapshot` | The chunks the search used were unloaded or replaced before the result was delivered, every time it tried. The query fails. |
| `Cancelled` | The query was cancelled before it finished. |
| `BlockedStart` | The start is inside geometry. The query fails. |
| `BlockedGoal` | The goal is inside geometry. The query fails, unless partial paths are allowed and the query doesn't require a navigable end location. |

As with Recast, a failed path also has `IsErrorStartLocationNonNavigable` or `IsErrorEndLocationNonNavigable` set when the start or goal is the problem. The query's `CostLimit` is respected in 2.0. In Blueprint, [Get Pathfinding Result](blueprint-nodes.md#getpathfindingresult) turns these into a simpler result.

## The navigation data {#navigation-data}

These `AFlyingNavigationData` functions are useful from C++. Get the navigation data for a pawn with `UFlyingNavFunctionLibrary::GetFlyingNavigationData`.

| Function | What it does |
|---|---|
| `RebuildNavigationData()` | Starts a rebuild. Needs `Runtime Generation` set to `Dynamic` in a game. |
| `StopRebuild()` | Cancels the current rebuild. |
| `OnFlyingNavGenerationFinished` | A delegate called when a build finishes. |
| `HasLoadedNavigationData()` | Whether any navigation is loaded. |
| `GetLoadedNavigationChunkCount()` | How many chunks are loaded. |
| `CurrentlyBuiltVoxelSize()` | The voxel size of the loaded navigation, or 0. |
| `OctreeRaycast(Start, End, HitLocation)` | A raycast against the navigation. Returns true if it hit. |
| `SetDrawingEnabled(bEnable)` | Turns the octree drawing on or off. |
| `CaptureNavigationSnapshot_ThreadSafe()` | Returns a [snapshot](#snapshot) for custom queries. |

The engine's navigation functions, like `ProjectPointToNavigation`, `GetRandomPoint` and `NavigationRaycast`, work with Flying navigation too. 2.0 changed how some of them behave: see [Queries](whats-changed.md#queries).

## Custom queries with the snapshot {#snapshot}

For anything the engine's functions can't do, capture a snapshot of the navigation:

```cpp
const FlyingNavSystem::FFlyingNavigationSnapshotRef Snapshot = NavData->CaptureNavigationSnapshot_ThreadSafe();
```

A snapshot is a read-only view of every chunk that's loaded when you capture it. It's reference counted, and safe to read on any thread for as long as you hold it. It's also efficient, because it just returns a new shared reference to the currently resident snapshot. Chunks that load or unload afterward a capture don't update any previously captured snapshots though, so make sure to capture a new one when you need the latest navigation.

Some of the things you can ask a snapshot:

| Function | What it does |
|---|---|
| `FindPath(Request)` | Finds a path, from a `FFindPathRequest`. |
| `Raycast(Start, End, OutHitLocation)` | The same raycast as `OctreeRaycast`. |
| `ProjectPoint(Point, OutLocation, ConnectedPoint, Extent)` | Moves a blocked point to free space within `Extent` voxels. |
| `ArePositionsConnected(A, B)` | Whether a path between two positions exists in the loaded navigation. |
| `RandomNavigablePoint(OutResult)` | A random point in loaded free space. |
| `RandomNavigablePointInRadius(Origin, Radius, OutResult, bReachable)` | A random point within a radius. |
| `GetWorldNodeRefForPosition(Position)` | The node a position is in, as a `FFlyingWorldNodeRef`. |
| `GetNeighbors(Ref, OutNeighbors)` | A node's neighbours in the same chunk. `GetSeamNeighbors` gives the ones across a [seam](usage.md#seam). |
| `GetNodeBounds(Ref)` | A node's bounds in world space. |

A `FFlyingWorldNodeRef` includes the chunk its node is in, so it's only valid with the snapshot it came from. Check it with `IsReferenceValid`.

For example, to check on a background task whether two points are connected:

```cpp
UE::Tasks::Launch(UE_SOURCE_LOCATION, [Snapshot, Start, Goal]
{
    const bool bConnected = Snapshot->ArePositionsConnected(Start, Goal);
    // ...
});
```

Don't keep a snapshot longer than you need it. It keeps every chunk it holds in memory, even after the level they belong to unloads.

## Settings in C++ {#settings}

The plugin's project settings are in `UFlyingNavSystemSettings`, in `FlyingNavSystemSettings.h`:

```cpp
const UFlyingNavSystemSettings* Settings = GetDefault<UFlyingNavSystemSettings>();
const int32 MaxQueries = Settings->MaxConcurrentPathfindingQueries;
```

To include the octree drawing in packaged builds, see [In packaged builds](octree-visualization.md#packaged-builds).

## Everything else

The rest of the public headers, like the octree data layout, the chunk registry, building and serialisation, are implementation details that may change in later 2.x versions. Read them in `Source/FlyingNavSystem/Public` if you need them, and if there's something you'd like exposed properly, open an issue on [GitHub](https://github.com/BlenderSleuth/FlyingNavSystemSupport/issues).
