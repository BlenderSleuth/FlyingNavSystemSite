# Octree Visualization

You can draw the octree's voxels to see what your navigation looks like in the editor, while playing in the editor, and (with a little setup) in packaged builds.

## In the editor

Once the navigation is built, press `P` in the viewport (or turn on `Show->Navigation`) to see it. Press `P` again to hide it.

If nothing shows, tick `Enable Drawing` on the `FlyingNavigationData` actor. With more than one agent, Unreal only turns it on for the navigation data of the `Default Agent Name`, and it isn't saved with the level, so you'll need to tick it again each time you open the level. `Alt+N` in the viewport cycles which navigation data is drawn.

By default you see the blocked voxels, drawn in red, which are the ones that overlap geometry:

![The blocked voxels drawn in red around the Third Person template level](images/quickstart/07-octree-built.png)

Free voxels and nodes are drawn in green, if you turn on the options that show them. All the drawing options are in the `Display` category of the navigation data: see [Display](usage.md#display).

Changing a `Display` setting, or rebuilding, redraws the octree on the game thread, which can lag with a small `Max Detail Size`. Try out the settings with a larger detail size first. See [Limitations](limitations.md#viewport-performance).

## In PIE and in game

Drawing is off by default when you play. To see the octree in PIE:

1. Tick `Allow Drawing In Game World` on the `FlyingNavigationData` actor.
2. While playing, turn on drawing with `FlyingNav.Draw 1` in the console, or the [Set Drawing Enabled](#runtime-toggle) node.
3. Show navigation with `show Navigation` in the console.

The `Navigation` show flag only matters in the editor and PIE. Packaged builds ignore it.

## Turning drawing on and off while the game runs {#runtime-toggle}

The [Set Drawing Enabled](blueprint-nodes.md#set-drawing-enabled) node turns drawing on or off for one navigation data. The `FlyingNav.Draw` console command does it for every Flying navigation data in the world: `FlyingNav.Draw 1` turns it on, `FlyingNav.Draw 0` turns it off, and `FlyingNav.Draw` on its own toggles it.

Both only draw if `Allow Drawing In Game World` is ticked, and in a packaged build, if drawing is [built into the plugin](#packaged-builds).

## In packaged builds {#packaged-builds}

Drawing is left out of packaged builds by default, so it doesn't cost anything in your exported game. To include it, you need to build the plugin yourself with octree drawing compiled in:

1. In a C++ project, copy the `FlyingNavSystem` plugin folder from where Fab installed it (in your engine's `Engine/Plugins/Marketplace` folder) into your project's `Plugins` folder.
2. Open `Source/FlyingNavSystem/FlyingNavSystem.Build.cs` in that copy, and add this line to the constructor:

    ```csharp
    PublicDefinitions.Add("WITH_FLYING_OCTREE_RENDERING=1");
    ```

3. Rebuild the plugin and your project, then cook and package again. Cook with the same editor build, so the material the renderer uses is cooked alongside it.
4. Tick `Allow Drawing In Game World` on the `FlyingNavigationData` actor and save the level.
5. In the game, turn drawing on with `FlyingNav.Draw 1` or the Set Drawing Enabled node.

This works in Shipping builds too. Don't enable it for dedicated server builds though, because they have nowhere to draw anything.

Without `WITH_FLYING_OCTREE_RENDERING=1` set, none of the drawing code is compiled into your game. It's a code switch, so disabling it again doesn't remove the rendering material from a build that already has it cooked.

## Performance

With drawing enabled, every chunk is drawn whether it's on screen or not. Each chunk that streams in or out redraws every loaded chunk. That's negligible on small maps, but can hitch on very large ones. See [Limitations](limitations.md#viewport-performance).
