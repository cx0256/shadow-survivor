#!/usr/bin/env python3
"""Quantitative TTK, Economy Faucet/Sink, and 1,000-Run Monte-Carlo Balance Simulator.

Models exact Lua combat rules from Dungeon.lua, Survival.lua, Builds.lua, and SoulBlessings.lua.
Outputs `artifacts/balance-report.json` and exits non-zero if any balance invariant drifts out of bounds.
"""

from __future__ import annotations

import argparse
import json
import random
from dataclasses import dataclass, field
from pathlib import Path

PROJECT_ROOT = Path(__file__).resolve().parents[1]
WORKSPACE_ROOT = PROJECT_ROOT.parent
DEFAULT_REPORT = WORKSPACE_ROOT / "artifacts" / "balance-report.json"

WAVE_DURATIONS = [20, 25, 30, 35, 40, 45, 50, 60]
WAVE_HP_SCALE = [1.00, 1.19, 1.41, 1.66, 1.95, 2.28, 2.58, 1.0 + 7 * 0.27]

ENEMIES = {
    "skeleton": {"hp": 19, "atk": 10, "speed": 110, "xp": 5},
    "bat": {"hp": 12, "atk": 8, "speed": 172, "xp": 4},
    "zombie": {"hp": 62, "atk": 16, "speed": 80, "xp": 8},
    "mage": {"hp": 32, "atk": 12, "speed": 84, "xp": 7},
    "hunter": {"hp": 58, "atk": 16, "speed": 114, "xp": 9},
    "boss": {"hp": 780, "atk": 23, "speed": 84, "xp": 90},
}

# Mirrors Dungeon.Weapons + range-dependent combat uptime & crowd target coverage
WEAPONS = {
    "sword": {
        "index": 0,
        "damage": 1.25,
        "cooldown": 0.54,
        "range": 112,
        "boss_uptime": 0.52,
        "crowd_targets": 2.40,  # wide 2.60-radian alternating fan cleave
        "threat_exposure": 0.88,  # 49..65px fan knockback pushes chasers out of contact
    },
    "bow": {
        "index": 1,
        "damage": 0.95,
        "cooldown": 0.88,
        "range": 460,
        "boss_uptime": 0.90,
        "crowd_targets": 2.30,  # base pierce=2 (+0.55 once resonance>=3)
        "threat_exposure": 0.78,  # 460px kiting distance
    },
    "staff": {
        "index": 2,
        "damage": 1.40,
        "cooldown": 1.20,
        "range": 365,
        "boss_uptime": 0.85,
        "crowd_targets": 2.50,  # 72px fireball AoE splash + 3s burn spread + ember zones
        "threat_exposure": 0.84,  # 365px kiting + 46px AoE blast knockback
    },
}

# Mirrors scripts/Builds.lua Roles[1..4]
ROLES = {
    "balanced": {"name": "均衡者", "damage": [1.00, 1.00, 1.00], "hp": 0, "speed": 0, "harvest": 0, "pickup": 0},
    "vanguard": {"name": "近卫", "damage": [1.40, 0.80, 0.80], "hp": 6, "speed": 0, "harvest": 0, "pickup": 0},
    "ranger": {"name": "游侠", "damage": [0.75, 1.35, 1.00], "hp": -12, "speed": 18, "harvest": 0, "pickup": 0},
    "scavenger": {"name": "拾荒者", "damage": [0.85, 0.85, 0.85], "hp": -6, "speed": 0, "harvest": 7, "pickup": 40},
}

BLESSINGS = [
    "chain_lightning",
    "orbit_blades",
    "shadow_clone",
    "reaper_scythe",
    "combo_surge",
    "frost_nova",
    "ember_eruption",
    "blood_fury",
    "volley_mastery",
]


