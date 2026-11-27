The target architecture should remain deliberately simple: one resident chunk owns one SVO, one compact descriptor array, one GPU buffer, and one instanced draw. There are no draw ranges, renderer managers, per-chunk components, or pooled allocators in the initial design.

This plan targets the current scaffold in `P:\FlyingNavSystem\FlyingNavSystemNav3D`; the `_AI` checkout is used only as a reference for the legacy rendering semantics. No code was changed.

# 1. Architectural target

```mermaid
flowchart LR
    subgraph GT["Game thread"]
        Registry["Chunk registry<br/>Key -> current snapshot and SVO"]
        Component["UOctreeRenderingComponent<br/>expected IDs, bounds, settings"]
    end

    subgraph Worker["Worker threads"]
        Builder["BuildFlyingOctreeRenderData<br/>flat SVO scans -> 16-byte descriptors"]
    end

    subgraph RT["Render thread"]
        Proxy["FFlyingOctreeSceneProxy<br/>Key -> chunk resource"]
        Buffers["One structured buffer per chunk"]
        VF["Shared unit cube + custom vertex factory"]
    end

    Registry -->|"reconcile immutable snapshot"| Component
    Component -->|"new or replaced chunk"| Builder
    Builder -->|"full ID validated on game thread"| Component
    Component -->|"upsert/remove delta"| Proxy
    Proxy --> Buffers
    VF -->|"one instanced draw per visible chunk"| Proxy
```

The compact data contract already supports this:

- `FFlyingOctreeBoxRenderInstance` is one 16-byte GPU load: local float center plus packed scale and blocked state.
- `FFlyingOctreeChunkRenderData` contains one `Boxes` array for the chunk.
- The full `{Key, ChunkSnapshotID}` identifies a particular incarnation of that chunk.
- Replacing a chunk creates a new snapshot ID; it does not add a second octree to the chunk.

These contracts are visible in [FlyingOctreeRenderData.h](P:/FlyingNavSystem/FlyingNavSystemNav3D/Plugins/FlyingNavSystem/Source/FlyingNavSystem/Private/FlyingOctreeRenderData.h:10) and [FlyingNavigationChunkRegistry.h](P:/FlyingNavSystem/FlyingNavSystemNav3D/Plugins/FlyingNavSystem/Source/FlyingNavSystem/Public/FlyingNavigationChunkRegistry.h:39).

# 2. Core invariants

1. One chunk key has at most one current SVO.
2. Chunk key identifies the slot; full snapshot ID identifies its current contents.
3. `BuildFlyingOctreeRenderData` is a pure CPU conversion with no UObject or RHI access.
4. Streamed SVO snapshots are immutable inputs held alive by strong references.
5. The render thread never dereferences SVO data, the registry, the component, or any other UObject.
6. Descriptor centers are chunk-local floats. World/chunk origins remain double precision.
7. Settings that change which boxes exist cause rebuilding; visual style settings do not.
8. Routine streaming updates eventually touch only the changed chunk.
9. Monolithic rendering remains supported, but initially remains synchronous under `SVODataLock`.
10. Subchunks, draw ranges, GPU culling, compute expansion, and shared buffer allocators are deferred until measured.

# 3. Runtime responsibilities

| Type | Thread | Responsibility |
|---|---|---|
| `FFlyingNavigationChunkRegistry` | Game | Publishes the current one-SVO-per-key snapshot |
| `FFlyingOctreeBoxRenderInstance` | Plain data | 16-byte GPU descriptor |
| `FFlyingOctreeChunkRenderData` | Worker → Game | Immutable-by-convention CPU payload for one chunk |
| `UOctreeRenderingComponent` | Game | Reconciles snapshot IDs, owns expected/ready state and component bounds |
| `FFlyingOctreeSceneProxy` | Render | Owns the render-resource map, culls chunks and submits draws |
| `FFlyingOctreeChunkRenderResource` | Render | Descriptor buffer/SRV, transform, bounds and exact snapshot ID |
| `FFlyingOctreeVertexFactory` | Render/shader | Fetches descriptors using instance ID and expands the shared cube |
| `M_Wireframe` | Material | Draws the existing UV-based box borders and consumes vertex color |

Keep the proxy and chunk-resource classes private to the rendering implementation. There is no need for a public renderer subsystem or another module.

# 4. Compact descriptor generation

The SVO is already flattened into `LeafLayer` and sequential normal-layer arrays at [FlyingNavSystemTypes.h](P:/FlyingNavSystem/FlyingNavSystemNav3D/Plugins/FlyingNavSystem/Source/FlyingNavSystem/Public/FlyingNavSystemTypes.h:892). A recursive tree walk would add pointer chasing without gaining anything.

