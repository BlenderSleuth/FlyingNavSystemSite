# Dynamic runtime navigation for FlyingNavSystem

Research report — 20 September 2026

**Conclusion:** there is a viable path to useful dynamic runtime generation. The new chunk architecture supplies the
most important structural prerequisite: a bounded region can be rebuilt independently and published as an immutable
replacement. The remaining work is a runtime scheduling, geometry-readiness, and path-validity system around that
capability.

**My recommendation for evaluation:** start with selective whole-chunk rebuilding, then use navigation invokers to bound
where that work happens. Support baked chunks with runtime replacements first if authored large worlds are the priority;
support generation from an empty registry first if procedural worlds are the priority. These can share the same build
and publication machinery. This recommendation is a proposal, not an architectural decision already made for the
project.

Performance is plausible for bounded local generation and occasional geometry changes. It is **not yet demonstrated**,
and continuously rebuilding large chunks around many moving objects would be a poor target for the first implementation.

## Scope and evidence

This report inspects the current working tree of `Plugins/FlyingNavSystem`, branch `world-partition`, based on commit
`8ef247954ad4c4931ab725765f4b2df263c5a434`, including existing uncommitted changes. Engine integration was checked
against the installed **UE 5.8.2**, changelist **56702186**, and primary documentation. Findings describe that working
tree, not just its committed baseline. Older project notes were used to locate the relevant architecture; implementation
claims below were checked against current source.

No product code was changed. No build, PIE session, packaged game, performance benchmark, or multiplayer fixture was
run. Source inspection establishes capabilities and gaps, not runtime acceptance. Relative implementation costs below
describe architectural scope, not time estimates.

## 1. What “dynamic” should mean

A runtime feature can address several different needs:

| Need                                                       | Required behavior                                         | Is streamed baked navigation sufficient?               |
|------------------------------------------------------------|-----------------------------------------------------------|--------------------------------------------------------|
| Travel through an authored large world                     | Load existing navigation as the relevant world loads      | Usually yes                                            |
| Procedural geometry with no baked navigation               | Generate navigation after geometry becomes ready          | No                                                     |
| Construction, destruction, opening and closing passages    | Rebuild affected topology, including newly free space     | No                                                     |
| Temporary blocking or changing traversal permissions/costs | Apply and remove restrictions consistently across queries | Sometimes a modifier layer is sufficient               |
| Avoiding other agents and rapidly moving objects           | React within movement latency, often every frame          | Requires collision/avoidance in addition to navigation |

**Invokers answer where navigation is demanded. Dirty-area tracking answers what is outdated. Streaming answers which
source geometry and baked data are resident.** These are separate decisions, even if one scheduler coordinates them.

A legitimate first runtime release should be able to generate missing regions, rebuild changed regions, withdraw unsafe
data while necessary, invalidate affected routes, and report when navigation is not ready. A manual full rebuild
callable during play is useful tooling, but does not by itself meet that contract.

## 2. What the current implementation already provides

| Existing mechanism                                     | Why it helps                                                                                          | Current limit                                                               |
|--------------------------------------------------------|-------------------------------------------------------------------------------------------------------|-----------------------------------------------------------------------------|
| `FFlyingSVOBuildRequest` and `FFlyingSVOBuildInstance` | Bound the build to a cube, with inclusion bounds, geometry padding, raster jobs, and immutable output | Builds a complete SVO for that cube; no dirty-subregion update              |
| `FFlyingNavigationChunkRegistry`                       | Publishes immutable multi-chunk snapshots and assigns new chunk snapshot IDs on replacement           | No runtime scheduling or baked-versus-runtime ownership policy              |
| Boundary patches and multi-SVO graph                   | Connect independently built chunks and search across them                                             | Publication rebuilds all resident seams and global connectivity             |
| World Partition builder and chunk actors               | Already produce per-cell data and attach/detach it during streaming                                   | Editor building is not a runtime generation service                         |
| Query snapshots retained by shared ownership           | Existing searches can safely retain old payloads across replacement                                   | Memory lifetime safety does not make an old path valid in the changed world |
| `UsedChunks` on path results                           | A starting point for selective path invalidation                                                      | Needs complete segment coverage and actual invalidation/result checks       |

The strongest reusable component is the bounded build instance. Its source selection occurs during construction on the
game thread; geometry gathering is deferred to a worker task, serial within that build instance; raster lanes then run,
followed by SVO assembly, boundary patches, and connected components. This is already much closer to a runtime chunk
builder than the previous monolithic
design. [Build request and execution policy][fns-build-header] · [Dispatch pipeline][fns-dispatch]

The main missing pieces are concrete:

- `RebuildDirtyAreas()` is empty, and `OnNavigationBoundsChanged()` contains only a TODO. Automatic geometry changes
  therefore do not currently produce selective rebuilds through those hooks. [Generator][fns-dirty]
