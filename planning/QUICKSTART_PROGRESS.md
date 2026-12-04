# Quick Start: progress notes (2026-11-29)

Status: the whole page is drafted in `docs/start.md`, with 18 screenshots in `docs/images/quickstart/`. Waiting on review.

Project: `P:\FlyingNavSystem\FlyingNavQuickStart` (UE 5.9.0, Third Person Blueprint template, FNS 2.0.0), saved in its finished state: agents, character Preferred Nav Data, bounds (0,0,700) scale (21,21,8), navigation built at Max Detail Size 256 with Draw Debug Paths and Smooth Path on, the `/Game/FlyingAI` assets, and `BP_FlyingFollower` placed at (1200,1200,600).

Drone setup that works: Sphere Collision root (radius 50, Pawn preset), Base Eye Height 0, FloatingPawnMovement with Preferred Nav Data FlyingNavigationData. Tested over 7 to 8 player teleports at Max Detail Size 100 and 256.

Fixed 2026-12-03 (plugin source + the QuickStart plugin copy, new `StartEndpointLift`; drone follows with Base Eye Height 64, the Base Eye Height step is removed). Original issue: `AFlyingNavigationData::PreparePathfindingQuery` lifts a blocked start by the root component's half height (`UpdatedComponent->Bounds.BoxExtent.Z`), but `APawn::GetNavAgentLocation` subtracts `BaseEyeHeight`. When the eye height is bigger (a plain Pawn defaults to 64), a pawn resting near the floor starts inside the blocked layer and every later MoveTo fails at once. The goal side already uses `BaseEyeHeight`.