## Recommended traversal

Use two sequential passes.

### Count pass

Determine the exact capacity without Morton decoding:

- Completely free leaf: add one if drawing nodes.
- Non-free leaf:
  - add 64 if drawing all subnodes;
  - otherwise add `FMath::CountBits64(VoxelGrid)`.
- Normal layers: add one for every childless node if drawing nodes.

Then call `Boxes.Reserve(ExactCount)`. Ordinary `Add` is sufficient initially; `SetNumUninitialized` and indexed writes should wait for profiling.

### Emission pass: leaves

Iterate logical layer-one parents:

1. Skip parents without children.
2. Decode the parent position once.
3. Derive its eight leaf positions from precomputed child offsets.
4. Read the eight contiguous leaves beginning at `FirstChild`.
5. For mixed or blocked leaves:
   - all-subnodes mode: iterate 0–63;
   - blocked-only mode: iterate set bits using `CountTrailingZeros64` and `Mask &= Mask - 1`.
6. Use a static 64-entry table of subnode offsets rather than decoding each small Morton coordinate repeatedly.

### Emission pass: normal layers

For each normal layer:

1. Cache the layer side length and offset.
2. Scan the node array sequentially.
3. Check `bHasChildren` before decoding its Morton coordinate.
4. Emit childless nodes only.

Do not use `RunOnAllChildlessNodes`: its pathfinding semantics omit blocked nodes and blocked leaves, which does not match rendering.

### Encoding

| Instance | Scale code | Blocked |
|---|---:|---:|
| Subnode | `0` | occupancy bit |
| Free leaf | `1` | false |
| Normal layer `L` | `L + 1` | `Node.bBlocked` |

The shader decodes half extent as:

- code `0`: `VoxelSize * 0.5`
- code `N > 0`: `VoxelSize * 2^N`

Calculate positions in double precision and subtract the chunk origin before casting:

```cpp
LocalCenter = FVector3f(WorldCenter - RenderData.Origin);
```

Never cast the world position to float first.

## Settings correction

`NodeMargin` should move out of `FFlyingOctreeRenderBuildSettings`. It changes only box size, not descriptor membership. Keeping it in build settings would unnecessarily traverse and upload every chunk whenever margin changes.

Build settings:

- `bDrawNodes`
- `bDrawSubNodes`
- `bDrawOnlyOverlappedSubNodes`

Render style:

- `NodeMargin`
- `WireThickness`
- blocked color and free-node palette

## Empty-space SVO

Empty SVOs must be handled before normal traversal because their synthetic root has no initialized Morton code.

This does not require a placeholder class or draw range. Choose one explicit visual contract:

- Return no boxes; or
- When node drawing is enabled, emit one ordinary free box covering the chunk, with its scale derived from `SideLength / VoxelSize`.

# 5. Direct instancing render path

A custom vertex factory is the right implementation. `FInstancedStaticMeshVertexFactory` carries transform rows and other ISM data, defeating the 16-byte descriptor.

## Shared geometry

Reuse the existing topology:

- 12 vertices containing unit-cube position and face UV.
- 36 `uint16` indices.
- `PT_TriangleList`, 12 primitives.

The duplicated vertices are necessary for the current UV-based wireframe material. The legacy renderer currently duplicates this geometry for every box at [OctreeRenderingComponent.cpp](P:/FlyingNavSystem/FlyingNavSystemNav3D_AI/Plugins/FlyingNavSystem/Source/FlyingNavSystem/Private/OctreeRenderingComponent.cpp:551).

## Per-chunk GPU state

Each chunk resource contains:

- Full snapshot ID.
- Structured descriptor buffer and SRV.
- Instance count.
- Voxel size and node-layer count.
- Chunk-local and world bounds.
- Persistent chunk primitive uniform buffer.

Each visible chunk submits:

```text
NumPrimitives = 12
NumInstances  = Boxes.Num()
FirstIndex    = 0
MinVertex     = 0
MaxVertex     = 11
```

The descriptor SRV and chunk parameters are bound through `FMeshBatchElement::UserData`. This allows the unit cube and vertex factory to be shared across every chunk. UE 5.8’s vector-field renderer demonstrates this pattern at [VectorFieldVisualization.cpp](<C:/Program Files/Epic Games/UE_5.8/Engine/Source/Runtime/Engine/Private/VectorFieldVisualization.cpp:144>).

