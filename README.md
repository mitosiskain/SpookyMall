# SpookyMall / Megamall Anomaly (Godot 4.7 — Clean Editor-First Core)

Editor-first Godot 4 project (Forward+ Vulkan, Jolt Physics) built around human-editable `.tscn` scenes, `@export` Inspector tuning, and small modular scripts.

## Quick Launch Commands

- **Open Godot 4 Editor (Default Sandbox):**
  ```bash
  ./open_godot_editor.sh
  ```
- **Open a Specific Scene in the Godot 4 Editor:**
  ```bash
  ./open_godot_editor.sh res://scenes/sandbox/editor_sandbox.tscn
  ```
- **Run Game / Scene (Arch Linux):**
  ```bash
  ./run_game_linux.sh
  ```
- **Headless Scene Verification:**
  ```bash
  ./run_game_linux.sh --headless --quit-after 3
  ```
- **Windows Launch:**
  ```bat
  run.bat
  ```

## Directory Layout

- `scenes/`
  - `sandbox/` — Visual greybox & layout scenes (`editor_sandbox.tscn`).
  - `prefabs/` — Reusable `.tscn` prefabs (doors, props, characters, items) editable directly in the Godot Editor.
  - `gyms/` — Focused test scenes that instance prefabs without duplicating UI or input code.
- `ui/` — Editor-editable `.tscn` UI scenes and HUD components.
- `scripts/` — Small (`< 250 lines`), single-purpose GDScript files using `@export` variables for Inspector tuning.
- `ExternalAssets/`, `SourceAssets/`, `animation and models/`, `VoiceModels/` — Pre-imported 3D `.glb`/`.fbx` models, PBR materials, animations, and audio ready to drag into any `.tscn` scene.
- `.agents/rules/editor-first-collaboration.md` — Collaboration & architecture guardrails.
- `_archive/` — Quarantined legacy procedural port (`.gdignore`d by Godot; ignored by AI unless explicitly requested; full pre-reset snapshot also saved on git branch `legacy-procedural-v1`).