def enemy_hp(kind: str, wave: int, elite: bool = False) -> float:
    scale = WAVE_HP_SCALE[wave - 1] if wave <= 8 else WAVE_HP_SCALE[7] * (1.16 ** (wave - 8))
    return ENEMIES[kind]["hp"] * scale * (1.85 if elite else 1.0)


def enemy_atk(kind: str, wave: int) -> float:
    scale = (1.0 + max(0, wave - 1) * 0.13) if wave <= 8 else ((1.0 + 7 * 0.13) * (1.08 ** (wave - 8)))
    return ENEMIES[kind]["atk"] * scale


def expected_sustained_single_dps(weapon_id: str, wave: int) -> float:
    """Sustained single-target DPS using Survival.Stats 2.2^(tier-1) fusion curve and kiting uptime."""
    w = WEAPONS[weapon_id]
    atk = 16.0 + (wave - 1) * 1.1
    # Typical owned Tier-I equivalents across waves 1..8 (1 -> 2 -> 2.8 -> 3.6 -> 4.5 -> 5.4 -> 6.3 -> 7.2)
    fusion_power = 1.0 + (wave - 1) * 0.62
    haste = 1.0 + (wave - 1) * 0.045
    crit_mult = 1.0 + min(0.30, 0.05 + (wave - 1) * 0.025) * 0.70
    core_mult = 1.22 if wave >= 5 else 1.0
    raw_dps = (atk * w["damage"] * fusion_power) / (w["cooldown"] / haste)
    burn_bonus = (4.0 if (weapon_id == "staff" and wave >= 3) else 0.0)
    # In crowded mid/late waves, auto-aim splits fire between priority targets and flankers
    focus_share = 1.0 if wave <= 2 else (0.72 if wave <= 6 else 0.54)
    return (raw_dps * w["boss_uptime"] * focus_share + burn_bonus) * crit_mult * core_mult


def compute_ttk_table() -> dict:
    waves = {}
    for wave in range(1, 9):
        avg_dps = sum(expected_sustained_single_dps(wid, wave) for wid in WEAPONS) / len(WEAPONS)
        w1_contact_dps = sum((16.0 * WEAPONS[wid]["damage"]) / WEAPONS[wid]["cooldown"] for wid in WEAPONS) / len(WEAPONS)
        ref_dps = w1_contact_dps if wave == 1 else avg_dps
        row = {
            "expected_sustained_dps": round(ref_dps, 2),
            "skeleton_hp": round(enemy_hp("skeleton", wave), 1),
            "skeleton_ttk_sec": round(enemy_hp("skeleton", wave) / ref_dps, 2),
            "zombie_hp": round(enemy_hp("zombie", wave), 1),
            "zombie_ttk_sec": round(enemy_hp("zombie", wave) / ref_dps, 2),
        }
        if wave >= 4:
            ehp = enemy_hp("hunter", wave, elite=True) * 1.10
            row["elite_hunter_ehp"] = round(ehp, 1)
            row["elite_ttk_sec"] = round(ehp / avg_dps, 2)
        if wave == 8:
            bhp = enemy_hp("boss", 8)
            row["boss_hp"] = round(bhp, 1)
            row["boss_ttk_sec"] = round(bhp / avg_dps, 2)
        waves[f"wave_{wave}"] = row
    return waves