## Vertex shader work

For each hardware instance:

1. Obtain the stereo-aware instance ID.
2. Load the 16-byte descriptor.
3. Decode scale and blocked state.
4. Compute half extent and clamp the margin so it cannot invert the box.
5. Expand the unit-cube vertex around `LocalCenter`.
6. Produce vertex color from scale/blocked state.
7. Transform through UE’s primitive transform and translated-world helpers.

Do not manually subtract camera world position. The chunk primitive transform should let Unreal’s LWC shader helpers perform the high/low precision conversion.

## Material and shader registration

The first shader spike must establish this contract before streaming work:

- Add `Shaders/Private/FlyingOctreeVertexFactory.ush`.
- Register `FFlyingOctreeVertexFactory`.
- Map the plugin shader directory during module startup.
- Move the runtime module loading phase from `Default` to `PostConfigInit`.
- Keep `RHI` and `RenderCore` private; add `Projects` only if shader mapping uses `IPluginManager`.
- Mark `M_Wireframe` with the selected material usage flag and restrict the VF permutation to that flag and supported desktop feature levels.

No new rendering module is warranted.

# 6. Large-world transforms and bounds

Use three coordinate spaces explicitly:

1. SVO/build coordinates: double-precision world space.
2. Descriptor coordinates: float chunk-local space.
3. Draw coordinates: double chunk-to-world or chunk-to-component transform.

At commit time, turn `RenderData.Origin` into the per-chunk primitive transform. The descriptors never change when the world origin shifts.

The component’s bounds must be the union of resident chunk bounds. The current `GetFlyingBounds()` only sees monolithic `SVOData`, so it is insufficient for streamed rendering at [FlyingNavigationData.cpp](P:/FlyingNavSystem/FlyingNavSystemNav3D/Plugins/FlyingNavSystem/Source/FlyingNavSystem/Private/FlyingNavigationData.cpp:1383).

One component with aggregate bounds will be coarse across a large world. Therefore the proxy must also test every chunk bound against each view frustum before emitting its mesh batch. Do no per-box CPU culling.

World-origin rebasing needs one prerequisite decision: the current streamed registry does not publish an accumulated world offset. Either add that to the snapshot, as the richer `_AI` registry does, or provide the component with an equivalent authoritative effective origin. The renderer should not infer it from unrelated actor state.

# 7. Streaming update contract

Add one game-thread entry point conceptually equivalent to:

```text
SynchronizeResidentChunks(CurrentSnapshot)
```

Call it after the existing central attach and detach operations at [FlyingNavigationData.cpp](P:/FlyingNavSystem/FlyingNavSystemNav3D/Plugins/FlyingNavSystem/Source/FlyingNavSystem/Private/FlyingNavigationData.cpp:1373), and when the component registers or becomes drawable.

For each snapshot:

- Key absent from new snapshot: remove and invalidate pending work.
- Same key and same full ID: retain existing data.
- Same key and different full ID: replace that chunk.
- New key: build that chunk.

Compare individual full IDs, not the identity of the entire published snapshot. An unrelated chunk attaching must not invalidate an otherwise current build.

Recommended replacement policy:

- Replace: keep the old resource visible until the new resource is ready.
- Detach: remove immediately.

# 8. Implementation milestones

## Milestone 0 — Contract and baseline

Work:

- Record representative legacy descriptor/box counts and screenshots.
- Decide empty-space rendering.
- Confirm palette and margin semantics.
- Define measurements: build time, upload bytes, CPU/GPU memory, draw count, render-thread submission time and GPU time.

Exit gate:

- Visual membership rules are written down.
- Current scaffold still builds.
- No shader or streaming implementation begins with unresolved descriptor semantics.

## Milestone 1 — Complete the compact CPU builder

Work:

- Move `NodeMargin` to render style.
- Implement the exact-count and linear-emission passes.
- Add empty-space handling.
- Produce chunk-local centers.
- Add focused automation tests.

Tests:

- Invalid input and disabled categories.
- Empty-space contract.
- Free, mixed and completely blocked leaves.
- Blocked and unblocked childless normal nodes.
- Parent nodes never emitted.
- Overlapped-only versus all-subnodes counts.
- Count pass equals emitted count.
- Very large chunk origin retains accurate local centers.
- Maximum scale fits the packed mask.

Exit gate:

- Builder is deterministic and has no UObject/RHI dependencies.
- Tests pass.
- Forced non-unity module compile and full editor build pass.

## Milestone 2 — Shader-contract vertical slice

Work:

