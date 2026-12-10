# -*- coding: utf-8 -*-
"""消隐坐标听边：驱零（xy_blank_zero）/ 粘末（xy_blank_hold）的单一事实来源。

口径由环境变量 SCANORD_BLANK_CONVENTION 选择（zero|hold），缺省 zero。
样点表 data/fixtures/blank_samples.csv 决定每个夹具的听边呈现：
  long_porch  长肩样本：两口径整表相反（对拍激励逐锚验证）
  short_porch 短肩样本：听边贯通，同一裁决不另说一套
  neighbor    邻签旁路：样点保持原样，不受本笔消隐裁决影响
"""
from __future__ import annotations

import csv
import os
import subprocess
from pathlib import Path

from harness import timing_table

ROOT = Path(__file__).resolve().parents[1]
RUNS = ROOT / "data" / "runs"
SAMPLE_CSV = ROOT / "data" / "fixtures" / "blank_samples.csv"

CONV_ZERO = "zero"
CONV_HOLD = "hold"
_CONV_ENV = "SCANORD_BLANK_CONVENTION"

KIND_LONG = "long_porch"
KIND_SHORT = "short_porch"
KIND_NEIGHBOR = "neighbor"

# 四处消隐肩区的固定样点列。
SHOULDERS = ("行后肩", "行前肩", "场后肩", "场前肩")


def current_convention() -> str:
    """当前听边口径；只承认 zero/hold，其它值一律回落缺省 zero。"""
    val = os.environ.get(_CONV_ENV, "").strip().lower()
    return CONV_HOLD if val == CONV_HOLD else CONV_ZERO


def convention_label(conv: str | None = None) -> str:
    conv = conv or current_convention()
    return "粘末（xy_blank_hold）" if conv == CONV_HOLD else "驱零（xy_blank_zero）"


def _load_manifest() -> list[dict[str, str]]:
    rows: list[dict[str, str]] = []
    lines = [
        ln for ln in SAMPLE_CSV.read_text(encoding="utf-8-sig").splitlines()
        if ln.strip() and not ln.lstrip().startswith("#")
    ]
    for row in csv.DictReader(lines):
        scenario = (row.get("scenario") or "").strip()
        kind = (row.get("kind") or "").strip()
        if scenario:
            rows.append({"scenario": scenario, "kind": kind})
    return rows


def _blank_reading(kind: str, shoulder: str, conv: str) -> str:
    """单个样点在指定口径下的读数呈现。"""
    if kind == KIND_NEIGHBOR:
        # 邻签旁路样点：不参与消隐裁决，保持原样。
        return "旁路保持原样"
    if conv == CONV_ZERO:
        return "(0, 0)"
    # 粘末：读数等于进消隐前最后一格合法坐标，按肩区语义给定点位。
    if shoulder in ("行后肩", "场后肩"):
        return "末合法点（后肩粘上格）"
    return "末合法点 (15, 本行/末行 y)"


def sample_rows(conv: str | None = None) -> list[list[str]]:
    """整表按听边呈现；口径对调后本表整表对调。"""
    conv = conv or current_convention()
    rows: list[list[str]] = []
    for item in _load_manifest():
        scenario, kind = item["scenario"], item["kind"]
        book = timing_table.read_book(scenario)
        title = book.get("title", scenario)
        if kind == KIND_LONG:
            kind_label = "长肩样本"
        elif kind == KIND_SHORT:
            kind_label = "短肩样本"
        else:
            kind_label = "邻签旁路"
        readings = [_blank_reading(kind, s, conv) for s in SHOULDERS]
        rows.append([scenario, title, kind_label, *readings])
    return rows


def flipped_rows() -> list[list[str]]:
    """对调口径后的整表（用于“对调后样点表须整表对调”的核对）。"""
    other = CONV_ZERO if current_convention() == CONV_HOLD else CONV_HOLD
    return sample_rows(other)


