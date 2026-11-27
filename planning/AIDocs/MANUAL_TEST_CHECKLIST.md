# FlyingNavSystem 2.0 Manual Test Checklist

Checks that automation tests don't cover. Most need a real editor and a level with Flying Navigation data; this
project's only map has none, so build one first (ideally World Partitioned, with at least two streamed navigation chunks).

All items passed on 2026-10-22, in the MCP test project's `Lvl_FlyingWP` (32 chunks on a 3D LHGrid), driven by the
scenarios of `BP_FNSTestDriver` (S1 to S12). The S2, S3 and S5 to S7 results are from after the frontier fix that day.
S1, S2, S5, S6, S10 and S11 also passed in a packaged Development build.

## PIE

- [x] **Async Blueprint nodes:** the Flying Navigation async pathfinding nodes return paths, and
      `FindPathToActorAsynchronously` repaths as its target moves. *(S1: a 2-point path into loaded space, a partial path
      to the frontier for an unloaded goal, and a repath each of the two times the target moved.)*
- [x] **Delivery while paused:** with the game paused, async results are held until unpause by default, and delivered
      while paused with **Project Settings > Plugins > Flying Navigation System > Deliver Pathfinding Results While
      Paused** enabled. *(S2: held until unpause by default; delivered while paused with the setting on.)*
- [x] **Stopping PIE mid-search:** stop PIE while long async searches are running; no crash, no callback after teardown.
      *(S3: 200 queued queries at concurrency 1, stopped with about 180 outstanding: no crash, 0 callbacks after
      teardown. The `result=Null` deliveries seen around the stop were issue 3, fixed in a61c038.)*
- [x] **EQS navigation traces:** a **Points: Circle** generator with **Trace Data → Trace Mode = Navigation** stops its
      points at walls and at the edge of loaded navigation, through `BatchRaycast`. It is the only EQS generator that
      calls `BatchRaycast`; projection (Simple Grid, Donut) goes through `BatchProjectPoints` instead. *(S9 with
      `EQ_FNSTest`: 316 points, 200 clipped short of the 25 m radius at walls. S11: rays into a cell that exists but is
      not loaded stop at its face, X = 40 m; S12, the control with it loaded, reaches the full radius.)*
- [x] **AI MoveTo path following:** a pawn follows a path across chunk seams with `AITask_MoveTo` / Behavior Tree MoveTo.
      *(S10: around a pillar and across two seams to the goal, at least 3.4 m from the pillar's centreline.)*
- [x] **Streaming invalidation:** unload a chunk under a pawn's active path; the path is invalidated and repathed.
      Repeat with the game paused. *(S6: 8 of 12 chunks stayed loaded, the partial path ended on the frontier, and the
      pawn repathed after the reload and reached the goal. S7: the same while paused, repathed after unpausing.)*
- [x] **Moving towards unloaded space:** a Behavior Tree MoveTo with **Project Goal Location** off, to a goal in an
      unloaded chunk, follows a partial path to the edge of the loaded navigation, then continues to the goal once its
      chunks stream in. *(S5, through `AITask_MoveTo` (`MoveToLocationOrActor`, which Behavior Tree MoveTo runs)
      with goal projection off: the pawn crossed into the cells as they streamed in, went around the pillar and finished
      inside the 1 m acceptance radius.)*

## Editor

- [x] **Leftover config section:** with a `[/Script/FlyingNavSystem.FlyingNavigationSystem]` section still in
      `DefaultEngine.ini`, the editor shows its notification once the main window opens, and the `LogFlyingNavSystem`
      error is logged. Both disappear after following `MIGRATION_2_0.md`. *(Both appeared with the section present
      and were gone after removing it.)*
