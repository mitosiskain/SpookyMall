# Megamall Anomaly — Token-Saving Codebase Map & Isolated Test Gyms Rule

To keep AI token usage minimal and iteration speed fast, **DO NOT scan the entire `godot/` directory** when working on a specific feature. Consult the Subsystem Map below and read **only** the targeted file and line ranges for the requested subsystem, and verify changes using lightweight isolated Test Gym scenes (`scenes/gyms/`).

## 1. Subsystem File Map (Read ONLY the Relevant File!)

| Subsystem / Feature | Primary Script (`godot/...`) | Key Responsibilities |
| :--- | :--- | :--- |
| **4-Slot Hotbar, Bare Hands & First/Third-Person Player** | [`godot/player/player_controller.gd`](file:///run/media/mitosiskain/junk%20drive%20but%20it_s%20fast/Antigravity/spookymall/godot/player/player_controller.gd) | Strict 4-slot hotbar (`[1]–[4]`) where any empty slot is **Bare Hands** (`is_bare_handed()`), hotbar lock while pushing carts, two-handed bulky item auto-drop on slot change, tool actions (`[LMB]`/`[RMB]`/`[G]`), and 1st/3rd-person camera transitions. |
| **Equipment Push Cart & 18,000 lm Mobile Light Cart** | [`godot/equipment/mall_cart_system.gd`](file:///run/media/mitosiskain/junk%20drive%20but%20it_s%20fast/Antigravity/spookymall/godot/equipment/mall_cart_system.gd) | Bare-hand cart attach/detach (`toggle_attach`), 8-slot push cart rack, exterior camera hooks, doorway seal (`Sealed`/`Unsealed`/`Dormant`), and `4.6 m` Circle of Safety floodlight. |
| **Service Freight Elevator (F1 <-> F2 <-> F3)** | [`godot/environment/mall_freight_elevator.gd`](file:///run/media/mitosiskain/junk%20drive%20but%20it_s%20fast/Antigravity/spookymall/godot/environment/mall_freight_elevator.gd) | Physical cab (`current_cab_y`), spaced UP/DOWN buttons, cart/dropped-item vertical riding, and F2 Heavy Hydraulic Overdrive (`install_hydraulic_overdrive()`). |
| **Escalators & Breaker Fuse Progression** | [`godot/environment/mall_escalator.gd`](file:///run/media/mitosiskain/junk%20drive%20but%20it_s%20fast/Antigravity/spookymall/godot/environment/mall_escalator.gd) | Stalled walkable stairs vs. motorized `2.15 m/s` step conveyor. |
| **Placeable Traps, Canisters, Motion Sensors & Death Crates** | [`godot/equipment/placeable_evidence_actors.gd`](file:///run/media/mitosiskain/junk%20drive%20but%20it_s%20fast/Antigravity/spookymall/godot/equipment/placeable_evidence_actors.gd) | `EctoplasmCanisterTrap`, `PlaceableMotionSensor`, `DeathInventoryCrate`, `WorldDroppedItem`, and `HallwayGremlin`. |
| **Video Surveillance, CCTV Display & EVP Audio Recorders** | [`godot/equipment/video_and_audio_surveillance.gd`](file:///run/media/mitosiskain/junk%20drive%20but%20it_s%20fast/Antigravity/spookymall/godot/equipment/video_and_audio_surveillance.gd) | `PlacedVideoCameraActor`, `CartComputerMonitor` (Still Photo Gallery & Live CCTV), and `ParanormalAudioRecorderActor`. |
| **Expanded Mall Gadgets (23 Retail/Hardware Tools)** | [`godot/equipment/expanded_mall_gadgets.gd`](file:///run/media/mitosiskain/junk%20drive%20but%20it_s%20fast/Antigravity/spookymall/godot/equipment/expanded_mall_gadgets.gd) | SLS Camera, Ecto-ViewMaster, Barcode Scanner, Parabolic Mic, D.O.T.S. Laser Grid, Pink Salt Line, EAS Ward, Talkboy Decoy, etc. |
| **Store Ghost AI (4-Phase Hunt & Dual Resolution)** | [`godot/ghost/store_ghost.gd`](file:///run/media/mitosiskain/junk%20drive%20but%20it_s%20fast/Antigravity/spookymall/godot/ghost/store_ghost.gd) | 4-Phase Hunt Cycle (`Initial` -> `VisibleWarning` -> `VisibleHunt` -> `Cooldown`), Receptive vs. Corrupted disposition, Proton Beam wrangling, and Peaceful vs. Forceful resolution. |
| **Hiding Spots, Food Court Meals & Campaign Floors** | [`godot/environment/campaign_floors_and_lore.gd`](file:///run/media/mitosiskain/junk%20drive%20but%20it_s%20fast/Antigravity/spookymall/godot/environment/campaign_floors_and_lore.gd) | `MallHidingSpotActor` (requires Bare Hands to enter), 4 Food Court Meals, Delivery Airlock, and Floor 3 Geodesic Ark Extraction. |
| **Global State, Cash Economy & Upgrades** | [`godot/autoload/game_state.gd`](file:///run/media/mitosiskain/junk%20drive%20but%20it_s%20fast/Antigravity/spookymall/godot/autoload/game_state.gd) | Team cash, floor unlocks, Ray Gun & Canister upgrades, evidence ledger, and lore registry. |
| **Physically-Based VoIP & Offline Voice Recognition** | [`godot/autoload/acoustic_voip_manager.gd`](file:///run/media/mitosiskain/junk%20drive%20but%20it_s%20fast/Antigravity/spookymall/godot/autoload/acoustic_voip_manager.gd) | Raycast room reverb, wall/shutter low-pass occlusion, and Spirit Box / Sauna voice prompts. |
| **Co-op Multiplayer Networking** | [`godot/autoload/multiplayer_manager.gd`](file:///run/media/mitosiskain/junk%20drive%20but%20it_s%20fast/Antigravity/spookymall/godot/autoload/multiplayer_manager.gd) | ENet Host/Join, UPnP port mapping, and shareable invite codes. |
| **Full Megamall World Assembly & HUD** | [`godot/environment/megamall_world_builder.gd`](file:///run/media/mitosiskain/junk%20drive%20but%20it_s%20fast/Antigravity/spookymall/godot/environment/megamall_world_builder.gd) | Full 3-floor mall geometry, HUD panels, Quartermaster Chen Trader Menu, and Cart Display Menu. **Only read targeted line ranges via `grep -n` when modifying HUD or world assembly.** |

## 2. Isolated Test Gyms (`scenes/gyms/`)
Prefer running and iterating on isolated Test Gym scenes instead of the full mall world whenever refining mechanics:
- **Bare Hands, 4-Slot Hotbar, Cart & Freight Elevator Gym:**
  - Scene: [`scenes/gyms/gym_barehands_cart_elevator.tscn`](file:///run/media/mitosiskain/junk%20drive%20but%20it_s%20fast/Antigravity/spookymall/scenes/gyms/gym_barehands_cart_elevator.tscn)
  - Script: [`godot/gyms/gym_barehands_cart_elevator.gd`](file:///run/media/mitosiskain/junk%20drive%20but%20it_s%20fast/Antigravity/spookymall/godot/gyms/gym_barehands_cart_elevator.gd)
  - Fast Headless Verification Command:
    ```bash
    godot --headless --path . res://scenes/gyms/gym_barehands_cart_elevator.tscn
    ```
