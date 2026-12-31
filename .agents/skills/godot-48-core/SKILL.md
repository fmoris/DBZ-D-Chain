---
name: godot-48-core
description: Start here for any Godot 4.8 task (GDScript 2.0, scene editing, API changes). Covers Godot 4.5-4.8 new features and breaking changes, Godot 3 migration traps, headless validation (--headless --xr-mode off --check-only), and routing to specialized dbzvr skills.
license: MIT
compatibility: Godot 4.8+ (Mobile / Compatibility).
metadata:
  source: EL4CTEO/godot-skills (audited markdown-only adaptation for dbzvr)
  version: "2.1.0"
---

# Godot Core (4.8 — DBZ: D-Chain)

## Non-negotiables
1. **Never guess a Godot 4.8 API.** Training data mixes Godot 3 and older 4.x versions. Before using a new or changed API, check:
   - [references/whats-new.md](references/whats-new.md) — Godot 4.5 → 4.8 API additions, Jolt defaults, `PhysicalBoneSimulator3D`, rendering, and breaking changes.
   - [references/godot3-traps.md](references/godot3-traps.md) — Common Godot 3 → 4 syntax and node mistakes to avoid.
2. **Safe `.tscn` / `.tres` editing:** Avoid hand-writing complex scene hierarchies or sub-resource IDs from scratch; prefer programmatic construction or small surgical property edits, and always validate with Godot headless.
3. **Verify empirically before declaring done:**
   - Run `& "d:\Mis Documentos\dbzvr\dbz_launcher.ps1" -Action 11` (headless tests) or:
     `godot --headless --xr-mode off --path "d:\Mis Documentos\dbzvr" --check-only --quit`
   - Always pass `--xr-mode off` in headless CLI invocations.
   - Confirm **0 parse/compile/runtime errors** in console output.

## Route to specialized active skills in `.agents/skills/`
- **GDScript & Architecture:** `godot-gdscript-mastery`, `gdscript-advanced`, `godot-composition`, `scene-organization`, `godot-signal-architecture`, `godot-state-machine-advanced`, `godot-resource-data-patterns`
- **VR / OpenXR / Quest:** `xr-development`, `godot-platform-vr`, `godot-xr-gesture-trie`, `godot-meta-toolkit`, `mobile-development`, `export-pipeline`
- **3D, Physics & Animation:** `3d-essentials`, `godot-physics-3d`, `godot-raycasting-queries`, `animation-system`, `tween-animation`, `godot-glb-bone-optimizer`
- **Combat, Shaders, VFX & Audio:** `godot-combat-system`, `godot-genre-fighting`, `godot-shader-vfx-library`, `shader-basics`, `godot-particles`, `godot-polish`, `rendering-pipeline`, `audio-system`
- **UI, Networking & QA:** `godot-ui`, `game-ui-specialist`, `godot-networking`, `godot-headless-workflow`, `godot-testing-patterns`, `godot-agent-vision`, `godot-auditor`, `godot-code-review`, `godot-performance-optimization`, `systematic-debugging`
