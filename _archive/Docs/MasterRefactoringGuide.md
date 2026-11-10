# Megamall Anomaly — Master Refactoring & Test Gym Guide

This document defines the mandatory architectural standards whenever refactoring gameplay systems, building new test gyms, or updating existing scenes in **Megamall Anomaly (Godot 4)**.

---

## 1. Mandatory Visual 4-Slot Hotbar HUD Standard
Whenever a scene or test gym involves the player carrying, picking up, dropping, stowing, or using items (`PlayerController`), the HUD **MUST** include the visual bottom-center **4-Square Hotbar GUI**:
1. **Bottom-Center 4-Slot Hotbar Bar (`[1]`–`[4]` + Mouse Wheel)**:
   - Displays 4 visual slot cards (`154x78 px` each) anchored at the bottom-center of the viewport.
   - Each slot card displays:
     - **Top-Left Key Badge**: `[1]`, `[2]`, `[3]`, `[4]` (or `[LOCK]` when gripping a cart).
     - **Top-Right Symbol**: Tool icon (`((o))`, `[°C]`, `~FM~`/`~AM~`, `(UV)`, `⚡>>`, `[(_)]`, or `[   ]` for `BARE HANDS`).
     - **Center Item Title**: Short uppercase item label (or `BARE HANDS` when empty).
     - **Bottom Live Subtext**: Dynamic readout from `player.get_slot_subtext(item_data)` (e.g., `ON (LVL 5)`, `ON 317 AM`, `OFF (SILENT)`, `EMPTY HAND`).
   - **Active Slot Highlight**:
     - Active equipped tool slot: Gold border (`Color(1.0, 0.84, 0.32)`).
     - Active `BARE HANDS` slot: Cyan border (`Color(0.38, 0.92, 1.0)`).
     - Inactive slots: Dim slate border.
2. **Center Crosshair (`+`) & Contextual Interaction Prompt**:
   - Displays a crisp center crosshair and updates dynamically when looking at physical doors (`[Hold LMB + Drag Mouse] Swing Door`), carts (`[LMB] Grab/Push Cart`), or world items (`[F / E] Pick Up`).
3. **Top-Left Telemetry & Live Status Banner**:
   - Connects to `GameState.status_message` so every tool action, radio broadcast hint, puzzle dial step, and hunt phase change is immediately visible on screen.

---

## 2. Empty-Hand (`Bare Hands`) `[LMB]` Physics Interaction Standard
- Players always have access to **Empty Hands (`Bare Hands`)** by selecting an empty hotbar slot (`[1]`–`[4]`) or pressing `[G]` to drop/stow the held item.
- While `player.is_empty_hand_active()` (`is_bare_handed()`) is `true`:
  - **`[LMB]` (`primary_use`)** is the primary physical hand action:
    1. **Manual Physics Doors (`MallPhysicsDoor`)**: Holding `[LMB]` while aiming at a hinged door grabs the door handle; dragging the mouse (`InputEventMouseMotion.relative`) applies physical angular velocity to push or pull the door open/closed (`0°`–`108°`).
    2. **Push Carts & Mobile Light Carts (`MallCartSystem`)**: Clicking `[LMB]` while looking at a cart grips/releases the cart handle.
    3. **World Mechanisms**: Clicking `[LMB]` operates physical switches, puzzle dials, and latches when not gripping a door or cart.

---

## 3. 1st-Person Physical Line-of-Sight Hiding Standard
- **Never** use `[E]` or `[F]` button prompts to teleport/snap the player into a 3rd-person hiding seat.
- Hiding is **100% physical in 1st-person**:
  1. **Line-of-Sight Occlusion (`StoreGhost.has_direct_line_of_sight_to_player`)**:
     - Hunting ghosts perform 3D physics raycasts from ghost eye height (`1.52m`) to player eye/chest height (`1.05m` crouching / `1.45m` standing).
     - Moving out of the ghost's Line of Sight behind solid partition walls, inside changing rooms with closed physics doors, or inside dense hanging clothes on a circular rack breaks visual lock.
  2. **Manual Physics Changing Room Doors (`MallPhysicsDoor`)**:
     - Fitting room booths (`SM_Retail_25285_FittingCubicleOpen.fbx`) use hollow 3-wall colliders plus a hinged physical door leaf (`MallPhysicsDoor`).
     - Players walk physically inside the booth, switch to Empty Hands, hold `[LMB]`, and drag the mouse to pull the door shut across the doorway, physically blocking the ghost's Line-of-Sight raycast.
  3. **Hanging Garments on Clothing Racks (`CircularClothingRack`)**:
     - Circular clothing racks (`SM_Retail_25210_RoundHangingRail.fbx`) must always be populated with 3D hanging garments (coats, jackets, dresses on hangers) and C-shaped garment curtain colliders with an entry gap so players can slip inside the rack to block ghost sightlines.
  4. **Witness Memory & Electronic Noise Compromise**:
     - If a hunting ghost has unobstructed Line of Sight when a player enters a hiding spot, the ghost remembers witnessing them (`_player_witness_timers`) and will pursue and force open unlatched doors.
     - Leaving noisy electronic gadgets (`EMF Reader`, `Spirit Box`, `Thermal Scanner`) powered ON within `18.0m` allows the ghost to hear the player even out of Line of Sight.

---

## 4. Dual-Band FM / AM Spirit Box Radio & Audible Hints Standard
- The `Spirit Box` (`spirit_box`) operates as a **Dual-Band FM / AM Radio**:
  - **Band & Channel Tuning**:
    - Pressing **`[R]`** toggles directly between **FM Band (`87.9`, `91.5`, `98.3`, `104.7 FM`)** and **AM Band (`317`, `660`, `1080 kHz AM`)**.
    - Pressing **`[RMB]` (`tool_secondary`)** sweeps sequentially through all FM and AM channels (`87.9 FM -> 91.5 FM -> 98.3 FM -> 104.7 FM -> 317 AM -> 660 AM -> 1080 AM`).
  - **Audible Radio Hints & EVP Responses**:
    - When powered ON (`[LMB]`), tuning to **`317 AM`** (or scanning AM near a puzzle/haunted store) plays audible radio voice transmissions over `spirit_evp_player` and displays the broadcast hint on the 3D LCD screen and HUD banner (e.g., the `03 : 17 : AM` Chronos Safe combination and ghost disposition tells).

---

## 5. Mandatory Obsidian Test Gym Documentation & Launch Header Standard
Whenever a chat creates, updates, or renames a Test Gym (`scenes/gyms/gym_*.tscn` / `godot/gyms/gym_*.gd`), the AI **MUST** automatically:
1. Create or update a dedicated Markdown note for that gym inside `/run/media/mitosiskain/junk drive but it_s fast/Antigravity/ObsidianVault/Projects/Megamall Anomaly/Test Gyms/` (using `_Test_Gym_Template.md`).
2. Place a **`## How to Launch This Gym`** section at the **very top of the note** (immediately below the title) containing copy-pasteable launch commands for:
   - **Arch Linux Playtest:** `./run_game_linux.sh res://scenes/gyms/<gym_name>.tscn`
   - **Windows Playtest:** `run.bat res://scenes/gyms/<gym_name>.tscn`
   - **Godot 4 Editor (`F6`):** `./open_godot_editor.sh res://scenes/gyms/<gym_name>.tscn`
   - **Automated Headless Verification (`[F10]`):** `./run_game_linux.sh --headless res://scenes/gyms/<gym_name>.tscn`
3. Add or update the gym's entry in `ObsidianVault/Projects/Megamall Anomaly/Test Gyms/00_Test_Gyms_Hub.md`.
