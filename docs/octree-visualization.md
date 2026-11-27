# Octree visualization in packaged builds

The octree renderer is enabled in Editor targets and compiled out by default in
Game/Client/Server targets. To opt in, add this to FlyingNavSystem.Build.cs:

    PublicDefinitions.Add("WITH_FLYING_OCTREE_RENDERING=1");

Rebuild the plugin and consuming modules, then cook/package again. Use the same
definition for the editor that cooks the visualization material. Do not enable
the renderer for dedicated-server targets.

On the FlyingNavigationData actor, enable drawing and "Allow Drawing In Game
World" before saving the map. Packaged builds use these actor settings instead
of the engine Navigation show flag (which is unavailable in Shipping).
After this opt-in, the Blueprint function SetDrawingEnabled toggles drawing at
runtime, and the FlyingNav.Draw [0|1] console command does the same for every
Flying navigation data in the world.

Disabling the macro excludes descriptor generation, the scene proxy, vertex
factory, GPU resources, shader registration, and runtime material loading.
An inert reflected component class remains for Unreal Header Tool compatibility.
This is a code switch; it does not strip previously cooked material assets.

Validation: build the Editor target with the default, then the Game target with
the macro omitted and with =1. In an opted-in packaged build (including Shipping),
load a saved octree, toggle drawing, and rebuild/stream chunks to check updates.
