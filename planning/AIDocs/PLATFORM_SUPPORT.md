# FlyingNavSystem 2.x platform support

The plugin's runtime module claims Win64, Mac and Linux (`PlatformAllowList` in `FlyingNavSystem.uplugin`). This file
records what has been verified on Linux and macOS, and how to repeat or extend it.

## Summary

| Check | Linux | macOS |
|---|---|---|
| Game target compiles (Development, Shipping) | 5.7, 5.8: yes, no plugin warnings. 5.9: not built (see below) | To do (owner, on the Mac) |
| Editor target compiles | Not checked: needs a Linux host | To do |
| Automation tests (119) | Not run: the tests module is editor-only | To do |
| Shaders compile (cook) | 5.8: yes, Vulkan, no errors | To do (Metal) |
| Packaged game runs: build, paths, streaming, World Partition | 5.8: yes, headless in WSL | To do |
| Octree drawing | Not run: no Vulkan driver in WSL | To do |
| `#include` letter case | Checked for all platforms (`Tools/check_include_case.py`): none wrong | Covered |

## Linux (done 2026-11-26)

**Toolchain.** All three engines expect `v26_clang-20.1.8-rockylinux8`, which is installed at
`E:\UnrealToolchains\v26_clang-20.1.8-rockylinux8` and set in `LINUX_MULTIARCH_ROOT`.

**Compile.** `RunUAT BuildPlugin -VS2026 -TargetPlatforms=Win64+Linux -Rocket` from the working copy at 8d4e1a9, into
`P:\FlyingNavSystem\Packaged_2_0\<version>-lnx`:

- 5.7 and 5.8: UnrealGame Linux Development and Shipping build with clang 20.1.8, with no plugin warnings.
- 5.9 preview: `BuildPlugin` silently built Win64 only ("Building plugin for target platforms: Win64"). The 5.9
  install has no Linux target support (`Engine/Intermediate/Build/Linux` is missing). To build it, add Linux in the
  Epic launcher: 5.9 > Options > Target Platforms > Linux. Repeat this on the released 5.9.

**Runtime.** A throwaway copy of the MCP project with the current plugin source, `P:\FlyingNavSystem\FNSLinuxTest`,
packaged for Linux on 5.8 (`BuildCookRun -platform=Linux`), cooking all six `FNSTest` maps, with Vulkan shaders and
no cook errors. The staged build was copied into WSL (AlmaLinux 10, glibc 2.39, ext4 so file names are
case-sensitive) and run with `-nullrhi`:

| Run | Result |
|---|---|
| `Lvl_FlyingOrdinary`, Dynamic, saved data, `FNSTest.WatchBuild` | 2 chunks loaded, path found (3 points) |
| Same with `bForceRebuildOnLoad` | 1 generation finished at frame 2, 2 chunks, path found |
| `Lvl_FlyingStreamed`, `FNSTest.StreamedSublevels` | chunks 1, 2, 3, 2, 3 as sublevels stream; paths into B only while B is in |
| `Lvl_FlyingWP`, `FNSTest.Probe` | 12 chunk actors at home, 8 away; the Blueprint scenario's five paths succeed |

No errors, ensures or `LogFlyingNavSystem` warnings, and every run exited normally. These numbers are also the
expected results for the macOS runs below.

Changes made for this (uncommitted): `FlyingNavSystem.uplugin` uses `PlatformAllowList` instead of the deprecated
`WhitelistPlatforms` (still read, through a deprecated fallback, by 5.7 to 5.9). The copy's `.uproject` drops the
editor-only `ModelingToolsEditorMode`, `ModelContextProtocol` and `AllToolsets` plugins, and its `DefaultGame.ini`
drops the `GameFeatureData` scan that depended on them.

**Not verified on Linux:** the editor modules (need a Linux host or a Linux engine build), the automation tests,
drawing with Vulkan, LinuxArm64 (not in `PlatformAllowList`, so not claimed).

