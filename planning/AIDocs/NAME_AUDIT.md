# FlyingNavSystem 2.0 Name Audit

Inventory of user-visible names before beta, built 2026-11-08 from the plugin source at 2b4bfad (plus uncommitted
changes) and compared with 1.x (`main`, 1.0.23). Naming is the owner's call. Every suggestion here is Claude's.

**What a rename costs:**
- **A name new in 2.0** can still change freely: nobody outside has saved data or Blueprints that use it.
- **A name from 1.x** needs a CoreRedirect for saved assets and Blueprints, and still breaks users' C++ source.
- **`Config` properties** do not follow redirects (`UObject::LoadConfig` reads by property name), so renaming one
  also drops values set in ini files.
- **Categories and display names** can change freely; they only affect the editor and Blueprint palette.

Rows marked **Decide** need an answer. Rows marked **Keep** are listed so the audit is complete.

## Naming convention in use

Two prefixes are in use, and mostly consistently:
- **`FlyingNavigation`** for types that parallel an engine `Navigation` type: `AFlyingNavigationData`
  (`ANavigationData`), `UFlyingNavigationDataChunk` (`UNavigationDataChunk`), `AFlyingNavigationDataChunkActor`
  (`ANavigationDataChunkActor`), `UFlyingWorldPartitionNavigationDataBuilder` (`UWorldPartitionNavigationDataBuilder`).
- **`FlyingNav`** for the plugin's own types: `UFlyingNavFunctionLibrary` (1.x), `UFlyingNavSystemSettings`,
  `UFlyingNavPathfindingScheduler`, `UFlyingNavGridSnappingUtility`, `EFlyingNavGridSnapMode`, and the `FlyingNav.*`
  console commands.

Suggestion: write this rule down (the code standards or the docs), so new names follow it.

## 1. Names new in 2.0 (free to change now)

### Blueprint and editor

| Name | Kind | Suggestion |
|---|---|---|
| `IsNavigationDataBuilt` (1.x) and `HasLoadedNavigationData` (new) | `AFlyingNavigationData` functions | **Decide.** The same check under two names. The 1.x name now misleads: with streaming it means "some chunk is loaded", not "built". Options: (a) keep both; (b) keep both and mark `IsNavigationDataBuilt` deprecated in Blueprint (`DeprecatedFunction` meta pointing to `HasLoadedNavigationData`); (c) drop `HasLoadedNavigationData`. Suggest (b). `MIGRATION_2_0.md` "Checking for loaded navigation" names both. |
| `EFlyingNavigationQueryReason` | Blueprint enum | **Decide.** The plugin's own type, but uses the `FlyingNavigation` prefix. Under the rule above it would be `EFlyingNavQueryReason`. Its values (`None`, `Success`, `UnloadedStart`, `UnloadedGoal`, `UnloadedGoalFrontier`, `LoadedDisconnected`, `BudgetExhausted`, `StaleSnapshot`, `Cancelled`, `BlockedStart`, `BlockedGoal`) read well. Suggest renaming the enum only, or keeping it and treating "query reason" as an engine-parallel name. |
| `bWorldPartitioned` | Actor property (`Config`, Blueprint read-only, Streaming) | **Decide.** Reads as a state ("is partitioned") but is an option ("stream chunks with World Partition"). Alternatives: `bStreamWithWorldPartition`, `bUseWorldPartitionStreaming`. It is `Config`, and `LEVEL_STREAMING.md` tells World Partition projects to default it on in their ini, so a rename means updating that doc. Suggest keeping it unless the display name confuses people. |
| `NavigationChunkSideLength` | Actor property (visible only, Streaming) | **Decide (display only).** Mirrors World Settings' "Navigation Data Chunk Grid Size". A `DisplayName` of "Navigation Data Chunk Grid Size" would link the two without a code rename. |
| `GetLoadedNavigationChunkCount` | Actor function | Keep. |
| `SetDrawingEnabled` | Actor function | Keep. Pairs with the engine's `IsDrawingEnabled`. Named to avoid hiding `SetNavRenderingEnabled`. |
| `RebuildNavigationDataFromEditor` ("Rebuild Navigation Data") | Actor editor button | Keep. |
| `FlyingNav.Draw`, `FlyingNav.SnapAllVolumes`, `FlyingNav.SnapSelectedVolumes` | Console commands | Keep. Consistent prefix. |
| `UFlyingNavSystemSettings`: `bDeliverPathfindingResultsWhilePaused`, `MaxConcurrentPathfindingQueries` | Project settings (`Config = Game`) | Keep. |
| `UFlyingNavGridSnappingUtility`: `SnapVolumeToGrid`, `SnapVolumesInLevel`, `SnapSelectedVolumes`, `SnapAllVolumesInWorld`, `SnapBoxToGrid`, `IsBoxSnappedToGrid`, `DoBoxesShareCells`, `GetOverlappingCellCoordinates`; `EFlyingNavGridSnapMode` (`ExpandToEnclose`, `RoundToNearest`, ...) | Editor utility | Keep. Minor: the function is `SnapAllVolumesInWorld` but the console command is `FlyingNav.SnapAllVolumes`. |
| `AFlyingNavigationDataChunkActor`, `UFlyingNavigationDataChunk`, `UFlyingWorldPartitionNavigationDataBuilder`, `UFlyingNavPathfindingScheduler` | Classes | Keep. They follow the convention. |
| `bHasBeenBuilt` (internal) beside `bCurrentlyBuilt` (1.x, shown as "Currently Built") | Actor properties | Keep, but note the pair is easy to confuse: one is "was ever built" (persisted), the other "has data now" (display). Comments already say which. |

