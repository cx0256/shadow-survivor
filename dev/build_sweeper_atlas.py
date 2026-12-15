#!/usr/bin/env python3
"""Generate crisp 16x16 pixel-art sprite atlas for Shadow Sweeper (256x64 PNG + SweeperAtlas.lua).
Pure Python stdlib (zlib + struct) — zero external dependencies.
"""
from __future__ import annotations

import struct
import zlib
from pathlib import Path

PROJECT_ROOT = Path(__file__).resolve().parents[1]
ATLAS_PNG = PROJECT_ROOT / "assets" / "sprites" / "sweeper_atlas.png"
ATLAS_LUA = PROJECT_ROOT / "scripts" / "SweeperAtlas.lua"

TILE = 16
COLS = 16
ROWS = 4
W = COLS * TILE
H = ROWS * TILE

# RGBA canvas
pixels = bytearray(W * H * 4)


def set_px(tx: int, ty: int, x: int, y: int, rgba: tuple[int, int, int, int]) -> None:
    if 0 <= x < TILE and 0 <= y < TILE:
        gx = tx * TILE + x
        gy = ty * TILE + y
        idx = (gy * W + gx) * 4
        a = rgba[3]
        if a == 255:
            pixels[idx : idx + 4] = bytes(rgba)
        elif a > 0:
            # alpha blend over existing
            bg_r, bg_g, bg_b, bg_a = pixels[idx : idx + 4]
            af = a / 255.0
            out_a = a + int(bg_a * (1.0 - af))
            if out_a > 0:
                r = int((rgba[0] * a + bg_r * bg_a * (1.0 - af)) / out_a)
                g = int((rgba[1] * a + bg_g * bg_a * (1.0 - af)) / out_a)
                b = int((rgba[2] * a + bg_b * bg_a * (1.0 - af)) / out_a)
                pixels[idx : idx + 4] = bytes((min(255, r), min(255, g), min(255, b), min(255, out_a)))


def fill_rect(tx: int, ty: int, x0: int, y0: int, w: int, h: int, rgba: tuple[int, int, int, int]) -> None:
    for yy in range(y0, y0 + h):
        for xx in range(x0, x0 + w):
            set_px(tx, ty, xx, yy, rgba)


def draw_pattern(tx: int, ty: int, rows: list[str], palette: dict[str, tuple[int, int, int, int]]) -> None:
    for y, line in enumerate(rows[:TILE]):
        for x, ch in enumerate(line[:TILE]):
            c = palette.get(ch)
            if c:
                set_px(tx, ty, x, y, c)


# Palette constants (Dark Obsidian + Warm Gold + Crimson + Jade + Arcane Violet)
C = {
    "ink": (12, 14, 24, 255),
    "stone_dark": (28, 33, 52, 255),
    "stone_mid": (46, 54, 82, 255),
    "stone_hi": (76, 88, 126, 255),
    "stone_glint": (118, 134, 178, 255),
    "slate_bg": (20, 24, 38, 255),
    "slate_in": (25, 30, 46, 255),
    "slate_line": (36, 42, 64, 255),
    "gold_dark": (146, 98, 28, 255),
    "gold": (236, 192, 98, 255),
    "gold_hi": (255, 236, 168, 255),
    "red_dark": (128, 24, 34, 255),
    "red": (235, 77, 85, 255),
    "red_hi": (255, 152, 156, 255),
    "blue_dark": (34, 86, 154, 255),
    "blue": (84, 182, 242, 255),
    "blue_hi": (182, 232, 255, 255),
    "jade_dark": (24, 108, 92, 255),
    "jade": (62, 214, 178, 255),
    "jade_hi": (166, 252, 228, 255),
    "purple_dark": (68, 36, 118, 255),
    "purple": (176, 126, 248, 255),
    "purple_hi": (224, 196, 255, 255),
    "orange": (248, 142, 54, 255),
    "steel_dark": (62, 70, 88, 255),
    "steel": (142, 154, 178, 255),
    "steel_hi": (218, 226, 242, 255),
    "paper": (242, 239, 230, 255),
    "charcoal": (18, 16, 26, 255),
}

