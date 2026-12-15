#!/usr/bin/env python3
"""
plot_waveforms.py -- Generates publication-ready English PNG waveform figures
from tb_system_all.vcd for Member C (Hardware Stack & Writeback Stage).

Usage:
    python plot_waveforms.py
    python plot_waveforms.py tb_system_all.vcd docs
"""

import os
import sys
import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
from matplotlib.patches import Polygon


FSM_NAMES = {
    0: "RESET",
    1: "RUN",
    2: "STALL",
    3: "FLUSH",
    4: "DRAIN",
    5: "HALTED",
    6: "ERROR",
}

STACK_OP_NAMES = {
    0: "NONE",
    1: "PUSH",
    2: "POP1",
    3: "REPLACE2",
}


class VCDData:
    def __init__(self, path):
        self.timescale_unit_ps = 1.0  # 1 ps default
        self.name_to_id = {}
        self.name_to_width = {}
        self.changes = {}  # sym_id -> [(time_ps, raw_val_str), ...]
        self.max_time = 0
        self._parse(path)

    def _parse_timescale(self, ts_str):
        s = ts_str.strip().lower()
        num = ""
        unit = ""
        for ch in s:
            if ch.isdigit() or ch == ".":
                num += ch
            elif ch.isalpha():
                unit += ch
        val = float(num) if num else 1.0
        scale_map = {"s": 1e12, "ms": 1e9, "us": 1e6, "ns": 1e3, "ps": 1.0, "fs": 1e-3}
        self.timescale_unit_ps = val * scale_map.get(unit, 1.0)

    def _parse(self, path):
        scope = []
        in_defs = True
        cur_time = 0

        with open(path, "r", encoding="utf-8", errors="ignore") as f:
            lines = f.readlines()

        i = 0
        n = len(lines)
        while i < n:
            line = lines[i].strip()
            i += 1
            if not line:
                continue

            if in_defs:
                if line.startswith("$timescale"):
                    buf = line[len("$timescale"):]
                    while "$end" not in buf and i < n:
                        buf += " " + lines[i].strip()
                        i += 1
                    buf = buf.replace("$end", "").strip()
                    if buf:
                        self._parse_timescale(buf)
                elif line.startswith("$scope"):
                    parts = line.split()
                    if len(parts) >= 3:
                        scope.append(parts[2])
                elif line.startswith("$upscope"):
                    if scope:
                        scope.pop()
                elif line.startswith("$var"):
                    parts = line.split()
                    # $var <type> <size> <id> <ref> [bitrange] $end
                    if len(parts) >= 5:
                        width = int(parts[2])
                        sym_id = parts[3]
                        ref = parts[4]
                        full_name = ".".join(scope + [ref])
                        self.name_to_id[full_name] = sym_id
                        self.name_to_width[full_name] = width
                        if sym_id not in self.changes:
                            self.changes[sym_id] = []
                elif line.startswith("$enddefinitions"):
                    in_defs = False
            else:
                if line.startswith("#"):
                    try:
                        cur_time = int(line[1:])
                        if cur_time > self.max_time:
                            self.max_time = cur_time
                    except ValueError:
                        pass
                elif line.startswith("$"):
                    continue
                elif line[0] in ("0", "1", "x", "X", "z", "Z"):
                    val = line[0].lower()
                    sym_id = line[1:].strip()
                    if sym_id in self.changes:
                        self.changes[sym_id].append((cur_time, val))
                elif line[0] in ("b", "B", "r", "R"):
                    parts = line.split()
                    if len(parts) == 2:
                        val = parts[0][1:].lower()
                        sym_id = parts[1]
                        if sym_id in self.changes:
                            self.changes[sym_id].append((cur_time, val))

    def resolve(self, suffix):
        if suffix in self.name_to_id:
            return suffix
        dot_suffix = "." + suffix
        matches = [k for k in self.name_to_id if k.endswith(dot_suffix)]
        if matches:
            matches.sort(key=len)
            return matches[0]
        raise KeyError(f"Signal not found in VCD: {suffix}")

    def get_series(self, suffix):
        full = self.resolve(suffix)
        sym_id = self.name_to_id[full]
        width = self.name_to_width[full]
        raw = self.changes.get(sym_id, [])
        dedup = []
        for t, v in raw:
            if dedup and dedup[-1][0] == t:
                dedup[-1] = (t, v)
            else:
                dedup.append((t, v))
        return width, dedup