### C++ (exported, documented in `QUERY_MIGRATION_GUIDE.md`)

| Name | Suggestion |
|---|---|
| `FlyingNavSystem::FPathfindingQuery` | **Decide. Suggest renaming.** It sits beside the engine's `FPathFindingQuery` and differs only in the case of one letter, often in the same function (`UFlyingNavPathfindingScheduler::RequestPath` takes an `FPathFindingQuery` and builds an `FPathfindingQuery`). It is the prepared, copied input a worker searches with: `FPreparedPathQuery` or `FFlyingPathQueryInputs`. |
| `FMultiSVOSnapshot`, `FMultiSVOPathResult` (`MultiSVOSnapshot.h`, `MultiSVOSnapshotPathfinding.cpp`) | **Decide.** "Multi-SVO" is the pre-chunk term; the rest of 2.0 says chunk: `FFlyingNavigationChunkRegistry`, `FFlyingNavigationChunkSnapshot` (one chunk), `GetLoadedNavigationChunkCount`. A snapshot of all chunks could be `FFlyingNavigationSnapshot`, and its result `FFlyingNavPathResult`. Many files and `QUERY_MIGRATION_GUIDE.md` change; mechanical. Suggest renaming before beta or never. |
| `FFlyingNavigationChunkKey`, `FFlyingNavigationChunkRegistry`, `FFlyingNavigationChunkSnapshot`, `FFlyingNavigationChunkSnapshotID`, `FFlyingNavigationChunkGridConfig`, `FFlyingNavigationCellLattice`, `FFlyingWorldNodeRef`, `FFlyingChunkSeams`, `FFlyingFaceSeam`, `FSVOBoundaryPatch`, `FSVOLayout`, `FCustomVersion` (`ChunkedNavigation`) | Keep. Consistent. |

## 2. Names from 1.x (renaming needs redirects)

| Name | Suggestion |
|---|---|
| `UCatmullRomSpline` | **Decide.** A generic name in Unreal's global class namespace, so another plugin's `UCatmullRomSpline` would clash. A `ClassRedirect` to `UFlyingNavCatmullRomSpline` would keep Blueprints working; users' C++ would break. Suggest keeping: no clash has been reported, and 2.0 already asks users to touch their C++. |
| `EPathfindingResult`, `EPathfindingAlgorithm`, `EThreadSubdivisions` | **Decide.** Same issue as `UCatmullRomSpline` (generic global enum names). An `EnumRedirect` handles assets and Blueprints. Suggest keeping, for the same reason. |
| `UFlyingNavFunctionLibrary` and its Blueprint functions (`FindPathToLocationAsynchronously`, `FindPathToActorAsynchronously`, `GetPathfindingResult`, `RequestMove`, `SmoothPath`, ...) | Keep. Unchanged from 1.x. |
| `IFlyingObjectInterface` / `UFlyingObjectInterface`, `GetPathfindingQuerySettings` | Keep. |
| `FSVOQuerySettings` and its fields | Keep. `bUsePawnCentreForPathFollowing` already redirects to `bUsePawnCenterForPathFollowing`. |
| `AFlyingNavigationData` properties kept from 1.x (`MaxDetailSize`, `DefaultQuerySettings`, `ProjectPointExtent`, `bUseAgentRadius`, `bUseExclusiveBounds`, `bUsePreciseExclusiveBounds`, `bDrawOctreeNodes`, `bDrawOctreeSubNodes`, `bDrawOnlyOverlappedSubNodes`, `bAllowDrawingInGameWorld`, `NodeMargin`, `WireThickness`, `OnFlyingNavGenerationFinished`, ...) | Keep. |

## 3. Categories (free to change)

