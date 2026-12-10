#!/bin/sh
# 消隐坐标听边对拍：驱零核 vs 粘末核，并跑于同一长肩样本，
# 行前肩/行后肩/场前肩/场后肩四处锚点全零与粘末必须相反。
set -e
ROOT="$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)"
OUT="$ROOT/data/runs"
mkdir -p "$OUT"
cd "$ROOT"

RTL="rtl/h_beam.v rtl/v_beam.v rtl/active_window.v rtl/sync_form.v rtl/mid_event.v rtl/frame_stamp.v rtl/porch_book.v rtl/front_class.v rtl/spill_guard.v rtl/origin_pick.v rtl/latch_audit.v rtl/scan_core.v"

iverilog -g2012 -I rtl -o "$OUT/tb_xy_blank.vvp" $RTL tb/tb_xy_blank.v
vvp "$OUT/tb_xy_blank.vvp" | tee "$OUT/blank.log"
grep -q "BLANK_PASS" "$OUT/blank.log"
echo "BLANK_SUITE_PASS" | tee -a "$OUT/blank.log"