- `BuildChunkPlan()` returns early for `bWorldPartitioned`. In ordinary worlds it plans all included chunks, processes
  one active chunk build at a time, and publishes the completed set together. That is a whole-plan rebuild
  workflow. [Chunk planning][fns-plan]
- `SupportsRuntimeGeneration()` accepts `Dynamic`, but that flag does not fill the above gaps. `DynamicModifiersOnly` is
  not supported by this override. [Runtime support flags][fns-support]
- `PublishSnapshot()` copies resident entries and calls `Build()`, which rebuilds seams and connected components before
  swapping the snapshot pointer. Runtime publication occurs on the game thread. The short lock around the pointer swap
  does not remove the preceding computation. [Publication][fns-publish]
- Streaming attach/detach and generation completion do not implement targeted path invalidation. The inspected async
  result dispatch forwards results without checking their chunk versions. `ReferencesChunk()` exists, but the source
  search found no caller using it to invalidate
  routes. [Streaming callbacks][fns-streaming] · [Completion notification][fns-finished] · [Async result delivery][fns-results]

There are two relevant details in the current query implementation. First, `ResolvePosition()` returns an invalid
reference for both absent chunks and unresolved positions in present chunks; the caller can label those failures as
`UnloadedStart` or `UnloadedGoal`. A runtime scheduler must not treat every such failure as a request to load/build a
chunk. Second, `UsedChunks` is populated from path-point references: an any-angle segment can cross a chunk without
leaving a path point in it. Dynamic invalidation must cover the traversed segments as
well. [Endpoint resolution][fns-resolve] · [Path dependency recording][fns-path]

## 3. What to borrow from other systems

### Unreal navigation invokers

