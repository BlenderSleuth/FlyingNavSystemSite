# Multiplayer

Flying navigation follows Unreal's usual rules for navigation in multiplayer games, so if you've set up multiplayer AI with Recast, it works the same way. In short, pathfinding happens on the server.

## AI runs on the server {#server}

By default, navigation only exists on the server. On a client, there's no navigation system, so Flying path requests fail and log `NavSys == nullptr`.

That's fine for AI, because AI Controllers only exist on the server too: `Move To`, behavior trees and the path nodes all run there. To make sure your AI works:

- **Only move AI on the server.** Logic in an AI Controller already runs only there. Anywhere else, like an actor that tells AI where to go, check `Has Authority` first.
- **Let the pawn replicate its movement**, so clients see it fly. Pawns do this by default (`Replicate Movement`).

If a player needs a path, for example to show a route on screen, ask the server for it with a Server RPC, and send the path points back to the client.

## Navigation on clients {#client-side}

If clients need to find paths themselves, turn on `Allow Client Side Navigation` in `Project Settings->Navigation System`. Clients then load the Flying navigation saved with the level, and can find paths the same way the server does.

This is for navigation that's built in the editor and saved (`Runtime Generation` set to `Static`). Navigation isn't sent over the network, so each client only has what it loads from the level.

## Dedicated servers {#dedicated-servers}

A dedicated server loads Flying navigation the same way a game does. With World Partition streaming, it also depends on which cells the server loads:

- **By default, a dedicated server keeps every World Partition cell loaded** (`wp.Runtime.EnableServerStreaming=0`). All the Flying navigation is loaded, so AI on the server can find paths anywhere, but the server needs the memory for all of it.
- **With server streaming on** (`wp.Runtime.EnableServerStreaming=1`, and `wp.Runtime.EnableServerStreamingOut=1` to unload cells again), the server only loads the cells near its streaming sources, like the players. Everywhere else is [unloaded space](level-streaming.md#unloaded-space). AI away from the players needs its own streaming source, such as a `World Partition Streaming Source` component.

Don't build the octree drawing into server builds: see [In packaged builds](octree-visualization.md#packaged-builds). [Runtime rebuilds](runtime-generation.md#rebuilding) run on the server, like the rest of your AI.
