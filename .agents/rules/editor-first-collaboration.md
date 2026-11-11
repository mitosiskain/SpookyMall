# SpookyMall — Editor-First & Conversation-First Collaboration Rule

Follow these rules WITHOUT EXCEPTION on every turn in this workspace:

## 1. Human-First Design & Ask-Before-Coding Gate
- **The human creator is the ONLY source of truth** for game design, controls, feel, and scope.
- **Quarantine Rule:** `_archive/` contains legacy procedural code, Unreal C++ files, and outdated AI-authored docs that misinterpreted the user's vision. **NEVER read, search, or copy mechanics/formulas from `_archive/`** unless the user explicitly asks to retrieve something specific from it.
- **Stop and Discuss First:** Never assume how a mechanic, keybind, UI layout, or interaction should work. When a request is open-ended or has multiple plausible designs, **pause and ask concise clarifying questions** (`ask_question` or plain text) *before* creating or editing files.
- **Strict Scope Cap:** Build and edit **only** what was explicitly agreed upon in conversation. Never bundle unrequested features, extra items, lore systems, or speculative abstractions.

## 2. 100% Godot Editor-Editable `.tscn` Scenes (Zero Procedural Stubs)
- **Visual Scene Authoring:** Rooms, walls, 3D `.glb`/`.fbx` models, `CollisionShape3D` nodes, lights (`OmniLight3D` / `SpotLight3D` / `DirectionalLight3D`), `WorldEnvironment`, and `Control` UI layouts **MUST** be saved as real nodes inside `.tscn` files (`scenes/prefabs/`, `scenes/gyms/`, `scenes/sandbox/`, `ui/`) so the user can see, select, move, rotate, resize, and restyle everything directly in the Godot 4 Editor (`./open_godot_editor.sh`).
- **Forbidden Anti-Pattern:** Never create empty `.tscn` wrapper stubs that spawn rooms, props, colliders, or UI trees via `.new()` inside `_ready()`, unless a specific system is explicitly requested to be procedural at runtime.
- **Project Settings Input Map:** Define all input actions in `project.godot` (`[input]`) so every key/mouse binding is visible and human-editable inside **Project -> Project Settings -> Input Map**—never register hidden `InputMap` actions in runtime scripts.

## 3. Small, Inspector-Driven Scripts (`@export` Knobs & `< 250 Lines`)
- Scripts (`scripts/`) only drive runtime behavior on `.tscn` scene nodes.
- **One class per `.gd` file**, targeting **under 250 lines** (hard ceiling: `300 lines`). Never pack inner classes or multiple actors into a single file.
- **Expose Tuning in the Inspector:** Use `@export` / `@export_range` for speeds, distances, angles, forces, timers, and colors so the user can fine-tune game feel directly in the Godot Inspector without needing an AI pass.

## 4. Brick-by-Brick Prefabs & Dumb Test Gyms
- Build one small reusable `.tscn` prefab or focused test gym (`scenes/gyms/`) at a time, verify it boots cleanly with `./run_game_linux.sh --headless <scene>`, and wait for human sign-off in the Editor before building the next layer.
- Test gym scenes only place `.tscn` prefabs into a test room—gyms **never** duplicate UI layouts or intercept player inputs themselves.

## 5. Imported Asset Library (Already Ready in Root)
- `ExternalAssets/`, `SourceAssets/`, `animation and models/`, and `VoiceModels/` stay at their root `res://` paths with intact `.import` files so 3D models and audio can be instanced directly inside `.tscn` scenes without re-importing.

## 6. Obsidian Gym Launcher & "What's Needed" Scratchpad
- Test gyms and sandbox notes live in `/run/media/mitosiskain/junk drive but it_s fast/Antigravity/ObsidianVault/Projects/Megamall Anomaly/Test Gyms/` (hub: `00_Test_Gyms_Hub.md`, template: `_Test_Gym_Template.md`).
- Whenever creating or renaming a gym (`scenes/gyms/gym_*.tscn`), create/update its Obsidian note with **`## How to Open in Editor & Playtest`** at the top and **`## What's Needed / My Notes (Human Scratchpad)`** right below it, and register it in `00_Test_Gyms_Hub.md`.
- **Protect Human Notes:** Read the user's `What's Needed / My Notes` scratchpad when working on a gym, and **never** overwrite or delete their scratchpad bullets unless explicitly asked.
