#!/usr/bin/env python3
"""Compile levels/shadow_arenas.ldtk (deepnight/ldtk JSON format) into scripts/LevelData.lua."""

from __future__ import annotations

import json
from pathlib import Path

PROJECT_ROOT = Path(__file__).resolve().parents[1]
LDTK_PATH = PROJECT_ROOT / "levels" / "shadow_arenas.ldtk"
LUA_OUT = PROJECT_ROOT / "scripts" / "LevelData.lua"


def parse_ldtk(path: Path) -> list[dict]:
    doc = json.loads(path.read_text(encoding="utf-8"))
    arenas: list[dict] = []
    for level in doc.get("levels", []):
        fields = {f["__identifier"]: f["__value"] for f in level.get("fieldInstances", [])}
        pillars, barrels, spikes, springs, torches = [], [], [], [], []
        for layer in level.get("layerInstances", []):
            if layer.get("__type") != "Entities":
                continue
            for ent in layer.get("entityInstances", []):
                ident = ent["__identifier"]
                px = ent["px"]
                w, h = int(ent["width"]), int(ent["height"])
                ent_fields = {f["__identifier"]: f["__value"] for f in ent.get("fieldInstances", [])}
                if ident == "Pillar":
                    pillars.append({"x": int(px[0]), "y": int(px[1]), "w": w, "h": h})
                elif ident == "ExplosiveBarrel":
                    barrels.append({"x": int(px[0]), "y": int(px[1]), "r": max(12, w // 2)})
                elif ident == "SpikeTrap":
                    spikes.append({
                        "x": int(px[0]),
                        "y": int(px[1]),
                        "r": max(18, w // 2),
                        "phase": float(ent_fields.get("phase", 0.0)),
                    })
                elif ident == "ShadowSpring":
                    springs.append({"x": int(px[0]), "y": int(px[1]), "r": max(20, w // 2)})
                elif ident == "Torch":
                    torches.append({"x": int(px[0]), "y": int(px[1])})
        arenas.append({
            "id": level["identifier"],
            "title": fields.get("title", level["identifier"]),
            "desc": fields.get("desc", ""),
            "formation": fields.get("formation", "normal"),
            "biome": fields.get("biome", "obsidian"),
            "bgColor": level.get("__bgColor", "#121420"),
            "pillars": pillars,
            "barrels": barrels,
            "spikes": spikes,
            "springs": springs,
            "torches": torches,
        })
    return arenas


def to_lua_table(arenas: list[dict]) -> str:
    lines = [
        "-- AUTO-GENERATED from levels/shadow_arenas.ldtk by dev/compile_ldtk.py",
        "-- Edit levels/shadow_arenas.ldtk in LDtk or via ldtk-mcp, then re-run compile_ldtk.py.",
        "local LevelData = {}",
        "LevelData.Arenas = {",
    ]
    for a in arenas:
        lines.append("    {")
        lines.append(f"        id = {json.dumps(a['id'])},")
        lines.append(f"        name = {json.dumps(a['title'], ensure_ascii=False)},")
        lines.append(f"        desc = {json.dumps(a['desc'], ensure_ascii=False)},")
        lines.append(f"        formation = {json.dumps(a['formation'])},")
        lines.append(f"        biome = {json.dumps(a['biome'])},")
        p_str = ", ".join(f"{{x={p['x']},y={p['y']},w={p['w']},h={p['h']}}}" for p in a["pillars"])
        b_str = ", ".join(f"{{x={b['x']},y={b['y']},r={b['r']}}}" for b in a["barrels"])
        s_str = ", ".join(f"{{x={s['x']},y={s['y']},r={s['r']},phase={s['phase']:.2f}}}" for s in a["spikes"])
        sp_str = ", ".join(f"{{x={sp['x']},y={sp['y']},r={sp['r']}}}" for sp in a["springs"])
        t_str = ", ".join(f"{{x={t['x']},y={t['y']}}}" for t in a["torches"])
        lines.append(f"        pillars = {{{p_str}}},")
        lines.append(f"        barrels = {{{b_str}}},")
        lines.append(f"        spikes = {{{s_str}}},")
        lines.append(f"        springs = {{{sp_str}}},")
        lines.append(f"        torches = {{{t_str}}},")
        lines.append("    },")
    lines.append("}")
    lines.append("return LevelData")
    return "\n".join(lines) + "\n"


def main() -> int:
    arenas = parse_ldtk(LDTK_PATH)
    LUA_OUT.write_text(to_lua_table(arenas), encoding="utf-8")
    print(f"[LDtk] Compiled {len(arenas)} arenas -> {LUA_OUT}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