def parse_int(val_str):
    if not val_str or any(c in val_str for c in ("x", "z")):
        return None
    try:
        return int(val_str, 2)
    except ValueError:
        return None


def fmt_value(val_str, mode="dec"):
    iv = parse_int(val_str)
    if iv is None:
        return "X"
    if mode == "fsm":
        return FSM_NAMES.get(iv, str(iv))
    if mode == "stack_op":
        return STACK_OP_NAMES.get(iv, str(iv))
    if mode == "hex":
        return f"0x{iv:X}"
    return str(iv)


def build_segments(series, t_start, t_end):
    """Returns (t0, t1, val_str) segments covering [t_start, t_end]."""
    if not series:
        return [(t_start, t_end, "x")]
    cur_val = "x"
    idx = 0
    while idx < len(series) and series[idx][0] <= t_start:
        cur_val = series[idx][1]
        idx += 1

    segs = []
    cur_t = t_start
    while idx < len(series) and series[idx][0] < t_end:
        next_t, next_val = series[idx]
        if next_t > cur_t:
            segs.append((cur_t, next_t, cur_val))
        cur_t = next_t
        cur_val = next_val
        idx += 1
    if cur_t < t_end:
        segs.append((cur_t, t_end, cur_val))
    return segs


def plot_waveform(
    vcd,
    title,
    subtitle,
    signals,
    t_start_ns,
    t_end_ns,
    out_path,
    highlights=None,
):
    """
    signals: [(label, vcd_suffix, fmt_mode, color), ...]
    highlights: [(t0_ns, t1_ns, label, color), ...]
    """
    ps_per_ns = 1000.0 / vcd.timescale_unit_ps
    t_start = int(round(t_start_ns * ps_per_ns))
    t_end = int(round(t_end_ns * ps_per_ns))
    span_ns = max(1.0, t_end_ns - t_start_ns)

    n_sig = len(signals)
    has_stagger = False
    if highlights and len(highlights) > 1:
        for idx in range(1, len(highlights)):
            prev_mid = (highlights[idx - 1][0] + highlights[idx - 1][1]) / 2.0
            cur_mid = (highlights[idx][0] + highlights[idx][1]) / 2.0
            if abs(cur_mid - prev_mid) < span_ns * 0.28:
                has_stagger = True

    top_margin = 1.08 if has_stagger else 0.62
    fig_h = max(4.4, 0.58 * n_sig + 1.65)
    fig, ax = plt.subplots(figsize=(13.5, fig_h), dpi=200)
    fig.patch.set_facecolor("#FFFFFF")
    ax.set_facecolor("#FAFAFC")

    # Vertical dashed gridlines on rising clock edges (5, 15, 25... ns)
    first_pos = int(t_start_ns // 10) * 10 + 5
    for t_ns in range(first_pos, int(t_end_ns) + 1, 10):
        if t_start_ns <= t_ns <= t_end_ns:
            ax.axvline(t_ns, color="#E2E8F0", linestyle="--", linewidth=0.8, zorder=0)

    # Highlighted critical cycle windows (staggered vertically if close)
    if highlights:
        prev_mid = None
        level = 0
        for h_t0, h_t1, h_lbl, h_col in highlights:
            mid = (h_t0 + h_t1) / 2.0
            if prev_mid is not None and abs(mid - prev_mid) < span_ns * 0.28:
                level = 1 - level
            else:
                level = 0
            prev_mid = mid

            y_lbl = n_sig + (0.58 if level == 1 else 0.12)
            ax.axvspan(h_t0, h_t1, color=h_col, alpha=0.14, zorder=1)
            ax.text(
                mid,
                y_lbl,
                h_lbl,
                ha="center",
                va="bottom",
                fontsize=8.5,
                fontweight="bold",
                color=h_col,
                bbox=dict(boxstyle="round,pad=0.22", facecolor="#FFFFFF", edgecolor=h_col, alpha=0.95),
                zorder=5,
            )

    yticks = []
    ylabels = []

    for row_idx, (label, suffix, mode, color) in enumerate(signals):
        y_base = n_sig - 1 - row_idx
        yticks.append(y_base + 0.4)
        ylabels.append(label)

        width, series = vcd.get_series(suffix)
        segs = build_segments(series, t_start, t_end)

        if width == 1:
            xs = []
            ys = []
            for t0, t1, v in segs:
                x0 = t0 / ps_per_ns
                x1 = t1 / ps_per_ns
                lv = 0.78 if v == "1" else 0.08
                if xs:
                    xs.append(x0)
                    ys.append(y_base + lv)
                xs.extend([x0, x1])
                ys.extend([y_base + lv, y_base + lv])
            ax.plot(xs, ys, color=color, linewidth=1.7, zorder=3)
            for t0, t1, v in segs:
                if v == "1":
                    ax.fill_between(
                        [t0 / ps_per_ns, t1 / ps_per_ns],
                        y_base + 0.08,
                        y_base + 0.78,
                        color=color,
                        alpha=0.12,
                        zorder=2,
                    )
        else:
            slope = min(0.65, span_ns * 0.008)
            y_lo = y_base + 0.10
            y_hi = y_base + 0.76
            y_mid = (y_lo + y_hi) / 2.0
            for t0, t1, v in segs:
                x0 = t0 / ps_per_ns
                x1 = t1 / ps_per_ns
                w = x1 - x0
                s = min(slope, w * 0.22)
                pts = [
                    (x0, y_mid),
                    (x0 + s, y_hi),
                    (x1 - s, y_hi),
                    (x1, y_mid),
                    (x1 - s, y_lo),
                    (x0 + s, y_lo),
                ]
                txt = fmt_value(v, mode)
                fill_alpha = 0.10
                if mode == "stack_op" and txt != "NONE":
                    fill_alpha = 0.24
                elif mode == "fsm" and txt in ("STALL", "ERROR"):
                    fill_alpha = 0.26

                poly = Polygon(
                    pts,
                    closed=True,
                    facecolor=color,
                    edgecolor="none",
                    alpha=fill_alpha,
                    zorder=2,
                )
                ax.add_patch(poly)
                poly_edge = Polygon(
                    pts,
                    closed=True,
                    facecolor="none",
                    edgecolor=color,
                    linewidth=1.2,
                    zorder=3,
                )
                ax.add_patch(poly_edge)

                if w >= span_ns * 0.025:
                    ax.text(
                        (x0 + x1) / 2.0,
                        y_mid,
                        txt,
                        ha="center",
                        va="center",
                        fontsize=8.2,
                        fontweight="bold" if (mode in ("stack_op", "fsm") and txt not in ("NONE", "RUN")) else "normal",
                        color="#0F172A",
                        zorder=4,
                    )

    ax.set_xlim(t_start_ns, t_end_ns)
    ax.set_ylim(-0.2, n_sig + top_margin)
    ax.set_yticks(yticks)
    ax.set_yticklabels(ylabels, fontsize=9.5, fontweight="bold", color="#1E293B")
    ax.set_xlabel("Time (ns)  [1 clock cycle = 10 ns, posedge = 5, 15, 25, ... ns]", fontsize=9.5, color="#334155")
    ax.set_title(f"{title}\n{subtitle}", fontsize=11.5, fontweight="bold", color="#0F172A", pad=12)

    ax.spines["top"].set_visible(False)
    ax.spines["right"].set_visible(False)
    ax.spines["left"].set_color("#CBD5E1")
    ax.spines["bottom"].set_color("#94A3B8")
    ax.tick_params(axis="x", labelsize=8.5, colors="#334155")
    ax.tick_params(axis="y", length=0, pad=8)

    plt.tight_layout()
    os.makedirs(os.path.dirname(out_path) or ".", exist_ok=True)
    plt.savefig(out_path, dpi=200, bbox_inches="tight")
    plt.close(fig)
    print(f"Generated: {out_path}")


def find_event_window(vcd, suffix, predicate, default_start, default_end, pad_before=30, pad_after=50):
    ps_per_ns = 1000.0 / vcd.timescale_unit_ps
    _, series = vcd.get_series(suffix)
    for t, v in series:
        iv = parse_int(v)
        if iv is not None and predicate(iv):
            t_ns = t / ps_per_ns
            return max(0, t_ns - pad_before), t_ns + pad_after, t_ns
    return default_start, default_end, None


def main():
    vcd_path = sys.argv[1] if len(sys.argv) > 1 else "tb_system_all.vcd"
    out_dir = sys.argv[2] if len(sys.argv) > 2 else "docs"

    if not os.path.exists(vcd_path):
        print(f"ERROR: '{vcd_path}' not found. Run the system simulation first.")
        sys.exit(1)

    print(f"Reading VCD: {vcd_path}")
    vcd = VCDData(vcd_path)

    # 1) Write-Through & 1-Cycle Stall (u_padd: PUSH 5, PUSH 3, ADD, HALT)
    wt_start, wt_end, stall_t = find_event_window(
        vcd, "u_padd.fsm_state", lambda x: x == 2, 15, 135, pad_before=40, pad_after=65
    )
    wt_hl = []
    if stall_t is not None:
        wt_hl.append((stall_t, stall_t + 10, "1-Cycle Stall", "#D97706"))
        wt_hl.append((stall_t + 10, stall_t + 20, "Write-Through (TOS=3, NOS=5)", "#059669"))

    plot_waveform(
        vcd,
        title="Scenario 1: Write-Through & 1-Cycle Stall (prog/push_add.hex)",
        subtitle="While PUSH 3 writes in WB, TOS=3, NOS=5, and depth_eff=2 are forwarded combinationally to ID in the same cycle",
        signals=[
            ("clk", "u_padd.clk", "dec", "#475569"),
            ("fsm_state", "u_padd.fsm_state", "fsm", "#D97706"),
            ("wb_valid", "u_padd.u_stack.valid", "dec", "#0284C7"),
            ("stack_op", "u_padd.u_stack.stack_op", "stack_op", "#7C3AED"),
            ("data_in", "u_padd.u_stack.data_in", "dec", "#2563EB"),
            ("depth (SP)", "u_padd.u_stack.depth", "dec", "#0D9488"),
            ("depth_eff", "u_padd.u_stack.depth_eff", "dec", "#059669"),
            ("tos", "u_padd.u_stack.tos", "dec", "#DC2626"),
            ("nos", "u_padd.u_stack.nos", "dec", "#EA580C"),
        ],
        t_start_ns=wt_start,
        t_end_ns=wt_end,
        out_path=os.path.join(out_dir, "wave_write_through.png"),
        highlights=wt_hl,
    )

    # 2) REPLACE2 (ADD & SUB) + Sample Program (u_sample: PUSH 5, PUSH 3, ADD, PUSH 2, SUB, HALT)
    ps_per_ns = 1000.0 / vcd.timescale_unit_ps
    _, sop_series = vcd.get_series("u_sample.u_stack.stack_op")
    rep_times = [t / ps_per_ns for t, v in sop_series if parse_int(v) == 3]
    rep_hl = []
    if len(rep_times) >= 1:
        rep_hl.append((rep_times[0], rep_times[0] + 10, "REPLACE2 (5+3=8)", "#7C3AED"))
    if len(rep_times) >= 2:
        rep_hl.append((rep_times[1], rep_times[1] + 10, "REPLACE2 (8-2=6)", "#7C3AED"))

    plot_waveform(
        vcd,
        title="Scenario 2: REPLACE2 Operation & Stack Trace (prog/sample_5_3.hex)",
        subtitle="ADD and SUB replace TOS & NOS with the ALU result and decrement SP by 1 in a single cycle (final: top=6, depth=1)",
        signals=[
            ("clk", "u_sample.clk", "dec", "#475569"),
            ("wb_valid", "u_sample.u_stack.valid", "dec", "#0284C7"),
            ("stack_op", "u_sample.u_stack.stack_op", "stack_op", "#7C3AED"),
            ("data_in", "u_sample.u_stack.data_in", "dec", "#2563EB"),
            ("depth (SP)", "u_sample.u_stack.depth", "dec", "#0D9488"),
            ("tos", "u_sample.u_stack.tos", "dec", "#DC2626"),
            ("nos", "u_sample.u_stack.nos", "dec", "#EA580C"),
            ("halted", "u_sample.halted", "dec", "#16A34A"),
        ],
        t_start_ns=15,
        t_end_ns=165,
        out_path=os.path.join(out_dir, "wave_replace2.png"),
        highlights=rep_hl,
    )

    # 3a) Stack Overflow & ERROR Freeze (u_fpush: 17x PUSH)
    ov_start, ov_end, err_t = find_event_window(
        vcd, "u_fpush.error", lambda x: x == 1, 130, 250, pad_before=60, pad_after=50
    )
    ov_hl = [(err_t, err_t + 20, "Overflow Detected + ERROR Freeze", "#DC2626")] if err_t is not None else []

    plot_waveform(
        vcd,
        title="Scenario 3a: Stack Overflow & ERROR Freeze (prog/full_push.hex)",
        subtitle="17th PUSH is caught early via depth_eff_total; error=1 and freeze=1 lock the stack contents",
        signals=[
            ("clk", "u_fpush.clk", "dec", "#475569"),
            ("fsm_state", "u_fpush.fsm_state", "fsm", "#D97706"),
            ("stack_op", "u_fpush.u_stack.stack_op", "stack_op", "#7C3AED"),
            ("depth (SP)", "u_fpush.u_stack.depth", "dec", "#0D9488"),
            ("depth_eff", "u_fpush.u_stack.depth_eff", "dec", "#059669"),
            ("depth_eff_total", "u_fpush.depth_eff_total", "dec", "#2563EB"),
            ("freeze", "u_fpush.u_stack.freeze", "dec", "#DC2626"),
            ("error", "u_fpush.error", "dec", "#B91C1C"),
        ],
        t_start_ns=ov_start,
        t_end_ns=ov_end,
        out_path=os.path.join(out_dir, "wave_overflow.png"),
        highlights=ov_hl,
    )

    # 3b) Stack Underflow & ERROR Freeze (u_eadd: ADD on empty stack)
    uf_start, uf_end, uerr_t = find_event_window(
        vcd, "u_eadd.error", lambda x: x == 1, 0, 90, pad_before=30, pad_after=50
    )
    uf_hl = [(uerr_t, uerr_t + 20, "Underflow + ERROR Freeze", "#DC2626")] if uerr_t is not None else []

    plot_waveform(
        vcd,
        title="Scenario 3b: Stack Underflow & ERROR Freeze (prog/empty_add.hex)",
        subtitle="ADD on an empty stack asserts error=1 and freeze=1; stack remains safely locked at depth=0",
        signals=[
            ("clk", "u_eadd.clk", "dec", "#475569"),
            ("fsm_state", "u_eadd.fsm_state", "fsm", "#D97706"),
            ("stack_op", "u_eadd.u_stack.stack_op", "stack_op", "#7C3AED"),
            ("depth (SP)", "u_eadd.u_stack.depth", "dec", "#0D9488"),
            ("depth_eff", "u_eadd.u_stack.depth_eff", "dec", "#059669"),
            ("freeze", "u_eadd.u_stack.freeze", "dec", "#DC2626"),
            ("error", "u_eadd.error", "dec", "#B91C1C"),
        ],
        t_start_ns=uf_start,
        t_end_ns=uf_end,
        out_path=os.path.join(out_dir, "wave_underflow.png"),
        highlights=uf_hl,
    )

    print("Done! All waveform images saved.")


if __name__ == "__main__":
    main()