- Add shader mapping and the custom VF.
- Render one hard-coded descriptor at the origin.
- Bind the existing wireframe material.
- Replace the hard-coded descriptor with one builder payload.
- Validate scale codes, blocked color, margin and thickness.
- Test the same chunk near the origin and at a very large coordinate.

Temporary limitation:

- Proxy recreation and full upload are acceptable here.

Exit gate:

- Custom shaders compile under D3D12/SM6.
- One generated chunk renders correctly in the editor and PIE.
- LWC alignment remains stable as the camera crosses large-world tiles.
- Validation includes a real RHI; `-NullRHI` is insufficient.

## Milestone 3 — Multi-chunk correctness

Work:

- Add snapshot reconciliation to the component.
- Create one buffer and draw per resident chunk.
- Connect central attach/detach operations.
- Union chunk bounds in `CalcBounds`.
- Add per-view chunk-frustum culling.
- Preserve monolithic mode by building synchronously under `SVODataLock`.
- Establish world-origin offset handling.
- Initially recreate the full proxy after residency changes.

Exit gate:

- Two or more chunks render simultaneously.
- Replace leaves exactly one resource for that key.
- Detach removes the correct chunk.
- Component bounds expand and contract with residency.
- Visible draw count equals visible non-empty chunk count.

## Milestone 4 — Incremental render-thread updates

Work:

- Add component-owned expected and ready maps keyed by chunk key.
- Override `SendRenderDynamicData_Concurrent`.
- Send small batches of upserts and removals to the proxy.
- Let the proxy create, swap and release individual chunk resources.
- Move style updates through uniforms/material state.
- Stop using `MarkRenderStateDirty()` for normal attach/replace/detach.

Exit gate:

- Replacing one chunk uploads only that chunk.
- Attaching or detaching does not recreate the proxy.
- GPU resources return to baseline after detach and component teardown.
- Material, margin and thickness changes do not rebuild descriptors.

## Milestone 5 — Asynchronous streamed descriptor building

Work:

- Launch one sequential build task per changed streamed chunk.
- Capture only the chunk snapshot, plain settings and settings generation.
- Return through a weak component reference to the game thread.
- Accept a result only if:
  - the component still exists and is registered;
  - settings generation still matches;
  - the key is still expected;
  - its full snapshot ID still matches.

Keep monolithic building synchronous until monolithic SVO publication becomes immutable. A thread-safe shared pointer protects its reference count, not an SVO that another thread clears in place.

Do not parallelize inside one SVO or add cancellation initially.

Exit gate:

- Old replacement finishing late is discarded.
- Detach-before-completion produces no upload.
- Unrelated chunk changes do not cancel current work.
- Unregister with outstanding jobs cannot access destroyed UObjects.

## Milestone 6 — Performance and release hardening

Work:

- Add descriptor count, CPU/GPU bytes, build time, upload time, visible chunks and draw-call stats.
- Stress repeated attach/replace/detach.
- Test editor viewport, PIE, game-world drawing and world-origin rebasing.
- Compile and render on D3D12, Vulkan and Metal.
- Measure hidden-renderer memory before adding show-flag-driven resource eviction.
- Measure per-chunk RHI allocation overhead before considering pooling.
- Measure proxy-wide occlusion inefficiency before introducing subchunks.

Exit gate:

- GPU descriptor allocation is exactly 16 bytes per box plus normal buffer alignment.
- Routine updates are proportional to the changed chunk.
- No leaked resources or stale-chunk flashes after detach.
- Performance results establish whether direct compact instancing is sufficient.

# 9. Explicitly deferred architecture

Do not add these during the direct-instancing implementation:

- Draw-range structures.
- Multiple octree payloads per chunk.
- Per-chunk UObjects/components.
- Shared-buffer allocation and compaction.
- Subchunk spatial bins.
- GPU instance culling or indirect draws.
- Compute-generated vertex buffers.
- Connected-component coloring.
- Neighbor connections.

The 16-byte descriptor remains a useful input format if a later compute path is justified. The decision should be based on measured failure:

- Excessive small-buffer/RHI overhead → consider pooled allocation.
- Too many boxes survive chunk culling → consider spatial subchunks or GPU culling.
- Vertex-stage under-utilization remains the bottleneck → compare compute-expanded chunk meshes.
- CPU descriptor generation is expensive → first optimize scheduling and retention; the traversal itself is already linear.

The recommended immediate sequence is Milestone 0 followed by the CPU builder. The shader-registration spike should start only after descriptor semantics and tests are stable.