Epic's invoker system generates navigation near registered actors. Its component exposes generation and removal radii,
supported agents, and priority. Separate radii provide hysteresis: retaining navigation beyond the generation radius
avoids continual removal and rebuilding as an actor moves near a
boundary. [Epic's invoker guide](https://dev.epicgames.com/documentation/unreal-engine/using-navigation-invokers-in-unreal-engine) · [Installed component contract][ue-invoker]

The installed engine offers a particularly useful extension point:

- `UNavigationSystemV1::UpdateInvokers()` refreshes cached invoker locations.
- It calls protected virtual `UpdateNavDataActiveTiles()`.
- The default implementation iterates **`ARecastNavMesh`** and calls `UpdateActiveTiles()`.
- Public `GetInvokerLocations()` exposes the cached input.

Consequently, merely enabling the project setting and adding standard invoker components will not drive FNS generation.
With `UFlyingNavigationSystem`, an override of `UpdateNavDataActiveTiles()` could retain the base Recast behavior and
also dispatch the cached invoker demands to FNS. An alternative for installations using plain `UNavigationSystemV1` is
for the FNS generator to consume the public cached invoker list. Whether support should require the custom navigation
system is a product
choice. [Engine invoker dispatch][ue-invoker-dispatch] · [Extension point][ue-invoker-hook] · [Public cached input][ue-invoker-input]

Reuse registration, radii, agent selection, and priority; implement **3D sphere-to-chunk intersection**, deduplication,
and FNS scheduling. Recast's tile selection works in XY; copying it literally would give unsuitable vertical coverage
for flying agents. Also account for `ActiveTilesUpdateInterval` and optional distance-from-seed filtering: registered
invokers are not necessarily all present in the cached demand list at every
instant. [Engine invoker update][ue-invoker-update]

### Recast with World Partition

Epic documents World Partition navigation as supporting static, dynamic-modifier, and dynamic generation, with a
streamed base navmesh and dynamic rebuilding limited to loaded space. Base geometry streaming is distinguished from
genuine changes so ordinary loading does not continually trigger rebuilds. The documentation currently labels World
Partition navigation
experimental. [Epic's World Partition navigation documentation](https://dev.epicgames.com/documentation/unreal-engine/world-partitioned-navigation-mesh)

There is an FNS-specific integration trap: the installed navigation system enables its World Partition dynamic
dirty-area mode after finding a **world-partitioned Recast navmesh**. A flying-only world should not be assumed to
receive that filtering automatically. The filter itself checks both visibility-change provenance and membership in base
navigation data. FNS needs an explicit policy and verification for these cases, especially when Recast and FNS coexist
with different bake assumptions. [Mode activation][ue-wp-mode] · [Dirty-area filtering][ue-wp-dirty]

Recast also illustrates why task count alone is insufficient. The installed generator limits submission to one task when
using asynchronous geometry gathering, with a comment citing missing safety features; regenerated tiles then drive
explicit active-path invalidation. This is evidence to audit gathering ownership before adding more FNS chunk
concurrency, not a claim that every off-thread geometry export is
forbidden. [Recast task submission and invalidation][ue-build-tick]

### Volumetric navigation and obstacle caches

Mercuna's 3D navigation guide documents runtime whole-octree building, bounded-volume rebuilding, optional staged
resolution, and route updates after regeneration. It explicitly limits runtime builds to loaded geometry and
distinguishes dynamic avoidance obstacles from octree geometry. This is useful evidence that local volumetric
regeneration is a practical product feature; it supplies no performance guarantee for
FNS. [Mercuna 3D Navigation guide, runtime generation and obstacle sections](https://mercuna.com/docs/Mercuna%203D%20Navigation%20-%20UE%20User%20Guide.pdf)

Upstream Detour's tile cache queues obstacle changes and rebuilds affected cached tiles. It is a precedent for a cached
representation plus bounded updates, not an SVO implementation that can be directly installed into
FNS. [Detour tile-cache API](https://recastnav.com/classdtTileCache.html)

DoN AI Navigation is an older UE4 example of flying navigation designed around dynamic/procedural worlds and explicit
dynamic collision operations. It is a reference for a different product approach, not evidence of present UE 5.8
compatibility. [DoN author's repository](https://github.com/VSZue/DonAINavigation)

## 4. Options

These options are not all mutually exclusive. Options A and B can share one implementation; C can supplement them; D is
an optimization if their rebuild granularity proves too coarse.

| Option                                                                | Best fit                                                                     | Principal advantage                                                 | Principal cost or limit                                                          | Fit with current FNS                                 |
|-----------------------------------------------------------------------|------------------------------------------------------------------------------|---------------------------------------------------------------------|----------------------------------------------------------------------------------|------------------------------------------------------|
| **A. Baked chunks with selective runtime replacement**                | Authored large worlds with construction, destruction, and occasional changes | Pays only for changed regions; immediate baked coverage where valid | Whole-chunk rebuild amplification and base/runtime ownership                     | Strongest starting point                             |
| **B. Invoker-driven generation of missing and dirty chunks**          | Procedural worlds or limited areas of active simulation                      | Bounds work by active demand instead of world size                  | Cold starts, movement latency, disconnected navigation islands                   | Strong once selective scheduling exists              |
| **C. Dynamic blocker/cost layer over baked navigation**               | Temporary blockers and restrictions on otherwise stable space                | Avoids repeated geometry export for supported changes               | Cannot generically represent new free space; coarse SVO nodes complicate carving | Useful narrower feature, not automatic Recast parity |
| **D. Smaller independently rebuilt bricks / incremental SVO updates** | Frequent localized structural changes                                        | Reduces the volume rebuilt per change                               | More boundaries, indexing, metadata, and connectivity work                       | Plausible second-stage investment                    |
| **E. Query-driven sparse collision navigation**                       | Highly dynamic, localized navigation with little reuse of a bake             | Samples only space requested by queries                             | Unpredictable query latency and potentially high repeated collision cost         | Substantial alternate backend                        |

### A. Baked chunks with selective runtime replacement

Keep the current bake and streaming workflow. When geometry changes, map its affected bounds onto the established
navigation lattice, mark those keys dirty, rebuild only eligible keys, and atomically replace their immutable SVO
payloads.

The scheduler should coalesce multiple edits into one pending build per key. A moving object requires both its previous
and current affected bounds; a swept bound is needed if intermediate occupied space also matters to the navigation
contract. Neighboring chunks whose geometry-gather halo overlaps the change must be considered even when the obstacle
lies outside their ownership cube.

This is real topology regeneration: it can make previously blocked space navigable after destruction, provided all
required geometry is available and the rebuilt SVO includes that region. It does not depend on a pre-existing path
through the newly opened space.

**Why it fits:** the build instance, SVO format, seams, and query representation can remain largely intact. Extend the
generator's orchestration and add selective registry publication rather than starting with in-place tree mutation.

**Where it struggles:** one small edit in a very large or densely occupied chunk still rebuilds the whole chunk. Many
doors or objects changing repeatedly can keep the queue perpetually dirty. Baked data must also not silently overwrite a
newer runtime replacement when a source chunk loads again.

**Suitable first promise:** automatic, asynchronous local topology updates within loaded regions, with explicit
unavailable/rebuilding behavior and bounded work admission. Do not promise immediate response to every moving object.

### B. Invoker-driven generation

Compute the union of demanded chunk keys around all eligible invokers, intersect it with configured navigation bounds,
then schedule missing or outdated chunks whose source geometry is ready. Keep chunks until they leave all retention
radii; optionally retain a bounded inactive cache if measurements justify it.

This can operate without any bake. It can also constrain Option A's dynamic work while baked chunks retain their normal
World Partition lifetime. **Leaving an invoker radius must not accidentally evict otherwise valid streamed base
navigation.** Demand ownership and streaming ownership need to be separate.

Generate on a fixed world-space lattice, not as an octree that continuously recenters on each pawn. Movement then
introduces a relatively small frontier of new chunks, and overlapping invokers share results.

**Why it fits:** it reuses bounded builds and existing multi-SVO queries. The new work is principally demand selection,
readiness checks, priority, eviction, and completion semantics.

**Where it struggles:** initial generation, teleports, fast flight, and many widely separated invokers. Two ready
islands around a start and goal do not provide a route through the space between them. Increasing radii can rapidly
erase the savings.

For long-distance navigation there are three distinct choices:

1. Support only navigation within currently ready regions, with partial results and retries. This is the smallest honest
   scope.
2. Allow explicit destination/corridor prewarming with bounded expansion. A straight corridor is only a heuristic and
   may miss a necessary detour.
3. Add a persistent coarse connectivity graph to guide loading or generation. This is a separate global-routing feature:
   coarse adjacency must represent connectivity, not merely touching chunk boxes, and dynamic changes can invalidate it.

**Suitable first promise:** bounded local navigation around active sources, with a readiness event/status and an
explicit policy for destinations outside coverage. A partial path towards a frontier is not proof that repeatedly moving
forward will find a global route.

### C. Dynamic blocker or modifier layer

Retain a static SVO and apply a separate set of runtime restrictions. Depending on the required behavior, these could be
blocking volumes, permissions, or costs. Changes then avoid recapturing and rasterizing unchanged static geometry.

There is an important SVO-specific obstacle: an empty room can be represented by a single large free node. Marking that
entire node blocked because a small object intersects it can remove far more navigable space than intended. Checking
only edges or line-of-sight avoids some overblocking, but does not create the extra graph nodes needed to route around
an obstacle inside that room. Accurate local detours require refinement, a local planning representation, or rebuilding.

The layer must participate consistently in point projection, path expansion, Theta* line-of-sight, raycasts, smoothing,
random reachable points, and connectivity tests. A blocker-only overlay makes static connectivity an optimistic
estimate: it can prove some disconnections from the base, but cannot prove current connectivity after new blockers are
added.

Overlapping blockers need correct removal semantics: removing one must not clear another. A restriction layer can
restore base free space when a runtime blocker is removed, but cannot recover space that was permanently occupied in the
baked SVO after a baked wall is destroyed.

**Why it can win:** cheap changes for a deliberately limited class of runtime objects.

**Where it struggles:** exact carving, arbitrary destruction, and reuse of coarse nodes. Rebuilding on every
modifier-volume movement would lose much of the expected benefit.

**Suitable scope:** begin with explicit blocking/permission semantics only if those solve the intended workload. Do not
expose `DynamicModifiersOnly` as functional until all relevant query operations implement the same semantics. This is an
FNS feature to design, not inherited behavior from Recast.

### D. Reduce the rebuild unit before attempting arbitrary tree mutation

There are two levels of investment:

**Smaller uniform SVO chunks:** retain the current immutable build-and-replace mechanism but use smaller chunks across a
nav dataset. This increases seam and registry overhead while reducing the worst work triggered by a local edit. Try this
first if whole-chunk latency is the limiting factor.

**Separate storage cells from runtime rebuild bricks:** let one streamed package carry multiple smaller SVO payloads.
This separates World Partition packaging efficiency from runtime update granularity. It requires changes to chunk
keys/ownership, serialization, actor-to-payload mapping, and publication. The current chunk object holds one SVO, so
this is not just a tuning setting. [Current chunk storage][fns-chunk]

Only after those options fall short would I investigate retaining intermediate voxel/raster data and rebuilding selected
portions of an SVO. Current assembly collates raster output and regenerates layers, links, boundary patches, and
components. Local occupancy changes can split or merge free regions and alter index-based links, so editing a leaf mask
alone is insufficient. Immutable replacement of an affected unit remains preferable to mutation visible to concurrent
readers. [SVO assembly][fns-assembly] · [Index-based links][fns-links]

**Current constraint:** all resident chunks must share a compatible lattice, including voxel size and cells per chunk.
Arbitrarily mixing large coarse chunks and smaller detailed chunks, or publishing a coarse temporary replacement beside
fine neighbors, is not supported by the existing registry contract. Mixed-resolution navigation would need explicit
cross-resolution query and seam design. [Lattice compatibility][fns-lattice]

**Suitable trigger:** measured rebuild latency or rebuild amplification exceeds the required budget despite sensible
chunk sizes, collision simplification, and scheduling. Do not begin with a general-purpose mutable octree.

### E. Query-driven collision navigation

An alternative backend could populate a sparse voxel/occupancy cache as searches explore, then invalidate cached samples
when geometry changes. It trades up-front generation for query-time discovery and can be attractive when only small
portions of an unpredictable world are ever queried.

This is an architectural alternative, not functionality established by the inspected FNS source. Its difficulties
include collision sampling cost, clearance, scheduling queries across frames, cache validity, repeated work, and poor
reuse for many agents searching overlapping regions. Physics/UObject interactions also need a supported threading
contract.

**Assessment:** reasonable to prototype for a specific highly dynamic workload, but a weak first choice for extending
this plugin. It gives up much of the new chunk architecture's predictable shared representation. The older DoN project
demonstrates interest in this dynamic-navigation problem space, not that this particular proposed cache would outperform
FNS.

## 5. Requirements shared by the viable chunk-based options

### Geometry readiness must precede generation

Navigation demand does not itself load World Partition geometry. The runtime coordinator needs an explicit relationship
with world streaming or the procedural generation system. For a chunk to be buildable, all geometry relevant to its
**expanded gathering bounds** must be ready, including neighboring cells and relevant data layers.

This is a correctness requirement: the current builder represents a region with no rasterized geometry as a free root
node. Missing source geometry must not be interpreted as genuinely empty space. Failed/incomplete capture must remain
distinguishable from a successful empty build. [Empty build behavior][fns-assembly]

Use the existing `CalculateGatherBounds()` rule, which expands by the configured agent radius when enabled and by
`GatherRadius`, rather than inventing a separate padding rule. Readiness needs to cover collision/navigation export
availability, not merely a visible mesh or a loaded nav chunk actor. [Gather bounds][fns-gather-bounds]

Once an immutable input has been captured, a worker need not keep a world cell loaded merely to keep copied triangles
alive. But publication must still verify that the result belongs to the current geometry revision and lifetime. If a
procedural system does not register geometry through Unreal's navigation-relevant export path, it needs an explicit
integration; the scheduler cannot infer that content from rendering alone. Physics-simulating static-mesh components are
currently excluded from FNS geometry selection. [Geometry selection and gathering][fns-gather]

### Budget gathering, building, and publication separately

The current gather task serializes jobs **inside one build instance**, not across all instances or against every engine
update. Strong pointers protect object lifetime; they do not make shared navigation data or arbitrary export delegates
immutable. Before concurrent chunk builds, establish which exporters permit background execution and how shared lazy
data is synchronized. A conservative route is budgeted game-thread capture into owned geometry, with an optimized
asynchronous path only where the source contract supports it.

Limit total work across nav datasets, chunks, and raster lanes. Launching several chunks each with `MaxThreads` raster
lanes can multiply contention and compete with queries, physics, and streaming. Background task priority is helpful, but
does not establish a frame-time bound. Retain cooperative cancellation; ordinary invoker movement should not call a
blocking `CancelAndWait()` on the game thread. Retire canceled work and collect it once finished, using an orderly wait
only where shutdown requires it. [Build dispatch and cancellation][fns-dispatch]

Batch completed replacements into one publication. Currently seam construction scans all resident neighbor pairs and
compares every patch on one face against every patch on the other. Its patch-matching work is proportional to the sum of
those face-pair products, not just the number of rebuilt chunks. Global connected components are also
reconstructed. [Seam construction][fns-seams]

First measure whether batching is enough. If publication exceeds budget, build a candidate snapshot off-thread from
immutable inputs and publish it only if its base revision is still current, or reuse unchanged seam data and rebuild
affected relationships. Deletions can split global connectivity, so a union-only incremental connectivity solution would
be incorrect. Event delivery, repathing, debug rendering, and releasing old snapshots can also contribute to the commit
cost.

### Preserve geometry revision and ownership independently

Each build needs the chunk key, the geometry/settings revision it captured, and a lifetime token identifying the
residency or demand that authorized it. A late completion must not resurrect an evicted chunk or overwrite a newer
result. Chunk snapshot IDs identify published versions; they do not by themselves identify an in-flight geometry
capture's freshness.

Coalesce changes during a build and reschedule once against the latest revision. If continuous edits prevent any current
build from finishing, apply the chosen unavailable/obstacle policy rather than repeatedly publishing known-obsolete
output. Overload must produce backpressure, not an unlimited queue.

For baked-plus-runtime data, distinguish the current visible payload from its base source and its residency owner. The
present registry protects detach by comparing payload identity. After a runtime replacement, unloading the original
baked chunk will therefore not automatically mean “remove whatever now occupies this key.” Conversely, later attaching
that baked chunk must not overwrite the runtime result just because it arrived last. These behaviors need an explicit
ownership and precedence rule. [Attach and detach][fns-attach]

Runtime state must also survive eviction correctly. It is acceptable to regenerate after reloading, but a cached baked
or runtime payload is usable only if it matches the current world changes and build settings. Persist authoritative
gameplay/world changes first; a serialized runtime navigation cache is an optional acceleration, not the source of
truth. Do not write runtime results back into cooked chunk packages.

### Decide what agents may use during regeneration

Keeping the old snapshot available avoids memory races, but the geometry may already have changed. There are three
credible policies:

| Policy                                                                       | Benefit                               | Consequence                                                           |
|------------------------------------------------------------------------------|---------------------------------------|-----------------------------------------------------------------------|
| Temporarily make affected chunks unavailable                                 | Simplest conservative contract        | Agents may wait or route around a larger area                         |
| Keep old topology with immediate conservative blocker checks                 | Better continuity for added obstacles | Requires consistent checks across all query and movement paths        |
| Continue using old routes with movement collision/avoidance and replan later | Low navigation disruption             | Allows stale routes and cannot promise immediate topology correctness |

For a first implementation I would evaluate temporary unavailability for geometry additions/uncertain changes. For
verified geometry removal alone, old blocked data can remain conservatively restrictive until the replacement is ready,
assuming bounds and build settings have not also changed. This asymmetry can preserve useful coverage without declaring
newly occupied space safe.

Rebuild a small set of neighboring chunks together when one change affects their shared clearance boundary. Either
publish the related replacements together or keep the affected transitions unavailable until both sides represent the
change.

At publication, invalidate active paths whose traversed chunk versions changed and schedule bounded repathing. At async
result delivery, reject or retry a path built from obsolete geometry even if the original computation completed safely.
Record every chunk crossed by each final segment, including any-angle shortcuts and later smoothing. A returned result
must not become silently valid merely because the old snapshot still exists in memory.

### Provide availability separately from pathfinding failure

The caller needs to distinguish missing source geometry, queued/building navigation, failed generation, out-of-scope
positions, and a genuine disconnected route. The existing query reasons are a useful starting point, but their endpoint
ambiguity should be resolved before automatic rebuild/retry behavior relies on them.

A practical public surface is a bounded request for navigation coverage or a dirty-region notification, a way to inspect
readiness, and a completion/change event. The internal names and API shape remain a design choice. No query worker
should synchronously load world cells or wait for generation.

## 6. Performance model and tuning

The important limit is the **rate at which distinct dirty/new regions become ready**, not total world size or thread
count in isolation.

For a spherical invoker of radius `R` and cubic navigation chunks of side `L`, a useful volume estimate is:

`N ≈ (4π/3) × (R/L)^3`

This is an approximation to covered volume divided by chunk volume; actual sphere-intersecting chunk counts are larger
near the boundary and strongly quantized when `R` is small relative to `L`. Doubling radius approaches eight times the
coverage in a genuinely volumetric world. The union of overlapping invokers matters, not the sum of their individual
counts. Mostly thin flight layers can behave differently.

At constant speed `v`, an ideal isolated moving sphere sweeps approximately `πR²v` of new volume per second. Dividing by
`L³` estimates new chunk demand before quantization, overlap, retention, revisits, and geometry changes. This is a
planning model, not a benchmark of FNS.

Let `λ` be admitted distinct chunk builds per second and `μ` be sustainable completion throughput after reserving the
rest of the game's CPU budget. Sustained operation requires `λ < μ` with headroom for bursts; average build speed alone
is insufficient if publication or geometry capture is the bottleneck.

Generation lookahead should satisfy a conservative timing constraint:

`Rgeneration − Rneeded ≥ vmax × Tready,p99 + spatial margin`

Here `Rneeded` is the region that must already be usable for movement/planning, and `Tready,p99` includes invoker update
delay, geometry loading/export readiness, queueing, gathering, building, and publication. The spatial margin covers
chunk selection, uncertainty, and movement needs. This does not solve teleports or guarantee that a detouring global
route lies inside the sphere. Teleports need explicit prewarming or a wait state.

Measure memory as:

`resident payloads + old payloads retained by queries + build inputs/scratch + candidate snapshots + optional cache`

Eviction does not instantly release chunks held by running searches. A sustainable design must bound outstanding
queries, build concurrency, retained revisions, and cache size together.

Tuning priorities are:

1. Choose the coarsest voxel resolution that still preserves required passages and clearance.
2. Sweep chunk side length independently while keeping comparable effective voxel resolution. Smaller chunks reduce
   local rebuild cost but increase halos, seams, metadata, and repeated capture.
3. Use simpler navigation collision and omit objects that need not change topology.
4. Deduplicate invokers and dirty regions, prioritize near-term movement needs, and retain results long enough to avoid
   churn.
5. Optimize the stage that actually dominates, including game-thread publication.

Epic recommends similar precision, collision, and tile-size trade-offs for Recast. Its numeric tile-size recommendations
should **not** be transplanted to a 3D SVO without
measurement. [Epic's generation optimization guide](https://dev.epicgames.com/documentation/unreal-engine/optimizing-navigation-mesh-generation-speed-in-unreal-engine)

Fast-moving agents should generally be handled through local avoidance/collision, with stationary or sufficiently
persistent structural changes triggering topology updates. This keeps generation useful instead of turning it into a
delayed physics simulation. The movement layer must still stop or wait safely when navigation cannot keep up.

## 7. Suggested evaluation sequence

This sequence leaves the architecture decision open while making the first experiment informative.

| Stage                                        | Smallest useful result                                                                                                         | Evidence needed before expanding                                                                                              |
|----------------------------------------------|--------------------------------------------------------------------------------------------------------------------------------|-------------------------------------------------------------------------------------------------------------------------------|
| **1. One selective replacement**             | In a small fully loaded fixture, explicitly dirty one bounded region, rebuild its affected chunk set, and publish replacements | Added and removed geometry change routes; unrelated chunk IDs remain stable; old results are rejected; no partial unsafe seam |
| **2. Automatic dirty events and budgets**    | Route Unreal dirty notifications to a coalescing per-key queue                                                                 | Old/new bounds and halos correct; no unbounded backlog; gather/build/publication timings visible                              |
| **3. One invoker from an empty registry**    | Generate and retain local chunks while an invoker moves                                                                        | Correct XYZ coverage, hysteresis, readiness, no phantom free space, safe waiting at the frontier                              |
| **4. Streaming and baked coexistence**       | Combine runtime replacements with real World Partition load/unload                                                             | Source readiness, base/runtime precedence, cancellation, data layers, and reload behavior correct                             |
| **5. Stress and choose the next investment** | Many invokers, bursts of changes, and sustained traversal                                                                      | Decide from measurements whether whole chunks suffice, smaller chunks are needed, or publication/gathering dominates          |

Stage 1 should use the existing bounded builder and immutable registry model. A conservative initial scheduler can have
one active chunk build, using existing raster parallelism, and a batched commit. Increasing concurrency is an
optimization after capture correctness and memory bounds are established.

The benchmark matrix should include empty/open space, dense small geometry, landscape, instanced geometry, a change
crossing a chunk boundary, repeated passage opening/closing, a large affected object, overlapping and disjoint invokers,
fast movement, and teleportation. Include changes and unloads during capture, building, search, and result delivery.

Record p50/p95/p99 end-to-end readiness, game-thread capture/commit time, raster/assembly time, triangles captured,
boundary-patch counts, dirty-to-built amplification, queue age, canceled/discarded work, path retries, and peak memory
including retired snapshots. Test with navigation debug drawing both disabled and enabled so visualization cost is
identifiable.

Acceptance needs packaged runtime tests, streaming/data-layer fixtures, and a dedicated-server scenario if server AI is
supported. For multiplayer, the authority that plans AI needs the required collision and navigation residency; client
visibility is not proof of server readiness. Nav snapshot IDs are local runtime identities, not network-stable IDs.
Navigation data need not be replicated merely because actor movement is replicated.

There is no defensible universal millisecond target without a target platform, frame budget, density, resolution, flight
speed, and active-area requirement. Set those budgets before declaring the prototype performant. Compile and automation
success will remain narrower evidence than those fixtures.

## 8. Decision guidance

- **For an authored World Partition game with occasional structural changes:** evaluate **A**, then add **B** to limit
  runtime work near active simulation. Keep static streaming valuable.
- **For a procedural world with no useful bake:** evaluate **B** using the same selective build/replacement pipeline.
  Make readiness and coverage limits part of the public behavior from the outset.
- **For mostly stable space with temporary restrictions:** consider **C**, after deciding whether conservative
  whole-node blocking is acceptable or accurate local refinement is required.
- **For frequent small edits that miss latency targets:** try smaller uniform chunks, then **D** if storage and rebuild
  granularity genuinely need separation.
- **For rapidly moving crowds or obstacles:** add movement avoidance/collision; rebuilding navigation alone is unlikely
  to meet their response times.
- **For highly dynamic query-local problems where shared SVO generation has poor reuse:** investigate **E** as an
  explicitly separate experiment.

The most consequential decisions for the owner are the first target workload, the acceptable behavior while a region is
rebuilding, whether distant destinations must work outside active coverage, and whether standard invoker compatibility
must work without `UFlyingNavigationSystem`. Once those are settled, the current architecture supports a small vertical
slice that can answer the performance question with measurements.

## Source index

Local links refer to the inspected working tree and installed engine; line numbers can move as development continues.
External links are primary sources accessed for this report.

[fns-build-header]: P:/FlyingNavSystem/FlyingNavSystemNav3D/Plugins/FlyingNavSystem/Source/FlyingNavSystem/Public/Build/FlyingSVOBuildInstance.h:51
[fns-dispatch]: P:/FlyingNavSystem/FlyingNavSystemNav3D/Plugins/FlyingNavSystem/Source/FlyingNavSystem/Private/Build/FlyingSVOBuildInstance.cpp:1317
[fns-dirty]: P:/FlyingNavSystem/FlyingNavSystemNav3D/Plugins/FlyingNavSystem/Source/FlyingNavSystem/Private/Build/FlyingNavigationDataGenerator.cpp:257
[fns-plan]: P:/FlyingNavSystem/FlyingNavSystemNav3D/Plugins/FlyingNavSystem/Source/FlyingNavSystem/Private/Build/FlyingNavigationDataGenerator.cpp:81
[fns-support]: P:/FlyingNavSystem/FlyingNavSystemNav3D/Plugins/FlyingNavSystem/Source/FlyingNavSystem/Private/NavData/FlyingNavigationData.cpp:964
[fns-publish]: P:/FlyingNavSystem/FlyingNavSystemNav3D/Plugins/FlyingNavSystem/Source/FlyingNavSystem/Private/NavData/FlyingNavigationChunkRegistry.cpp:585
[fns-streaming]: P:/FlyingNavSystem/FlyingNavSystemNav3D/Plugins/FlyingNavSystem/Source/FlyingNavSystem/Private/NavData/FlyingNavigationData.cpp:1337
[fns-finished]: P:/FlyingNavSystem/FlyingNavSystemNav3D/Plugins/FlyingNavSystem/Source/FlyingNavSystem/Private/NavData/FlyingNavigationData.cpp:1588
[fns-results]: P:/FlyingNavSystem/FlyingNavSystemNav3D/Plugins/FlyingNavSystem/Source/FlyingNavSystem/Private/FlyingNavigationSystem.cpp:271
[fns-resolve]: P:/FlyingNavSystem/FlyingNavSystemNav3D/Plugins/FlyingNavSystem/Source/FlyingNavSystem/Private/Query/MultiSVOGraph.cpp:221
[fns-path]: P:/FlyingNavSystem/FlyingNavSystemNav3D/Plugins/FlyingNavSystem/Source/FlyingNavSystem/Private/Query/MultiSVOGraph.cpp:406
[fns-chunk]: P:/FlyingNavSystem/FlyingNavSystemNav3D/Plugins/FlyingNavSystem/Source/FlyingNavSystem/Public/NavData/FlyingNavigationDataChunk.h:47
[fns-assembly]: P:/FlyingNavSystem/FlyingNavSystemNav3D/Plugins/FlyingNavSystem/Source/FlyingNavSystem/Private/Build/FlyingSVOBuildInstance.cpp:1428
[fns-links]: P:/FlyingNavSystem/FlyingNavSystemNav3D/Plugins/FlyingNavSystem/Source/FlyingNavSystem/Public/SVO/SVOLink.h:42
[fns-lattice]: P:/FlyingNavSystem/FlyingNavSystemNav3D/Plugins/FlyingNavSystem/Source/FlyingNavSystem/Private/NavData/FlyingNavigationChunkRegistry.cpp:49
[fns-gather-bounds]: P:/FlyingNavSystem/FlyingNavSystemNav3D/Plugins/FlyingNavSystem/Source/FlyingNavSystem/Private/Build/FlyingSVOBuildInstance.cpp:331
[fns-gather]: P:/FlyingNavSystem/FlyingNavSystemNav3D/Plugins/FlyingNavSystem/Source/FlyingNavSystem/Private/Build/FlyingSVOBuildInstance.cpp:527
[fns-seams]: P:/FlyingNavSystem/FlyingNavSystemNav3D/Plugins/FlyingNavSystem/Source/FlyingNavSystem/Private/NavData/FlyingNavigationChunkRegistry.cpp:867
[fns-attach]: P:/FlyingNavSystem/FlyingNavSystemNav3D/Plugins/FlyingNavSystem/Source/FlyingNavSystem/Private/NavData/FlyingNavigationChunkRegistry.cpp:262
[ue-invoker]: <C:/Program Files/Epic
Games/UE_5.8/Engine/Source/Runtime/NavigationSystem/Public/NavigationInvokerComponent.h:16>
[ue-invoker-dispatch]: <C:/Program Files/Epic
Games/UE_5.8/Engine/Source/Runtime/NavigationSystem/Private/NavigationSystem.cpp:6169>
[ue-invoker-hook]: <C:/Program Files/Epic Games/UE_5.8/Engine/Source/Runtime/NavigationSystem/Public/NavigationSystem.h:
474>
[ue-invoker-input]: <C:/Program Files/Epic
Games/UE_5.8/Engine/Source/Runtime/NavigationSystem/Public/NavigationSystem.h:836>
[ue-invoker-update]: <C:/Program Files/Epic
Games/UE_5.8/Engine/Source/Runtime/NavigationSystem/Private/NavigationSystem.cpp:6019>
[ue-wp-mode]: <C:/Program Files/Epic Games/UE_5.8/Engine/Source/Runtime/NavigationSystem/Private/NavigationSystem.cpp:
1528>
[ue-wp-dirty]: <C:/Program Files/Epic
Games/UE_5.8/Engine/Source/Runtime/NavigationSystem/Private/NavigationDirtyAreasController.cpp:135>
[ue-build-tick]: <C:/Program Files/Epic
Games/UE_5.8/Engine/Source/Runtime/NavigationSystem/Private/NavMesh/RecastNavMeshGenerator.cpp:5890>
