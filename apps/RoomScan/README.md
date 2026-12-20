# RoomScan: LiDAR room scanner for iOS

A small Polycam-style scanner built with SwiftUI, ARKit, RoomPlan, RealityKit and SceneKit. No dependencies and no backend; scans never leave the device unless you share them.

## Capture modes

| Mode | Engine | Output | Best for |
|---|---|---|---|
| **Room** | RoomPlan (guided) | Parametric `room.usdz` with walls, doors, windows and openings, plus furniture as labeled boxes, and `room.json` (full `CapturedRoom`) | Floor plans, square footage, furniture layout, moving or renovation planning |
| **Mesh** | ARKit scene reconstruction (LiDAR) plus keyframe color baking | `mesh.ply` (binary, with vertex colors and normals), `mesh.obj` (with vertex colors) and `mesh.usdz` | A real 3D replica of everything, including clutter, shelves and decor |

**Mesh pipeline:** ARKit fuses LiDAR depth into `ARMeshAnchor`s, and a live wireframe shows what you've covered. Every ~12 cm or ~10° of movement, the app saves a keyframe: RGB downsampled to 480×360, the 256×192 LiDAR depth map, the camera pose and the intrinsics. It keeps up to 180 of these, about 125 MB. When you finish, every vertex is projected into every keyframe. A keyframe is rejected if the surface is back-facing or grazing, or if its LiDAR depth shows the point is occluded. The vertex takes its color from the closest, most frontal and most centered view that remains. This step runs in parallel across all cores.

## Other features
- **Measure** with a tap on two points, either live in AR during a Mesh scan or later on any saved scan in the 3D viewer. Results show in metric and imperial.
- **Library** with thumbnails, stats (floor area, ceiling height, footprint, wall/door/window counts and an object inventory), rename and delete.
- **View in AR** opens any USDZ in AR Quick Look at true 1:1 scale.
- **Export** uses the share sheet (AirDrop, Files, Mail…). Scans are also visible in the **Files app**, under *On My iPhone › RoomScan › Scans*.

## Requirements
- A LiDAR device: iPhone 12 Pro or later Pro/Pro Max, or iPad Pro 2020 or later
- iOS 17+ and Xcode 16+. The Simulator won't work, because ARKit and RoomPlan need the real sensor.

## Build and run (about 3 minutes)
1. On a Mac, open `apps/RoomScan/RoomScan.xcodeproj` in Xcode 16+.
2. Under *Target RoomScan › Signing & Capabilities*, pick your Team. A free personal Apple ID works. If the bundle ID `com.elliotcrooks.RoomScan` is taken, change it to something unique.
3. Plug in the iPhone, select it as the run destination and press **⌘R**.
4. The first time only, on the iPhone: *Settings › General › VPN & Device Management*, trust your developer certificate. Turn on *Settings › Privacy & Security › Developer Mode* if iOS asks.

With a free Apple ID the app expires after 7 days; re-run from Xcode to refresh it. A paid developer account ($99/yr) gives 1-year installs and TestFlight.

If Xcode won't open the project, it's older than 16. Run `brew install xcodegen && xcodegen` in `apps/RoomScan/` to regenerate it from `project.yml`.

## Scanning technique
- **Room:** start in a corner and walk the perimeter slowly with the phone at chest height. Sweep the walls, then point down at furniture. Close doors you want detected as doors.
- **Mesh:** move slowly and keep 0.5–3 m from surfaces. Make two passes, one at standing height and one lower and angled up at furniture undersides. Even light matters most for color quality; avoid strong backlight from windows. Mirrors and glass won't mesh, which is a LiDAR limitation.
- For large or multi-room spaces, scan each room separately.

## Where the outputs go
| Goal | File | Tool |
|---|---|---|
| Floor plan / layout | `room.usdz` | Reality Composer, Blender (USD import), SketchUp (USD plugin), Apple Freeform |
| Measurements as data | `room.json` | Any JSON tool; walls, objects and dimensions in meters |
| Editable 3D model | `mesh.obj` / `mesh.ply` | Blender, MeshLab, CloudCompare |
| Show someone in AR | `*.usdz` | Messages/AirDrop; opens natively on iPhone, iPad and Mac |

## Code map
```
RoomScan/
  RoomScanApp.swift        app entry
  ScanStore.swift          Scan model, JSON persistence, capability checks, unit formatting
  LibraryView.swift        library list + capture buttons
  RoomCaptureScreen.swift  RoomPlan capture, USDZ/JSON export, floor-area (polygon) stats
  MeshCaptureScreen.swift  ARKit LiDAR session, keyframe capture, AR measure, finish pipeline
  MeshData.swift           ARMeshAnchor → world mesh, YCbCr→RGB keyframes, occlusion-aware colorizer
  MeshExport.swift         PLY/OBJ/USDZ writers, PLY reader, SceneKit geometry, thumbnails
  ScanDetailView.swift     3D viewer (orbit + tap-to-measure), stats, share, AR Quick Look
```

## Known limitations and next steps
- Color is stored per vertex, not as a texture. Detail is limited by mesh density, so fine print and art won't be sharp. The next step would be UV-unwrapping and baking a texture atlas.
- Colors in USDZ depend on SceneKit's exporter. If they don't show up, use PLY/OBJ for color and USDZ for AR placement.
- There is no multi-room merge or 2D floor-plan PDF export yet. RoomPlan's `StructureBuilder` (iOS 17) can merge rooms, and the floor polygons in `room.json` are enough to draw a plan.