SLOTS: dict[str, tuple[int, int]] = {}


def reg(name: str, tx: int, ty: int) -> tuple[int, int]:
    SLOTS[name] = (tx, ty)
    return tx, ty


def build_tiles() -> None:
    # --- Row 0: Board tiles & entities ---
    # 0,0 tile_hidden: crisp 3D stone bevel
    tx, ty = reg("tile_hidden", 0, 0)
    fill_rect(tx, ty, 0, 0, 16, 16, C["ink"])
    fill_rect(tx, ty, 1, 1, 14, 14, C["stone_mid"])
    fill_rect(tx, ty, 1, 1, 14, 2, C["stone_hi"])
    fill_rect(tx, ty, 1, 1, 2, 14, C["stone_hi"])
    fill_rect(tx, ty, 1, 13, 14, 2, C["stone_dark"])
    fill_rect(tx, ty, 13, 1, 2, 14, C["stone_dark"])
    set_px(tx, ty, 2, 2, C["stone_glint"])
    set_px(tx, ty, 3, 2, C["stone_glint"])
    set_px(tx, ty, 2, 3, C["stone_glint"])
    # subtle stone texture dots
    for px, py in ((6, 5), (10, 8), (5, 10), (11, 4)):
        set_px(tx, ty, px, py, C["stone_dark"])
    for px, py in ((7, 6), (9, 9)):
        set_px(tx, ty, px, py, C["stone_hi"])

    # 1,0 tile_hidden_hover: warm gold highlight bevel
    tx, ty = reg("tile_hidden_hover", 1, 0)
    fill_rect(tx, ty, 0, 0, 16, 16, C["gold_dark"])
    fill_rect(tx, ty, 1, 1, 14, 14, (64, 72, 106, 255))
    fill_rect(tx, ty, 1, 1, 14, 2, C["gold"])
    fill_rect(tx, ty, 1, 1, 2, 14, C["gold"])
    fill_rect(tx, ty, 1, 13, 14, 2, C["stone_dark"])
    fill_rect(tx, ty, 13, 1, 2, 14, C["stone_dark"])
    set_px(tx, ty, 2, 2, C["gold_hi"])

    # 2,0 tile_revealed: recessed slate floor
    tx, ty = reg("tile_revealed", 2, 0)
    fill_rect(tx, ty, 0, 0, 16, 16, C["slate_line"])
    fill_rect(tx, ty, 1, 1, 14, 14, C["slate_bg"])
    fill_rect(tx, ty, 2, 2, 12, 12, C["slate_in"])
    set_px(tx, ty, 4, 4, C["slate_bg"])
    set_px(tx, ty, 11, 10, C["slate_bg"])

    # 3,0 tile_gold: golden inlay stone
    tx, ty = reg("tile_gold", 3, 0)
    fill_rect(tx, ty, 0, 0, 16, 16, C["gold_dark"])
    fill_rect(tx, ty, 1, 1, 14, 14, (74, 58, 30, 255))
    fill_rect(tx, ty, 1, 1, 14, 2, C["gold"])
    fill_rect(tx, ty, 1, 1, 2, 14, C["gold"])
    fill_rect(tx, ty, 1, 13, 14, 2, C["gold_dark"])
    fill_rect(tx, ty, 13, 1, 2, 14, C["gold_dark"])
    fill_rect(tx, ty, 5, 5, 6, 6, C["gold"])
    fill_rect(tx, ty, 6, 6, 4, 4, C["gold_hi"])
    set_px(tx, ty, 2, 2, C["gold_hi"])

    # 4,0 tile_void: dark abyss crack
    tx, ty = reg("tile_void", 4, 0)
    fill_rect(tx, ty, 0, 0, 16, 16, (8, 9, 16, 255))
    for i in range(4, 12):
        set_px(tx, ty, i, i, (26, 20, 42, 255))

    # 5,0 tile_pit: crypt trap pit
    tx, ty = reg("tile_pit", 5, 0)
    fill_rect(tx, ty, 0, 0, 16, 16, C["slate_line"])
    fill_rect(tx, ty, 2, 2, 12, 12, C["purple_dark"])
    fill_rect(tx, ty, 4, 4, 8, 8, C["ink"])
    fill_rect(tx, ty, 6, 6, 4, 4, (5, 4, 10, 255))
    for px, py in ((3, 3), (12, 3), (3, 12), (12, 12)):
        set_px(tx, ty, px, py, C["purple"])

    # 6,0 tile_exploded: scorched crater
    tx, ty = reg("tile_exploded", 6, 0)
    fill_rect(tx, ty, 0, 0, 16, 16, C["red_dark"])
    fill_rect(tx, ty, 1, 1, 14, 14, (64, 18, 22, 255))
    fill_rect(tx, ty, 3, 3, 10, 10, C["red"])
    fill_rect(tx, ty, 5, 5, 6, 6, C["orange"])
    fill_rect(tx, ty, 6, 6, 4, 4, C["gold_hi"])

    # 7,0 tile_safe_mark: emerald foresight sparkle
    tx, ty = reg("tile_safe_mark", 7, 0)
    draw_pattern(
        tx, ty,
        [
            "................",
            "................",
            ".......h........",
            ".......j........",
            "......hjh.......",
            ".....jjjjj......",
            "....jjhhhjj.....",
            "..hjjh...hjjh...",
            "....jjhhhjj.....",
            ".....jjjjj......",
            "......hjh.......",
            ".......j........",
            ".......h........",
            "................",
            "................",
            "................",
        ],
        {"j": C["jade"], "h": C["jade_hi"]},
    )

    # 8,0 flag_1: crisp crimson flag
    tx, ty = reg("flag_1", 8, 0)
    draw_pattern(
        tx, ty,
        [
            "................",
            "................",
            ".....rr.........",
            ".....rrrr.......",
            ".....rrhhrr.....",
            ".....rrrrrr.....",
            ".....rrdd.......",
            ".....s..........",
            ".....s..........",
            ".....s..........",
            ".....s..........",
            "....sss.........",
            "...sssss........",
            "..iiiiiii.......",
            "................",
            "................",
        ],
        {"r": C["red"], "h": C["red_hi"], "d": C["red_dark"], "s": C["steel_hi"], "i": C["ink"]},
    )

    # 9,0 flag_2: heavy amber/crimson twin flag
    tx, ty = reg("flag_2", 9, 0)
    draw_pattern(
        tx, ty,
        [
            "................",
            "....gg..........",
            "....ggggg.......",
            "....gghhgg......",
            "....rrrrrr......",
            "....rrhhrrr.....",
            "....rrdddd......",
            "....s...........",
            "....s...........",
            "....s...........",
            "....s...........",
            "...sss..........",
            "..sssss.........",
            "..ggggg.........",
            "................",
            "................",
        ],
        {"g": C["gold"], "h": C["gold_hi"], "r": C["red"], "d": C["red_dark"], "s": C["steel_hi"]},
    )

    # 10,0 flag_locked: defused safe emerald lock
    tx, ty = reg("flag_locked", 10, 0)
    draw_pattern(
        tx, ty,
        [
            "................",
            "................",
            ".....jjjj.......",
            "....jj..jj......",
            "....j....j......",
            "....j....j......",
            "...jjjjjjjj.....",
            "...jhhhhhhj.....",
            "...jhddddhj.....",
            "...jhdhhdhj.....",
            "...jhddddhj.....",
            "...jjjjjjjj.....",
            "....iiiiii......",
            "................",
            "................",
            "................",
        ],
        {"j": C["jade"], "h": C["jade_hi"], "d": C["jade_dark"], "i": C["ink"]},
    )

    # 11,0 mine_1: spiked iron mine with crimson eye
    tx, ty = reg("mine_1", 11, 0)
    draw_pattern(
        tx, ty,
        [
            "................",
            ".......s........",
            "...s...s...s....",
            "....s.sss.s.....",
            ".....sssss......",
            "...sssssssss....",
            "...ssdddddss....",
            ".ssssdrrrdssss..",
            "...ssdrhrdss....",
            "...ssdddddss....",
            "...sssssssss....",
            ".....sssss......",
            "....s.sss.s.....",
            "...s...s...s....",
            ".......s........",
            "................",
        ],
        {"s": C["steel"], "d": C["ink"], "r": C["red"], "h": C["red_hi"]},
    )

    # 12,0 mine_2: heavy horned amber mine
    tx, ty = reg("mine_2", 12, 0)
    draw_pattern(
        tx, ty,
        [
            ".......g........",
            "..g....g....g...",
            "...g..ggg..g....",
            "....ggggggg.....",
            "...ggdddddgg....",
            "..ggdrrrrrdgg...",
            "..gdrrooordgg...",
            "gggdrrohhodggg..",
            "..gdrrooordgg...",
            "..ggdrrrrrdgg...",
            "...ggdddddgg....",
            "....ggggggg.....",
            "...g..ggg..g....",
            "..g....g....g...",
            ".......g........",
            "................",
        ],
        {"g": C["gold"], "d": C["ink"], "r": C["red"], "o": C["orange"], "h": C["gold_hi"]},
    )

    # 13,0 coin
    tx, ty = reg("coin", 13, 0)
    draw_pattern(
        tx, ty,
        [
            "................",
            "................",
            ".....ggggg......",
            "....ghhhhhg.....",
            "...ghgddghgg....",
            "...ghgdggdgg....",
            "...ghgdggdgg....",
            "...ghgdggdgg....",
            "...ghgdggdgg....",
            "...ghgddghgg....",
            "....ggggggg.....",
            ".....ddddd......",
            "................",
            "................",
            "................",
            "................",
        ],
        {"g": C["gold"], "h": C["gold_hi"], "d": C["gold_dark"]},
    )

    # 14,0 skull
    tx, ty = reg("skull", 14, 0)
    draw_pattern(
        tx, ty,
        [
            "................",
            "................",
            ".....ppppp......",
            "....ppppppp.....",
            "...ppppppppp....",
            "...ppddpddpp....",
            "...ppddpddpp....",
            "...ppppppppp....",
            "....pppdppp.....",
            "....ppppppp.....",
            ".....p.p.p......",
            ".....p.p.p......",
            "................",
            "................",
            "................",
            "................",
        ],
        {"p": C["paper"], "d": C["ink"]},
    )

    # 15,0 star
    tx, ty = reg("star", 15, 0)
    draw_pattern(
        tx, ty,
        [
            "................",
            ".......h........",
            ".......g........",
            "......ghg.......",
            "......ggg.......",
            "..ggggghggggg...",
            "...ggggggggg....",
            "....ggggggg.....",
            ".....ggggg......",
            "....gggdggg.....",
            "...ggg...ggg....",
            "..gg.......gg...",
            "................",
            "................",
            "................",
            "................",
        ],
        {"g": C["gold"], "h": C["gold_hi"], "d": C["gold_dark"]},
    )

    # --- Row 1: Hearts, Shields & Badges ---
    heart_shape = [
        "................",
        "................",
        "...aaa....aaa...",
        "..ahhha..aaaaa..",
        ".ahhhhhaaaaaaaa.",
        ".ahhaaaaaaaaaaa.",
        ".aaaaaaaaaaaaaa.",
        ".aaaaaaaaaaaaaa.",
        "..aaaaaaaaaaaa..",
        "...aaaaaaaaaa...",
        "....aaaaaaaa....",
        ".....aaaaaa.....",
        "......aaaa......",
        ".......aa.......",
        "................",
        "................",
    ]
    for idx, (name, base, hi) in enumerate([
        ("heart_red", C["red"], C["red_hi"]),
        ("heart_empty", C["stone_dark"], C["stone_mid"]),
        ("heart_blue", C["blue"], C["blue_hi"]),
        ("heart_gold", C["gold"], C["gold_hi"]),
        ("heart_black", (46, 26, 72, 255), C["purple"]),
    ]):
        tx, ty = reg(name, idx, 1)
        draw_pattern(tx, ty, heart_shape, {"a": base, "h": hi})

    # 5,1 shield_full
    tx, ty = reg("shield_full", 5, 1)
    draw_pattern(
        tx, ty,
        [
            "................",
            "....sssssss.....",
            "..sshhhhhhhss...",
            "..shbbbbbbbhs...",
            "..shbhhhhhbhs...",
            "..shbhbbbhhhs...",
            "..shbhbbbhhhs...",
            "...shbbbbbhss...",
            "...shbbbbbhss...",
            "....shbbbhss....",
            ".....shbhss.....",
            "......shss......",
            ".......ss.......",
            "................",
            "................",
            "................",
        ],
        {"s": C["steel"], "h": C["steel_hi"], "b": C["blue"]},
    )

    # 6,1 shield_broken
    tx, ty = reg("shield_broken", 6, 1)
    draw_pattern(
        tx, ty,
        [
            "................",
            "....ss...ss.....",
            "..ssdd...ddss...",
            "..sddd..dddds...",
            "..sdd..ddddds...",
            "..sddd..dddds...",
            "..sdd..ddddds...",
            "...sdd..ddds....",
            "...sddd..dds....",
            "....sdd..ds.....",
            ".....sd.ds......",
            "......sds.......",
            "................",
            "................",
            "................",
            "................",
        ],
        {"s": C["steel_dark"], "d": C["stone_mid"]},
    )

    # 7,1 curse_eye
    tx, ty = reg("curse_eye", 7, 1)
    draw_pattern(
        tx, ty,
        [
            "................",
            "................",
            "................",
            ".....ppppp......",
            "...ppphhhppp....",
            "..pphddrrdhpp...",
            ".pphdrrrrrdhpp..",
            ".pphdrhrrrdhpp..",
            "..pphddrrdhpp...",
            "...ppphhhppp....",
            ".....ppppp......",
            "................",
            "................",
            "................",
            "................",
            "................",
        ],
        {"p": C["purple_dark"], "h": C["purple"], "d": C["ink"], "r": C["red"]},
    )

    # 8,1 clock
    tx, ty = reg("clock", 8, 1)
    draw_pattern(
        tx, ty,
        [
            "................",
            ".....ggggg......",
            "....gsssssg.....",
            "...gsdddddsg....",
            "..gsdddpdddsg...",
            "..gsdddpdddsg...",
            "..gsdddpdddsg...",
            "..gsdddpppdsg...",
            "..gsdddddddsg...",
            "...gsdddddsg....",
            "....gsssssg.....",
            ".....ggggg......",
            "................",
            "................",
            "................",
            "................",
        ],
        {"g": C["gold"], "s": C["steel_hi"], "d": C["ink"], "p": C["paper"]},
    )

    # 9,1 trophy
    tx, ty = reg("trophy", 9, 1)
    draw_pattern(
        tx, ty,
        [
            "................",
            "...ggggggggg....",
            "..gghhhhhhhgg...",
            ".g.gghhhhhgg.g..",
            ".g.ggggggggg.g..",
            "..gg.ggggg.gg...",
            ".....ggggg......",
            "......ggg.......",
            "......ggg.......",
            ".....ggggg......",
            "....ddddddd.....",
            "...ddddddddd....",
            "................",
            "................",
            "................",
            "................",
        ],
        {"g": C["gold"], "h": C["gold_hi"], "d": C["gold_dark"]},
    )

    # 10,1 key_icon
    tx, ty = reg("key_icon", 10, 1)
    draw_pattern(
        tx, ty,
        [
            "................",
            "................",
            "....ggggg.......",
            "...gh...hg......",
            "...gh...hg......",
            "....ggggg.......",
            "......gg........",
            "......gg........",
            "......gggg......",
            "......gg........",
            "......ggggg.....",
            "......gg........",
            "................",
            "................",
            "................",
            "................",
        ],
        {"g": C["gold"], "h": C["gold_hi"]},
    )

    # 11..14,1 rarity gems
    gem_shape = [
        "................",
        "................",
        "......hh........",
        ".....haah.......",
        "....haaahh......",
        "...haaaaddh.....",
        "..haaaaadddh....",
        "..haaaaadddh....",
        "...haaaaddh.....",
        "....haaadh......",
        ".....haah.......",
        "......dd........",
        "................",
        "................",
        "................",
        "................",
    ]
    for idx, (name, base, hi, dk) in enumerate([
        ("gem_common", C["steel"], C["steel_hi"], C["steel_dark"]),
        ("gem_rare", C["jade"], C["jade_hi"], C["jade_dark"]),
        ("gem_epic", C["purple"], C["purple_hi"], C["purple_dark"]),
        ("gem_legend", C["gold"], C["gold_hi"], C["gold_dark"]),
    ], start=11):
        tx, ty = reg(name, idx, 1)
        draw_pattern(tx, ty, gem_shape, {"a": base, "h": hi, "d": dk})

    # --- Row 2: OpenMap Room Icons ---
    room_specs = [
        ("room_start", C["jade"], [
            "................",
            "......jjjj......",
            "....jjhhhhjj....",
            "...jj......jj...",
            "...j..dddd..j...",
            "...j..dhhd..j...",
            "...j..dhhd..j...",
            "...j..dddd..j...",
            "...j..dddd..j...",
            "...j..dddd..j...",
            "..jjjjjjjjjjjj..",
            "................",
        ]),
        ("room_boss", C["red"], [
            "................",
            "..r..........r..",
            "..rr..rrrr..rr..",
            "...rrrrrrrrrr...",
            "...rhhhhhhhhh...",
            "...rhhddhddr....",
            "...rhhddhddr....",
            "...rrrrrrrrr....",
            "....rr.rr.rr....",
            "....rr.rr.rr....",
            "................",
        ]),
        ("room_shop", C["gold"], [
            "................",
            ".....gggggg.....",
            "....gghhhhgg....",
            ".....gggggg.....",
            "...gggggggggg...",
            "..ggghhhhhhggg..",
            "..ggghdggdhggg..",
            "..ggghhhhhhggg..",
            "..gggggggggggg..",
            "...gggggggggg...",
            "....dddddddd....",
        ]),
        ("room_bloodshop", C["red"], [
            "................",
            "...rrrrrrrrrr...",
            "...rhhhhhhhhh...",
            "....rrrrrrrr....",
            ".....rrrrrr.....",
            "......rrrr......",
            ".......rr.......",
            ".......rr.......",
            ".....rrrrrr.....",
            "....dddddddd....",
            "................",
        ]),
        ("room_altar", C["purple"], [
            "................",
            ".......rr.......",
            "......rrrr......",
            ".......rr.......",
            "..pppppppppppp..",
            "..phhhhhhhhhhp..",
            "....pppppppp....",
            "....ppddddpp....",
            "....ppddddpp..",
            "..pppppppppppp..",
            "................",
        ]),
        ("room_bonfire", C["orange"], [
            "................",
            ".......hh.......",
            "......hhhh......",
            ".....hhoooh.....",
            "....hooooooh....",
            "....oorrrroo....",
            ".....orrrro.....",
            "......rrrr......",
            "...dd..dd..dd...",
            "..dddddddddddd..",
            "................",
        ]),
        ("room_blacksmith", C["steel"], [
            "................",
            "................",
            "..hhhhhhhhhhhh..",
            ".hhhhhhhhhhhhh..",
            "...ssssssssss...",
            ".....ssssss.....",
            ".....ssssss.....",
            "....ssssssss....",
            "..ssssssssssss..",
            "..dddddddddddd..",
            "................",
        ]),
        ("room_crypt", C["purple"], [
            "................",
            ".....pppppp.....",
            "...ppphhhhppp...",
            "..ppddddddddpp..",
            "..ppd......dpp..",
            "..ppd..hh..dpp..",
            "..ppd..hh..dpp..",
            "..ppd......dpp..",
            "..ppddddddddpp..",
            ".pppppppppppppp.",
            "................",
        ]),
        ("room_vault", C["gold"], [
            "................",
            "..gggggggggggg..",
            "..ghhhhhhhhhhg..",
            "..ghddddddddhg..",
            "..ghddggggddhg..",
            "..ghddgddgddhg..",
            "..ghdddggdddhg..",
            "..ghdddggdddhg..",
            "..ghddddddddhg..",
            "..gggggggggggg..",
            "................",
        ]),
        ("room_chest", C["gold"], [
            "................",
            "................",
            "..dddddddddddd..",
            "..dggggggggggd..",
            "..dghhhhhhhhgd..",
            "..ddddggggdddd..",
            "..dggdgddgdggd..",
            "..dggdggggdggd..",
            "..dggggggggggd..",
            "..dddddddddddd..",
            "................",
        ]),
        ("room_challenge", C["gold"], [
            "................",
            "..gggggggggggg..",
            "...ghhhhhhhhg...",
            "....ggddddgg....",
            ".....ggddgg.....",
            "......gggg......",
            ".....ggddgg.....",
            "....ggghhggg....",
            "...ghhhhhhhhg...",
            "..gggggggggggg..",
            "................",
        ]),
        ("room_angel", C["blue"], [
            "................",
            ".hh..........hh.",
            ".hhh..gggg..hhh.",
            "..hhh.ghhg.hhh..",
            "..hhhhgggg.hhh..",
            "...hhhhhhhhhh...",
            "....hhbbbbhh....",
            ".....bbbbbb.....",
            "......bbbb......",
            "................",
            "................",
        ]),
        ("room_exit", C["jade"], [
            "................",
            "..jjjjjjjjjjjj..",
            "..jhhhhhhhhhhj..",
            "..jhddddddddhj..",
            "..jhdjjjjjjdhj..",
            "..jhdjhhhhjdhj..",
            "..jhdjhddhjdhj..",
            "..jhdjhhhhjdhj..",
            "..jhddddddddhj..",
            "..jjjjjjjjjjjj..",
            "................",
        ]),
    ]
    for idx, (name, main_c, pat) in enumerate(room_specs):
        tx, ty = reg(name, idx, 2)
        pal = {
            "j": C["jade"], "h": C["paper"], "d": C["ink"], "r": C["red"],
            "g": C["gold"], "p": C["purple"], "o": C["orange"], "s": C["steel"], "b": C["blue"],
        }
        draw_pattern(tx, ty, pat, pal)

    # --- Row 3: Artifact Icons ---
    art_specs = [
        ("art_crystal_ball", [
            "................",
            ".....bbbbbb.....",
            "...bbhhhhhhbb...",
            "..bbhhbbbbhhbb..",
            "..bhbbbbbbbbhb..",
            "..bhbbbbbbbbhb..",
            "...bbbbbbbbbb...",
            "....bbbbbbbb....",
            ".....gggggg.....",
            "....ggddddgg....",
            "...gggggggggg...",
            "................",
        ]),
        ("art_devils_dice", [
            "................",
            "..rrrrrrrrrrrr..",
            "..rhhhhhhhhhhr..",
            "..rhrrddddrrhr..",
            "..rhddddddddhr..",
            "..rhdhhddhhdhr..",
            "..rhddddddddhr..",
            "..rhddhhhhddhr..",
            "..rhddddddddhr..",
            "..rrrrrrrrrrrr..",
            "................",
        ]),
        ("art_metal_detector", [
            "................",
            "........gggg....",
            ".......gghhgg...",
            "......gg....gg..",
            ".....ss.........",
            "....ss..........",
            "...ss...........",
            "..jjjjj.........",
            ".jjhhhjj........",
            "..jjjjj.........",
            "................",
        ]),
        ("art_scythe", [
            "................",
            "....hhhhhhhhh...",
            "...hhsssssssh...",
            "..hss.......s...",
            "..hs.....gg.....",
            "........gg......",
            ".......gg.......",
            "......gg........",
            ".....gg.........",
            "....gg..........",
            "...gg...........",
        ]),
        ("art_drill", [
            "................",
            "......hhhh......",
            ".....hsssss.....",
            ".....sggggs.....",
            "....ssggggss....",
            ".....ssssss.....",
            "......ssss......",
            ".......ss.......",
            ".......gg.......",
            "......gggg......",
            "................",
        ]),
        ("art_magic_staff", [
            "................",
            "......pppp......",
            ".....pphhpp.....",
            "....pphhhhpp....",
            ".....pppppp.....",
            ".......gg.......",
            ".......gg.......",
            ".......gg.......",
            ".......gg.......",
            ".......gg.......",
            "......gggg......",
        ]),
        ("art_hourglass", [
            "................",
            "...gggggggggg...",
            "....gbbbbbbg....",
            ".....gbbbbg.....",
            "......gbbg......",
            ".......gg.......",
            "......ghhg......",
            ".....ghhhhg.....",
            "....ghhhhhhg....",
            "...gggggggggg...",
            "................",
        ]),
    ]
    for idx, (name, pat) in enumerate(art_specs):
        tx, ty = reg(name, idx, 3)
        pal = {
            "b": C["blue"], "h": C["paper"], "g": C["gold"], "d": C["ink"],
            "r": C["red"], "s": C["steel"], "j": C["jade"], "p": C["purple"],
        }
        draw_pattern(tx, ty, pat, pal)