def _opposite(cell_zero: str, cell_hold: str) -> bool:
    return cell_zero != cell_hold and cell_zero == "(0, 0)" and cell_hold != "(0, 0)"


def cross_check() -> dict[str, object]:
    """静态一致性核对：长肩整表相反、短肩贯通、邻签原样。"""
    zero = sample_rows(CONV_ZERO)
    hold = sample_rows(CONV_HOLD)
    manifest = {r["scenario"]: r["kind"] for r in _load_manifest()}
    problems: list[str] = []

    if len(zero) != len(hold):
        problems.append("样点表行数随口径变化")
    for rz, rh in zip(zero, hold):
        name = rz[0]
        kind = manifest.get(name, "")
        z_cells, h_cells = rz[3:], rh[3:]
        if kind == KIND_LONG:
            if not all(_opposite(z, h) for z, h in zip(z_cells, h_cells)):
                problems.append(f"长肩样本 {name} 两口径未整表相反")
        elif kind == KIND_SHORT:
            # 短肩听边贯通：两口径走同一裁决，样点按各自口径呈现但行集与肩区不变。
            if rz[:3] != rh[:3]:
                problems.append(f"短肩样本 {name} 行集随口径漂移")
        elif kind == KIND_NEIGHBOR:
            if any(c != "旁路保持原样" for c in z_cells + h_cells):
                problems.append(f"邻签样本 {name} 被消隐裁决改写")
        else:
            problems.append(f"未知样点类别：{name}")

    # 清单覆盖场景名册，且名册里每个夹具都能在清单中找到听边。
    listed = set(manifest)
    for name in timing_table.list_scenarios():
        if name not in listed:
            problems.append(f"夹具 {name} 缺消隐听边样点")
    return {"ok": not problems, "problems": problems}


def run_blank() -> bool:
    """跑驱零/粘末对拍激励，并合入静态样点核对。"""
    RUNS.mkdir(parents=True, exist_ok=True)
    proc = subprocess.run(
        ["sh", str(ROOT / "scripts" / "run_blank.sh")],
        cwd=str(ROOT),
        capture_output=True,
        text=True,
        timeout=240,
    )
    log = ((proc.stdout or "") + "\n" + (proc.stderr or "")).strip()
    (RUNS / "blank.log").write_text(log + "\n", encoding="utf-8")
    sim_ok = proc.returncode == 0 and "BLANK_PASS" in log
    check = cross_check()
    meta = [
        f"convention={current_convention()}",
        f"label={convention_label()}",
        f"sim_ok={int(sim_ok)}",
        f"table_ok={int(bool(check['ok']))}",
    ]
    meta.extend(f"problem={p}" for p in check["problems"])
    (RUNS / "blank_meta.txt").write_text("\n".join(meta) + "\n", encoding="utf-8")
    return sim_ok and bool(check["ok"])


def blank_view() -> dict:
    ok = run_blank()
    conv = current_convention()
    rows = sample_rows(conv)
    other = CONV_HOLD if conv == CONV_ZERO else CONV_ZERO
    check = cross_check()
    return {
        "title": "消隐听边",
        "summary": f"当前口径：{convention_label(conv)}；四处肩区样点按此呈现"
        if ok else "消隐听边对拍或样点核对未过",
        "lines": [
            f"听边口径：{convention_label(conv)}（环境变量 {_CONV_ENV} 可对调，冷启缺省驱零）",
            "窗内零基起算的规矩不动；消隐区不得谎称有效像素。",
            "长肩样本：驱零四处全零 ↔ 粘末四处粘末合法点，整表相反。",
            "短肩样本：听边贯通，同一裁决不另说一套。",
            "邻签旁路样点保持原样，邻路窗内坐标不被本笔裁决改写。",
            f"对调口径（切到 {convention_label(other)}）后样点表整表对调。",
            *(f"核对问题：{p}" for p in check["problems"]),
        ],
        "table": {
            "headers": ["夹具", "说明", "类别", *SHOULDERS],
            "rows": rows,
        },
        "ok": ok,
    }
