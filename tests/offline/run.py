#!/usr/bin/env python3
"""Runs the server checks outside Studio with the Luau CLI and a mock of the Roblox APIs they
use (tests/offline/mock.luau). Mock evidence only: no engine, DataStore, network or player.

Usage: python3 -I tests/offline/run.py [check.luau ...]
The Luau CLI (https://github.com/luau-lang/luau/releases) must be on PATH or named by $LUAU.
With no arguments it runs the checks listed in DEFAULT_CHECKS.
"""

import os
import pathlib
import subprocess
import sys
import tempfile

ROOT = pathlib.Path(__file__).resolve().parents[2]
DEFAULT_CHECKS = [
    "tests/tutorial_bonus_check.luau",
    "tests/save_settlement_check.luau",
    "tests/save_backend_check.luau",
    "tests/load_retry_check.luau",
    "tests/summary_lines_check.luau",
    "tests/summary_plan_check.luau",
    "tests/motion_check.luau",
    "tests/style_check.luau",
    "tests/motion_order_check.luau",
    "tests/layout_result_check.luau",
    "tests/prep_check.luau",
    "tests/cut_check.luau",
    "tests/cut_replay_check.luau",
    "tests/cut_stroke_check.luau",
    "tests/cut_budget_check.luau",
    "tests/cut_feel_check.luau",
    "tests/cut_branch_check.luau",
    "tests/cut_leniency_check.luau",
    "tests/cut_advice_check.luau",
    "tests/make_check.luau",
    "tests/flour_gauge_check.luau",
    "tests/make_step_cell_check.luau",
    "tests/make_strip_check.luau",
    "tests/make_guide_check.luau",
    "tests/hud_plan_check.luau",
    "tests/xp_bar_check.luau",
    "tests/next_step_check.luau",
    "tests/result_advice_check.luau",
    "tests/paper_card_check.luau",
    "tests/screen_area_check.luau",
    "tests/roll_drag_check.luau",
    "tests/roll_option_b_check.luau",
    "tests/sauce_cheese_check.luau",
    "tests/sauce_cover_check.luau",
    "tests/sauce_surface_check.luau",
    "tests/sauce_advice_check.luau",
    "tests/sauce_saved_check.luau",
    "tests/cheese_pour_check.luau",
    "tests/cheese_coach_check.luau",
    "tests/grade_plan_check.luau",
    "tests/cheese_map_check.luau",
    "tests/cheese_advice_check.luau",
    "tests/grade_check.luau",
    "tests/scoring_check.luau",
    "tests/serve_gate_check.luau",
    "tests/serve_sequence_check.luau",
    "tests/serve_reaction_check.luau",
    "tests/order_crowd_check.luau",
    "tests/menu_check.luau",
    "tests/progression_check.luau",
    "tests/level_up_plan_check.luau",
    "tests/shop_check.luau",
    "tests/customer_tip_check.luau",
    "tests/tip_jar_plan_check.luau",
    "tests/goals_check.luau",
    "tests/day_cards_check.luau",
    "tests/nav_plan_check.luau",
    # After motion_order_check: it swaps in its own stand-in Heartbeat and puts the old one back.
    "tests/screen_change_check.luau",
    # Last: it starts CustomerLooks, after which arrivals in any later check would find looks.
    "tests/looks_folder_check.luau",
    # After it: needs customers to arrive, so it starts CustomerLooks too (start is idempotent).
    "tests/snapshot_sync_check.luau",
    "tests/awning_plan_check.luau",
    "tests/bench_plan_check.luau",
    "tests/intro_plan_check.luau",
]


def long_string(text):
    level = 0
    while ("]" + "=" * level + "]") in text:
        level += 1
    eq = "=" * level
    # A long string drops one leading newline, so keep the first line intact.
    return "[" + eq + "[\n" + text + "]" + eq + "]"


def main():
    checks = sys.argv[1:] or DEFAULT_CHECKS
    sources = sorted(p for p in (ROOT / "src").rglob("*.luau"))
    out = ["local SOURCES = {"]
    for p in sources:
        rel = p.relative_to(ROOT).as_posix()
        out.append("[ %s ] = %s," % (long_string(rel), long_string(p.read_text(encoding="utf-8"))))
    out.append("}")
    out.append("local TESTS = {")
    for c in checks:
        text = (ROOT / c).read_text(encoding="utf-8")
        out.append("{ path = %s, source = %s }," % (long_string(c), long_string(text)))
    out.append("}")
    out.append((ROOT / "tests/offline/mock.luau").read_text(encoding="utf-8"))
    luau = os.environ.get("LUAU", "luau")
    with tempfile.TemporaryDirectory() as tmp:
        bundle = pathlib.Path(tmp) / "bundle.luau"
        bundle.write_text("\n".join(out), encoding="utf-8")
        result = subprocess.run([luau, str(bundle)])
    sys.exit(result.returncode)


if __name__ == "__main__":
    main()
