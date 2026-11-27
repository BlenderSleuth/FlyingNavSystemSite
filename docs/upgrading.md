# Upgrading from 1.x

2.0 is a big update. Navigation is now built in chunks on a grid that's fixed to the world, which is what makes level streaming and World Partition support possible. The custom `FlyingNavigationSystem` class is gone, and async pathfinding runs through a new scheduler that doesn't need any setup.

For most projects, upgrading means moving a few lines of config and rebuilding your navigation. Please read [Before you open any level](#before-you-open-any-level) before opening your project in 2.0: skipping it can delete the navigation actors from your levels.

## Which version do I get?

Fab picks the version from your engine: 5.7 and 5.8 get 1.x, and 5.9 onwards gets 2.0. Clicking Update in the launcher will never move a project from 1.x to 2.0. The [table on the home page](index.md#which-version-do-i-get) shows where to get prebuilt binaries for each engine version.

<!-- Open: is 1.x source that compiles on 5.9 available on Fab when 2.0 releases? RELEASE_2.0.md lists the 1.x 5.9
     source update under "Later". If not, drop or qualify the "compile 1.x yourself" clause below. -->

!!! warning "Upgrading to Unreal Engine 5.9"

    Upgrading a project to 5.9 also means upgrading to 2.0, unless you compile 1.x for 5.9 yourself in a C++ project.

<!-- Sections still to write, from the approved outline. Sections 8 to 12 of the outline (async pathfinding, pathfinding
     results, query changes, generation changes, removed and moved) go on a separate "What changed in 2.0" page.
     The facts for these are in the plugin repo's git history: Docs/MIGRATION_2_0.md (AI-written; facts only). -->

## Before you open any level

<!-- Warning box first: saving a level too early deletes its navigation actor. The log lines, the editor notification,
     the six config steps. The editor's "Open the migration steps" link lands here, so keep this heading's text. -->

### If a level was already saved without its navigation actor

<!-- Revert from source control; otherwise add a new FlyingNavigationData actor, reapply settings, rebuild. -->

## Do I need to do anything?

<!-- Table: each kind of 1.x project and what to do, linking to each section (on this page or "What changed in 2.0"). -->

## Rebuild and resave every level

<!-- 1.x navigation is discarded on load; the discard popup. -->

## Flying and Recast agents in one project

<!-- Full explanation lives here for now: agent matching by size, Can Fly opt-in (5.8+) vs Preferred Nav Data opt-out,
     Can Fly only set by hand, Blueprint-added movement components, World Partition build order. -->

## Changing agent settings

<!-- RegistrationFailed_AgentNotValid; 2.0 discards the data safely where 1.x crashed; External Actors file on 5.7. -->

## Going back to 1.x

<!-- Delete the plugin, revert levels and config, don't open 2.0-saved levels in 1.x. Prebuilt 1.x is on Fab for 5.7
     and 5.8. -->