## macOS (owner, on the Mac)

macOS is case-insensitive by default, so it will not catch `#include` case mistakes; the include checker covers that.
Run each step for 5.7 and 5.8, and for 5.9 once it is released. Commit the current working copy first, so the Mac
builds the same source (in particular `Config/FilterPlugin.ini` and `PlatformAllowList`).

### 1. Prerequisites

| Engine | Xcode (from the engine's `Apple_SDK.json`) |
|---|---|
| 5.7 | 15.2 recommended; 15.2 to 26.9 accepted |
| 5.8, 5.9 | 26.1.1 recommended; 15.2 to 27.9 accepted |

Install the engines from the Epic launcher; they go to `/Users/Shared/Epic Games/UE_<version>`. Select Xcode with
`sudo xcode-select -s /Applications/Xcode.app` and open it once to accept the licence.

### 2. Build the plugin

```bash
V=5.8
UE="/Users/Shared/Epic Games/UE_$V"
SRC="$HOME/src/FlyingNavSystem"            # the plugin repo checkout
OUT="$HOME/FNSPackaged/$V-mac"             # must be outside $SRC
"$UE/Engine/Build/BatchFiles/RunUAT.sh" BuildPlugin -Plugin="$SRC/FlyingNavSystem.uplugin" -Package="$OUT" \
  -TargetPlatforms=Mac -Rocket 2>&1 | tee "$HOME/fns_buildplugin_${V}_mac.txt"
```

Pass when the log says `Building plugin for target platforms: Mac` and `BUILD SUCCESSFUL`, and this prints nothing:

```bash
grep -E "(warning|error)" "$HOME/fns_buildplugin_${V}_mac.txt" | grep -i flyingnav
```

On failure, the errors to look for are clang-only ones that MSVC accepts, but the Linux clang build already passed,
so expect anything left to be Apple-specific (Objective-C++ headers, arm64).

### 3. Check the architectures

```bash
lipo -info "$OUT/Binaries/Mac/UnrealEditor-FlyingNavSystem.dylib"
find "$OUT/Intermediate/Build/Mac" -name "*.a" -exec lipo -info {} \;
```

Expect `x86_64 arm64` (Intel and Apple Silicon): `BuildPlugin` builds Mac as `arm64+x64` by default
(`BuildPluginCommand.Automation.cs`, `MacDefaultArchitectures`), and `-Architecture_Mac=arm64` would limit it. If only
one architecture appears, the claim of Mac support covers only those Macs.

libmorton uses x86 BMI instructions only when the compiler defines `__BMI2__` or `__AVX2__`, so arm64 uses its
portable code.

### 4. Run the automation tests

A Blueprint-only project with the package in `Plugins`, as on 5.9 for Windows, which also proves a prebuilt package
loads without compiling:

```bash
P="$HOME/FNSMacTest$V"
mkdir -p "$P/Plugins" && cp -R "$OUT" "$P/Plugins/FlyingNavSystem" && rm -rf "$P/Plugins/FlyingNavSystem/Intermediate"
cat > "$P/FNSMacTest.uproject" <<EOF
{ "FileVersion": 3, "EngineAssociation": "$V", "Plugins": [ { "Name": "FlyingNavSystem", "Enabled": true } ] }
EOF
"$UE/Engine/Binaries/Mac/UnrealEditor.app/Contents/MacOS/UnrealEditor" "$P/FNSMacTest.uproject" \
  -ExecCmds="Automation RunTests FlyingNavSystem; Quit" -unattended -nopause -nosplash -nullrhi \
  -abslog="$HOME/fns_mac_tests_$V.log"
grep -c "Result={Success}" "$HOME/fns_mac_tests_$V.log"    # expect 119
grep "Result={Fail" "$HOME/fns_mac_tests_$V.log"            # expect nothing
grep -c "Ensure condition failed" "$HOME/fns_mac_tests_$V.log"   # expect 0
```

### 5. Draw the octree in the editor (Metal)

Open `$P/FNSMacTest.uproject` in the editor. In a new level, add a Nav Mesh Bounds Volume and a cube inside it, then
Build > Build Paths. In the console run `FlyingNav.Draw 1`. Pass when the octree draws with the blocked voxels red
around the cube and free space green, and the Output Log has no shader errors mentioning `FlyingOctree`.

### 6. Package and run a game

Copy `P:\FlyingNavSystem\FNSLinuxTest` to the Mac without `Binaries`, `Intermediate`, `Saved` and
`DerivedDataCache`, replace its `Plugins/FlyingNavSystem` with the committed plugin source, then:

```bash
G="$HOME/FNSMacPkg"
"$UE/Engine/Build/BatchFiles/RunUAT.sh" BuildCookRun -project="$G/FlyingNavSystemMCP.uproject" -noP4 -platform=Mac \
  -clientconfig=Development -build -cook -stage -pak -unattended \
  -map=/Game/FNSTest/Lvl_FlyingOrdinary+/Game/FNSTest/Lvl_FlyingWP+/Game/FNSTest/Lvl_FlyingRender+/Game/FNSTest/Lvl_FlyingStreamed+/Game/FNSTest/Lvl_FlyingStreamed_A+/Game/FNSTest/Lvl_FlyingStreamed_B
APP=$(find "$G/Saved/StagedBuilds/Mac" -path "*Contents/MacOS/FlyingNavSystemMCP" | head -1)
SEC='[/Script/FlyingNavSystem.FlyingNavigationData]'
"$APP" /Game/FNSTest/Lvl_FlyingOrdinary -nullrhi -unattended -nosound -ExecCmds=FNSTest.WatchBuild -FNSWatchBuild \
  "-ini:Engine:$SEC:RuntimeGeneration=Dynamic" -abslog="$HOME/mac_saved.log"
"$APP" /Game/FNSTest/Lvl_FlyingOrdinary -nullrhi -unattended -nosound -ExecCmds=FNSTest.WatchBuild -FNSWatchBuild \
  "-ini:Engine:$SEC:RuntimeGeneration=Dynamic,$SEC:bForceRebuildOnLoad=True" -abslog="$HOME/mac_force.log"
"$APP" /Game/FNSTest/Lvl_FlyingStreamed -nullrhi -unattended -nosound -ExecCmds=FNSTest.StreamedSublevels \
  -abslog="$HOME/mac_streamed.log"
"$APP" /Game/FNSTest/Lvl_FlyingWP -nullrhi -unattended -nosound -ExecCmds=FNSTest.Probe -abslog="$HOME/mac_wp.log"
grep -h "FNSTest" "$HOME"/mac_*.log
grep -c "Ensure condition failed\|Fatal error" "$HOME"/mac_*.log
```

Compare with the Linux table above. Then the drawing check in a packaged game, with Metal:

```bash
"$APP" /Game/FNSTest/Lvl_FlyingWP -FNSScenario=0 -windowed -ResX=1280 -ResY=720 -NoSound \
  "-ExecCmds=FNSTest.DrawStream" -abslog="$HOME/mac_drawstream.log"
```

It takes five screenshots (drawing off, on at home, away, home again, off); the log prints where they are saved. Pass
when they match the Windows packaged run: octree shown only while on, and it follows the streamed chunks.

### 7. Record the results

Fill in the macOS column above and the platform item in `RELEASE_2.0.md`: engine versions, Xcode version,
architectures, test count, and anything that failed.

## Repeating the include-case check

```bash
python Tools/check_include_case.py Plugins/FlyingNavSystem "C:/Program Files/Epic Games/UE_5.8/Engine"
```

Run it after adding or renaming headers. It checks `#include "..."` paths in the plugin, including shader virtual
paths, against the exact case on disk, and prints `0 include(s) with mismatched case` when clean.