def write_png(path: Path, width: int, height: int, rgba_bytes: bytes) -> None:
    def chunk(tag: bytes, data: bytes) -> bytes:
        return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF)

    raw = bytearray()
    stride = width * 4
    for y in range(height):
        raw.append(0)  # filter type 0
        raw.extend(rgba_bytes[y * stride : (y + 1) * stride])
    ihdr = struct.pack(">IIBBBBB", width, height, 8, 6, 0, 0, 0)
    png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", ihdr) + chunk(b"IDAT", zlib.compress(bytes(raw), 9)) + chunk(b"IEND", b"")
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(png)


def write_lua_manifest() -> None:
    lines = [
        "-- Auto-generated by dev/build_sweeper_atlas.py — crisp 16x16 pixel atlas coordinates.",
        "local M = {",
        f'    path = "sprites/sweeper_atlas.png",',
        f"    width = {W},",
        f"    height = {H},",
        f"    tile = {TILE},",
        "    frames = {",
    ]
    for name, (tx, ty) in sorted(SLOTS.items()):
        lines.append(f'        ["{name}"] = {{ x = {tx * TILE}, y = {ty * TILE}, w = {TILE}, h = {TILE} }},')
    lines.extend(["    },", "}", "return M", ""])
    ATLAS_LUA.write_text("\n".join(lines), encoding="utf-8")


def main() -> None:
    build_tiles()
    write_png(ATLAS_PNG, W, H, bytes(pixels))
    write_lua_manifest()
    print(f"Generated {ATLAS_PNG} ({W}x{H}, {len(SLOTS)} sprites) and {ATLAS_LUA}")


if __name__ == "__main__":
    main()
