# FV Methodology Tasks (FIFO) — Junchen Teng

The two distributed methodology tasks ("Learning Basic FV Methodology") were done in Cadence JasperGold FPV on cadpc06.
Section II of the status report summarizes them.

## Folder layout

| Path | Content |
|---|---|
| `task1/fifo.sv` | Course FIFO with covers `c_cnt0`–`c_cnt6` (Task 1.A) and the Task 1.D assumptions (commented out) |
| `task1/fifo_fixed.sv` | Final Task 1 state: assumptions enabled, idle branch that cleared the flags removed (Task 1.H/I) |
| `task1/fifo.tcl` | Jasper script: `jg -fpv fifo.tcl` |
| `task2/fifo.sv` | Fixed FIFO (no SVA) |
| `task2/fifo_buggy.sv` | Original FIFO renamed `fifo_buggy` |
| `task2/two_fifo_wrapper.sv` | Miter `TWOFIFOWRAPPER` (Parts A/B/C) |
| `task2/fifo2.tcl` | Jasper script: `jg -fpv fifo2.tcl` |
| `figures/` | 10 JasperGold screenshots (property tables and waveforms) |
| `docs/FIFO_tasks_figures.docx` | All 10 figures with captions |
| `docs/Status_Report_FIFO_Methodology_Section.docx` | Long-form write-up of both tasks |

## How to reproduce

- **Task 1.B/C:** run `task1/fifo.tcl` as is.
- **Task 1.E/F:** uncomment the two `asm_` lines in `task1/fifo.sv`.
- **Task 1.I:** use `task1/fifo_fixed.sv`, i.e. point `fifo.tcl` at it.
- **Task 2.A:** run `task2/fifo2.tcl` as is (FIFO1 = `fifo`).
- **Task 2.B:** change `fifo FIFO1 (` to `fifo_buggy FIFO1 (`.
- **Task 2.C:** additionally uncomment `asm_never_idle`. Check in Design Hierarchy that it shows `FIFO1 (fifo_buggy)`.

## Results

**Task 1** — shortest witness length in cycles; U = proven unreachable (unbounded)

| Run | Setup | 0 | 1 | 2 | 3 | 4 | 5 | 6 |
|---|---|---|---|---|---|---|---|---|
| 1.B | no assumptions, original RTL | 1 | 2 | 3 | 4 | 5 | 4 | 3 |
| 1.E | assumptions, original RTL | 1 | 2 | 3 | 4 | 5 | 5 | 4 |
| 1.I | assumptions, fixed RTL | 1 | 2 | 3 | 4 | 5 | U | U |

- **Unexpected covers:** values 5 and 6 come from a 3-bit counter underflow after reading an empty FIFO.
- **Bug:** the branch `else if (~in_read_ctrl & ~in_write_ctrl)` clears `out_is_empty` and `out_is_full` on every idle cycle.

**Task 2** — P = proven (unbounded); F(k) = counterexample of length k; C = covered; U = unreachable

| Part | FIFO1 vs FIFO2 | Extra assumption | a_full_eq | a_empty_eq | a_data_eq_naive | a_data_eq | c_idle |
|---|---|---|---|---|---|---|---|
| 2.A | fixed vs fixed | – | P | P | F(1) | P | C |
| 2.B | original vs fixed | – | F(6) | F(2) | F(1) | P | C |
| 2.C | original vs fixed | never idle | P | P | F(1) | P | U |

- **`a_data_eq_naive` is spurious:** `out_read_data` is not reset, so the two instances start with arbitrary, different values (8'hFF vs 8'hFD).
- **2.C shows over-constraint:** the bug is hidden, and only `c_idle` turning unreachable reveals it.