| Where | Today | Suggestion |
|---|---|---|
| `UFlyingNavFunctionLibrary` | `AI|Navigation` (10 functions), `Flying Navigation` (4), `Spline` (6, on `UCatmullRomSpline`) | **Decide.** Users search the palette for one plugin under three headings, one of them shared with the engine's own navigation nodes. Suggest `Flying Navigation` with subcategories: `Flying Navigation|Pathfinding`, `Flying Navigation|Spline`, `Flying Navigation|Debug`. |
| `UFlyingNavGridSnappingUtility` | `Flying Navigation|Snapping` | Keep (fits the above). |
| `IFlyingObjectInterface` | `Pathfinding` | Fold into `Flying Navigation|Pathfinding`. |
| `AFlyingNavigationData` details panel | `Display`, `Generation`, `Geometry`, `Navigation`, `Pathfinding`, `Raycast`, `Streaming` | Keep: these group the Details panel, and `Display`/`Generation` match the engine's navigation data categories. Its Blueprint functions sit in `Generation` and `Raycast`, which is fine. |

## 4. Found on the way (not naming)

- **Five 1.x actor properties are gone and the migration guide does not say so:** `NodeCentreRadius`,
  `bDrawNeighbourConnections`, `bDrawSimplifiedConnections`, `bColourByConnected` (drawing options) and
  `bApplyLevelTransformOnBeginPlay` (Generation, `Config`). None was Blueprint-exposed, so values are dropped silently
  on load. Suggest one line in `MIGRATION_2_0.md`.
- **"disapear" in `MIGRATION_2_0.md`** is quoted correctly: it is the engine's own spelling of that warning
  (`NavigationSystem.cpp`), so leave it.
- **Test classes in public headers.** Done 2026-11-08 (5cff197): the nine test friends in `FlyingNavigationData.h`
  and `FlyingSVOBuildInstance.h` are replaced by one friend per header, `FFlyingNavigationDataTestAccess` and
  `FFlyingSVOBuildTestAccess`, defined in the test module (`FlyingNavSystemTestAccess.h`) with an accessor for each
  private member the tests use.

## Decided 2026-11-08

Done the same day (uncommitted; 118 tests pass on 5.8 and 5.7):
1. `IsNavigationDataBuilt` is deprecated in Blueprint (`DeprecatedFunction`, pointing to `HasLoadedNavigationData`) and
   forwards to it. Tests use `HasLoadedNavigationData`. Blueprint only: the header tool does not reliably support
   `UE_DEPRECATED` on a `UFUNCTION`.
2. `EFlyingNavigationQueryReason` renamed to `EFlyingNavQueryReason`. No redirect: nothing outside the branch saved
   it, and no MCP asset references it.
3. `bWorldPartitioned` kept: it matches Recast's naming.
4. `NavigationChunkSideLength` shows as "Navigation Data Chunk Grid Size".
5. `FlyingNavSystem::FPathfindingQuery` renamed to `FPreparedPathQuery`, with a comment saying what it holds.
6. `FMultiSVOSnapshot` / `FMultiSVOPathResult` to the chunk vocabulary: done 2026-11-08 as a separate step
   (uncommitted). `FMultiSVOSnapshot` → `FFlyingNavigationSnapshot`, `FMultiSVOSnapshotRef` →
   `FFlyingNavigationSnapshotRef`, `FMultiSVOPathResult` → `FFlyingNavPathResult`, and (Claude's naming)
   `AFlyingNavigationData::CaptureMultiSVOSnapshot_ThreadSafe` → `CaptureNavigationSnapshot_ThreadSafe`. The files
   `MultiSVOSnapshot.h`, `.cpp`, `Build.cpp` and `Pathfinding.cpp` are now `FlyingNavigationSnapshot*` (`git mv`).
   Continuation lines realigned and five lines over 120 columns wrapped. `QUERY_MIGRATION_GUIDE.md` links updated;
   its mentions of the removed `FMultiSVOGraph` are left as history. 118 tests pass on 5.8 and 5.7.
7. `UCatmullRomSpline`, `EPathfindingResult`, `EPathfindingAlgorithm`, `EThreadSubdivisions` kept.
8. Blueprint categories unified: `Flying Navigation|Pathfinding`, `|Spline`, `|Generation`, `|Debug`, and
   `GetFlyingNavigationData` under `Flying Navigation`. `IFlyingObjectInterface` moved to `|Pathfinding`.

Also done: `MIGRATION_2_0.md` has a "Removed properties and moved Blueprint nodes" section (the five removed 1.x
properties, and the new palette categories) and two table rows. The "checking for loaded navigation" section says
`IsNavigationDataBuilt` is deprecated.

## Decisions needed (answered above)

1. `IsNavigationDataBuilt` / `HasLoadedNavigationData`: (a), (b) or (c)?
2. `EFlyingNavigationQueryReason`: rename to `EFlyingNavQueryReason`, or keep?
3. `bWorldPartitioned`: keep or rename?
4. `NavigationChunkSideLength`: add the display name?
5. `FPathfindingQuery`: rename, and to what?
6. `FMultiSVOSnapshot` / `FMultiSVOPathResult`: rename to the chunk vocabulary, or keep?
7. `UCatmullRomSpline`, `EPathfindingResult`, `EPathfindingAlgorithm`, `EThreadSubdivisions`: keep, or rename with
   redirects?
8. Blueprint categories: unify under `Flying Navigation`?
