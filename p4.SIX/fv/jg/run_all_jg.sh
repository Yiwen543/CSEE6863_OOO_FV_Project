#!/usr/bin/env bash
# Batch JasperGold FPV runner for CSEE 6863 p4.SIX (Columbia EE cadpc/micro31)
# Usage (from p4.SIX/fv/jg):
#   bash run_all_jg.sh              # runs all 7 JasperGold tasks sequentially
#   bash run_all_jg.sh retire lsq   # runs selected tasks only
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LOG_DIR="$SCRIPT_DIR/logs"
RPT_DIR="$SCRIPT_DIR/reports"
mkdir -p "$LOG_DIR" "$RPT_DIR"

if ! command -v jg >/dev/null 2>&1; then
    echo "ERROR: 'jg' not found in PATH. On Columbia EE servers run:"
    echo "  source /tools/cadence/env.sh   (or your course JasperGold setup script)"
    exit 1
fi

run_task() {
    local name="$1"
    local dir="$2"
    local tcl="$3"
    echo "============================================================"
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] Running JasperGold task: $name ($dir/$tcl)"
    echo "============================================================"
    (
        cd "$SCRIPT_DIR/$dir"
        jg -fpv -batch "$tcl" > "$LOG_DIR/${name}_jg.log" 2>&1 || true
    )
    if [ -f "$RPT_DIR/${name}_summary.txt" ]; then
        echo "--- Summary ($name) ---"
        cat "$RPT_DIR/${name}_summary.txt"
    else
        echo "WARNING: $RPT_DIR/${name}_summary.txt not produced; inspect $LOG_DIR/${name}_jg.log"
        tail -n 20 "$LOG_DIR/${name}_jg.log" || true
    fi
}

TASKS=("$@")
if [ ${#TASKS[@]} -eq 0 ]; then
    TASKS=(ras retire frontend lsq lsq_p8 dcache rs_issue)
fi

for t in "${TASKS[@]}"; do
    case "$t" in
        ras)      run_task ras      ras      ras.tcl ;;
        retire)   run_task retire   retire   retire.tcl ;;
        frontend) run_task frontend frontend stage_fetch.tcl ;;
        lsq)      run_task lsq      lsq      lsq.tcl ;;
        lsq_p8)   run_task lsq_p8   lsq      lsq_p8.tcl ;;
        dcache)   run_task dcache   dcache   dcache.tcl ;;
        rs_issue) run_task rs_issue rs_issue rs_issue.tcl ;;
        *)        echo "Unknown task: $t"; exit 2 ;;
    esac
done

echo "============================================================"
echo "Done. Reports saved in: $RPT_DIR"
echo "Logs saved in:          $LOG_DIR"
echo "============================================================"