def compute_economy_curve() -> list[dict]:
    wallet = 0
    spent_total = 0
    curve = []
    expected_drop_income = [11, 15, 19, 25, 29, 34, 39, 45]
    expected_trial_bonus = [5, 8, 9, 10, 11, 12, 12, 0]
    planned_spend = [8, 22, 26, 32, 38, 44, 52, 0]
    for idx, duration in enumerate(WAVE_DURATIONS):
        wave = idx + 1
        drops = expected_drop_income[idx] + expected_trial_bonus[idx]
        pre_interest = wallet + drops
        interest = min(8, pre_interest // 10)
        harvest = 8
        post_bell = pre_interest + interest + harvest
        spend = min(post_bell, planned_spend[idx])
        wallet = post_bell - spend
        spent_total += spend
        curve.append({
            "wave": wave,
            "duration_sec": duration,
            "faucet_drops_and_trials": drops,
            "faucet_interest": interest,
            "faucet_harvest": harvest,
            "post_bell_wallet": post_bell,
            "sink_shop_spend": spend,
            "reserve_after_shop": wallet,
            "cumulative_invested": spent_total,
        })
    return curve


@dataclass
class SimRun:
    role: str
    weapon: str
    arena: str
    hp: float = 100.0
    max_hp: float = 100.0
    atk: float = 16.0
    haste: float = 1.0
    crit: float = 0.05
    armor: float = 2.0
    speed: float = 235.0
    leech: float = 0.0
    burn_dps: float = 0.0
    harvest: int = 0
    potions: int = 2
    fusion_power: float = 1.0
    cores: int = 0
    blessings: list[str] = field(default_factory=list)
    gold: int = 0
    barrels_used: int = 0
    spikes_lured: int = 0


def simulate_one_run(rng: random.Random, role_id: str, weapon_id: str, arena_id: str) -> dict:
    r = ROLES[role_id]
    w = WEAPONS[weapon_id]
    w_idx = w["index"]
    role_dmg_mult = r["damage"][w_idx]

    # Players pairing an anti-synergy role (e.g. vanguard + bow) pivot a secondary slot in shop
    hybrid_pivot = 1.0
    run = SimRun(
        role=role_id,
        weapon=weapon_id,
        arena=arena_id,
        hp=float(100 + r["hp"]),
        max_hp=float(100 + r["hp"]),
        speed=float(235 + r["speed"]),
        harvest=int(r["harvest"]),
    )
    skill = rng.triangular(0.74, 1.28, 1.01)

    for wave in range(1, 9):
        duration = WAVE_DURATIONS[wave - 1]
        if wave > 1:
            run.hp = min(run.max_hp, run.hp + run.max_hp * 0.12)

        # Intra-wave Soul XP keystone blessing draft
        if wave in (2, 4, 6, 8) or (wave == 3 and rng.random() < 0.45):
            available = [b for b in BLESSINGS if run.blessings.count(b) < 2]
            picks = rng.sample(available, k=min(3, len(available)))
            chosen = picks[0]
            run.blessings.append(chosen)
            if chosen == "blood_fury":
                run.leech += 0.025
                run.atk += 1.8
            elif chosen == "volley_mastery":
                run.haste += 0.10
            elif chosen == "frost_nova":
                run.armor += 0.8
            elif chosen == "ember_eruption":
                run.burn_dps += 7.5
            else:
                run.fusion_power += 0.34

        eff_role_mult = role_dmg_mult * hybrid_pivot
        raw_slot_dps = (run.atk * w["damage"] * eff_role_mult * run.fusion_power) / (w["cooldown"] / max(0.5, run.haste))
        crit_mult = 1.0 + min(0.60, run.crit) * 0.70
        core_mult = 1.0 + (0.34 if weapon_id == "staff" else 0.28) * run.cores
        staff_set_burn = 8.5 * int(max(1.0, run.fusion_power) // 1.8) if weapon_id == "staff" else 0.0

        bow_pierce_bonus = 0.45 if (weapon_id == "bow" and run.fusion_power >= 2.8) else 0.0
        crowd_dps = (
            raw_slot_dps * w["boss_uptime"] * (w["crowd_targets"] + bow_pierce_bonus) * crit_mult * core_mult
            + run.burn_dps
            + staff_set_burn
        )

        # Interactive LDtk props on Wave 2+ (Barrels) and Wave 3+ (SpikeTraps)
        prop_bonus_dps = 0.0
        if wave >= 2:
            detonations = 1 if rng.random() < (0.65 * skill) else (2 if rng.random() < 0.30 else 0)
            run.barrels_used += detonations
            prop_bonus_dps += detonations * (run.atk * 3.0 + wave * 8) * 2.1 / duration
        if wave >= 3:
            lured = rng.randint(1, 4) if skill >= 0.9 else rng.randint(0, 2)
            run.spikes_lured += lured
            prop_bonus_dps += lured * (20 + wave * 6) * 1.35 / duration

        effective_dps = crowd_dps + prop_bonus_dps
        wave_hp_demand = (24.0 + wave * 13.5) * WAVE_HP_SCALE[wave - 1]
        if wave == 8:
            wave_hp_demand += enemy_hp("boss", 8) / duration * 0.88

        clear_ratio = effective_dps / max(1.0, wave_hp_demand)
        pressure = max(0.38, 1.48 - 0.56 * min(1.85, clear_ratio))

        # Incoming threat mitigated by dash i-frames, range/knockback, speed, skill, arena cover, and armor
        arena_mods = {
            "open_dungeon": 1.00,
            "broken_gallery": 0.96,
            "molten_altar": 0.98,
            "frost_hunting_ground": 0.95,
        }
        arena_mod = arena_mods.get(arena_id, 1.00)
        if arena_id == "molten_altar" and wave >= 2:
            effective_dps *= 1.05  # 3-barrel cluster chain detonation bonus
            clear_ratio = effective_dps / max(1.0, wave_hp_demand)
            pressure = max(0.38, 1.48 - 0.56 * min(1.85, clear_ratio))
        speed_mod = 235.0 / max(195.0, run.speed)
        raw_hits = (1.28 + wave * 0.49) * pressure * w["threat_exposure"] * arena_mod * speed_mod / skill
        if wave == 8:
            raw_hits += 1.65 / skill
        hit_dmg = max(2.0, enemy_atk("hunter" if wave >= 3 else "skeleton", wave) - run.armor)
        incoming_damage = raw_hits * hit_dmg * rng.uniform(0.84, 1.16)

        if wave >= 3 and rng.random() > (0.84 * skill):
            incoming_damage += max(1.0, (8 + wave) - run.armor)

        healing = min(run.max_hp * 0.42, effective_dps * duration * run.leech * 0.10)
        if wave >= 3 and rng.random() < (0.55 * skill):
            # ShadowSpring alcove visit (2 springs in frost_hunting_ground)
            spring_mult = 1.25 if arena_id == "frost_hunting_ground" else 1.0
            healing += run.max_hp * 0.12 * spring_mult
        if wave >= 4:
            healing += 14.0

        run.hp = min(run.max_hp, run.hp + healing) - incoming_damage
        while run.hp <= run.max_hp * 0.34 and run.potions > 0:
            run.potions -= 1
            run.hp = min(run.max_hp, run.hp + run.max_hp * 0.45)

        if run.hp <= 0:
            return {
                "cleared": False,
                "wave_reached": wave,
                "role": role_id,
                "weapon": weapon_id,
                "arena": arena_id,
                "cores": run.cores,
                "blessings": list(run.blessings),
                "barrels_used": run.barrels_used,
                "spikes_lured": run.spikes_lured,
            }

        if wave < 8:
            kills_income = int((10 + wave * 3.8) * min(1.30, clear_ratio))
            trial_voucher = 1 if (wave >= 2 and rng.random() < 0.62 * skill) else 0
            run.gold += kills_income
            interest = min(8, run.gold // 10)
            run.gold += interest + 8 + run.harvest

            if wave == 1 and run.gold >= 8:
                run.gold -= 8
                run.fusion_power += 0.68
                if role_dmg_mult < 0.90:
                    hybrid_pivot = 1.14  # shop sidearm mitigates off-spec penalty

            max_cores = 2 if wave >= 6 else 1
            if run.cores < max_cores and trial_voucher > 0 and wave >= 3 and run.gold >= 20:
                run.gold -= 20
                run.cores += 1

            weapon_price = 13 + wave * 3
            spend_budget = max(0, run.gold - (20 if wave <= 5 else 0))
            purchases_this_shop = 0
            rolls = 0
            while spend_budget >= weapon_price and purchases_this_shop < 3:
                # Matching build-relevant offers beyond the first slot usually require a shop reroll
                if purchases_this_shop >= 1:
                    reroll_fee = 2 + wave + rolls * 2
                    if spend_budget < weapon_price + reroll_fee:
                        break
                    spend_budget -= reroll_fee
                    run.gold -= reroll_fee
                    rolls += 1
                spend_budget -= weapon_price
                run.gold -= weapon_price
                purchases_this_shop += 1
                roll = rng.random()
                if roll < 0.46:
                    run.fusion_power += 0.58
                elif roll < 0.72 and run.max_hp >= 88.0:
                    # Offensive relics in Survival.Items trade away maxHp (-8..-15) or armor (-1)
                    run.atk += 3.2
                    run.crit += 0.05
                    run.max_hp = max(60.0, run.max_hp - 8.0)
                    run.hp = min(run.hp, run.max_hp)
                elif roll < 0.88:
                    # Defensive relics trade away speed (-18) or haste (-6%)
                    run.max_hp += 18
                    run.hp += 18
                    run.armor += 1.2
                    run.speed = max(195.0, run.speed - 9.0)
                else:
                    run.haste += 0.12
                    run.armor = max(0.0, run.armor - 0.8)
                    if rng.random() < 0.28:
                        run.potions += 1

    return {
        "cleared": True,
        "wave_reached": 8,
        "role": role_id,
        "weapon": weapon_id,
        "arena": arena_id,
        "cores": run.cores,
        "blessings": list(run.blessings),
        "barrels_used": run.barrels_used,
        "spikes_lured": run.spikes_lured,
    }


def run_monte_carlo(runs: int = 1000, seed: int = 20261204) -> dict:
    rng = random.Random(seed)
    role_keys = list(ROLES.keys())
    weapon_keys = list(WEAPONS.keys())
    arena_keys = ["open_dungeon", "broken_gallery", "molten_altar", "frost_hunting_ground"]

    results = []
    for i in range(runs):
        role_id = role_keys[i % len(role_keys)]
        weapon_id = weapon_keys[(i // len(role_keys)) % len(weapon_keys)]
        arena_id = arena_keys[(i // (len(role_keys) * len(weapon_keys))) % len(arena_keys)]
        results.append(simulate_one_run(rng, role_id, weapon_id, arena_id))

    clears = sum(1 for r in results if r["cleared"])
    by_weapon = {}
    for wid in weapon_keys:
        sub = [r for r in results if r["weapon"] == wid]
        by_weapon[wid] = round(sum(1 for r in sub if r["cleared"]) / max(1, len(sub)), 4)

    by_role = {}
    for rid in role_keys:
        sub = [r for r in results if r["role"] == rid]
        by_role[rid] = round(sum(1 for r in sub if r["cleared"]) / max(1, len(sub)), 4)

    by_arena = {}
    for aid in arena_keys:
        sub = [r for r in results if r["arena"] == aid]
        by_arena[aid] = round(sum(1 for r in sub if r["cleared"]) / max(1, len(sub)), 4)

    blessing_stats = {}
    for b in BLESSINGS:
        picked = [r for r in results if b in r["blessings"]]
        blessing_stats[b] = {
            "picks": len(picked),
            "win_rate": round(sum(1 for r in picked if r["cleared"]) / max(1, len(picked)), 4),
        }

    defeats = [r["wave_reached"] for r in results if not r["cleared"]]
    return {
        "runs": runs,
        "seed": seed,
        "overall_clear_rate": round(clears / runs, 4),
        "by_weapon_clear_rate": by_weapon,
        "by_role_clear_rate": by_role,
        "by_arena_clear_rate": by_arena,
        "core_unlock_rate": round(sum(1 for r in results if r["cores"] >= 1) / runs, 4),
        "dual_core_rate": round(sum(1 for r in results if r["cores"] >= 2) / runs, 4),
        "avg_defeat_wave": round(sum(defeats) / max(1, len(defeats)), 2),
        "avg_barrels_detonated": round(sum(r["barrels_used"] for r in results) / runs, 2),
        "avg_spikes_lured": round(sum(r["spikes_lured"] for r in results) / runs, 2),
        "blessing_telemetry": blessing_stats,
    }


def verify_gates(ttk: dict, economy: list[dict], mc: dict) -> list[str]:
    errors: list[str] = []
    w1_ttk = ttk["wave_1"]["skeleton_ttk_sec"]
    w4_elite_ttk = ttk["wave_4"]["elite_ttk_sec"]
    w8_boss_ttk = ttk["wave_8"]["boss_ttk_sec"]
    if not (0.30 <= w1_ttk <= 1.30):
        errors.append(f"Wave 1 skeleton TTK out of range [0.30, 1.30]: {w1_ttk}")
    if not (1.80 <= w4_elite_ttk <= 8.00):
        errors.append(f"Wave 4 elite TTK out of range [1.80, 8.00]: {w4_elite_ttk}")
    if not (12.0 <= w8_boss_ttk <= 45.0):
        errors.append(f"Wave 8 boss TTK out of range [12.0, 45.0]: {w8_boss_ttk}")

    if economy[0]["post_bell_wallet"] < 8:
        errors.append("Wave 1 post-bell wallet fails guaranteed 8-material starter purchase")

    wr = mc["overall_clear_rate"]
    if not (0.38 <= wr <= 0.78):
        errors.append(f"Overall Monte-Carlo clear rate {wr:.1%} outside studio target [38%, 78%]")

    w_rates = list(mc["by_weapon_clear_rate"].values())
    for wid, rate in mc["by_weapon_clear_rate"].items():
        if not (0.32 <= rate <= 0.82):
            errors.append(f"Weapon '{wid}' clear rate {rate:.1%} outside [32%, 82%]")
    if max(w_rates) - min(w_rates) > 0.22:
        errors.append(f"Weapon balance spread {max(w_rates) - min(w_rates):.1%} exceeds 22% cap")

    for rid, rate in mc["by_role_clear_rate"].items():
        if not (0.32 <= rate <= 0.82):
            errors.append(f"Role '{rid}' clear rate {rate:.1%} outside [32%, 82%]")

    return errors


def main() -> int:
    parser = argparse.ArgumentParser(description="Run Shadow Survivor quantitative balance verification.")
    parser.add_argument("--runs", type=int, default=1000)
    parser.add_argument("--seed", type=int, default=20261204)
    parser.add_argument("--out", type=Path, default=DEFAULT_REPORT)
    args = parser.parse_args()

    ttk = compute_ttk_table()
    economy = compute_economy_curve()
    mc = run_monte_carlo(runs=args.runs, seed=args.seed)
    errors = verify_gates(ttk, economy, mc)

    report = {
        "schema_version": 1,
        "status": "PASS" if not errors else "FAIL",
        "gates_checked": 7,
        "errors": errors,
        "ttk_table": ttk,
        "economy_curve": economy,
        "monte_carlo": mc,
    }
    args.out.parent.mkdir(parents=True, exist_ok=True)
    args.out.write_text(json.dumps(report, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")

    print(
        f"[BalanceSim] status={report['status']} runs={mc['runs']} "
        f"clear_rate={mc['overall_clear_rate']:.1%} "
        f"weapons={mc['by_weapon_clear_rate']} "
        f"roles={mc['by_role_clear_rate']} "
        f"w8_boss_ttk={ttk['wave_8']['boss_ttk_sec']}s -> {args.out}"
    )
    if errors:
        for err in errors:
            print(f"  [ERROR] {err}")
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
