# ADR 2026-12-27: Wave 5 (`O8`) — Quantitative Validation Suite

## Status
Accepted (Closes Podcast Gaps **#14, #15, #16, #17, #18** — reducing remaining gaps from `10` → `5`).

## Context
Waves 1–4 gave Plumbline causal next-open execution (`O2`), multi-venue/bond ingestion (`O1`/`O3`/`O4`), a virtualized MiFID II tape (`O5`), Risk Core + Stop Ablation (`O6`), and MAE/MFE Excursion Diagnostics + Two-Pass `Verify Stop` (`O7`). However, parameter sweeps still run 100% in-sample with no out-of-sample Walk-Forward validation (Gap #14), no parameter-plateau vs. cliff detection (Gap #15), no Monte Carlo Risk-of-Ruin / Safe-F sizing (Gap #16), no per-bar state signals or calendar-period reset curves (Gap #17), and no top-level outlier-removal sensitivity KPIs (Gap #18).

## Decision

### 1. Stratified Module Layout (Zero C++ FFI)
- [`src/plumbline/core/backtest.jank`](../../src/plumbline/core/backtest.jank):
  - Optional `:trade-gate-idx` (default `0`) on execution opts: indicators warm up causally on bars `[0..trade-gate-idx)` while signals/fills/equity activate at `trade-gate-idx`.
  - Emit `:position-state` vector (`{:t-sec :state :bar-ret}`, length == active bar count) inside `:curves`.
  - Compute `:yearly-curves` (calendar-period reset curves rebased to `0%`) and `:outlier-sensitivity` (`:return-ex-top-1`, `:return-ex-top-3`, `:return-ex-worst-1`, `:top-1-share-pct`, `:outlier-dependent?`) surfaced directly on `:kpis` and top-level result.
- [`src/plumbline/core/validation.jank`](../../src/plumbline/core/validation.jank) *(new pure core)*:
  - `validate-wfa-opts` & `validate-mc-opts`: applicative `r/validate-all` boundary validators.
  - `analyze-parameter-plateau`: computes `:median-to-peak-ratio`, L1=1 `:neighbor-stability`, `:cell-class` (`:plateau | :fragile | :cliff`), `:recommended-cell`, `:plateau-score`, and `:grid-grade`.
  - `run-walk-forward`: rolling or anchored IS → OOS optimization over `expand-param-grid`, leak-free warmup via `:trade-gate-idx`, multiplicatively chained stitched OOS equity, bar-normalized `:wfe`, per-fold audit rows, and monoidal `:warnings`.
  - `run-monte-carlo`: pure SplitMix64-seeded trade-return bootstrap (`:with-replacement` default, `:without-replacement` sequence diagnostic), Common Random Numbers binary search for `:safe-f` & `:car-25`, `:dd-median-pct` / `:dd-p95-pct` / `:dd-p99-pct` / `:risk-of-ruin-pct`, drawdown histogram bins, and low-N warnings (`:mc-no-trades`, `:mc-critical-n`, `:mc-low-n`).
  - `compute-period-regimes`: calendar-period reset curves + rolling N-trade regime stats (`:win-rate`, `:avg-r`, `:pf`, `:net-pnl`) + `:time-in-market-pct`.
  - `cached-wfa`, `cached-mc`, `cached-plateau`, `cached-regimes`: 1-slot pure cache helpers.
  - `check-o8-laws`: executable invariant suite for Laws #13–#18.
- [`src/plumbline/core/validation_views.jank`](../../src/plumbline/core/validation_views.jank) *(new pure EDN projections)*:
  - `wfa-view`, `mc-view`, `plateau-view`, `regimes-stress-view`.
- [`src/plumbline/core/experiment.jank`](../../src/plumbline/core/experiment.jank):
  - Multi-run grid sweeps in `run-hypothesis` automatically attach `:plateau`, `:median-to-peak-ratio`, and `:plateau-score`.
  - Optional `:walk-forward` and `:monte-carlo` blocks in hypothesis specs run `val/run-walk-forward` and `val/run-monte-carlo` and attach `:walk-forward` / `:wfe` / `:monte-carlo` / `:safe-f` plus acceptance checks (`:min-wfe`, `:max-mc-dd-p95-pct`, `:max-risk-of-ruin-pct`).
- [`src/plumbline/cli.jank`](../../src/plumbline/cli.jank):
  - New `backtest` flags: `--wfa-is`, `--wfa-oos`, `--wfa-anchored`, `--mc-trials`, `--mc-seed`, `--mc-max-dd`, `--plateau`, `--regimes`, `--outlier-stress` (full `--edn` parity).
- [`src/plumbline/core/ui_surfaces.jank`](../../src/plumbline/core/ui_surfaces.jank) & [`src/plumbline/studio.jank`](../../src/plumbline/studio.jank):
  - Add 7th Backtest `Lower View` `"Validation (O8)"` with 4 sub-views (`"Walk-Forward"`, `"Monte Carlo"`, `"Plateau Grid"`, `"Regimes & Stress"`), explicit triggers (`"Run WFA"`, `"Run MC"`, `"Run Plateau"`), atom `:validator` bounds, slice-diffed `validation-plot-slice` uploads, zero new C++ FFI, zero `.ui-facade-allow`.

### 2. Six Executable Algebraic Laws (Laws #13–#18)
- **Law #13 (WFA Causal Prefix Invariance):** Mutating bars `>= is-end_k` never alters fold `k`'s chosen IS params; mutating bars `>= oos-end_k` never alters fold `k`'s OOS return.
- **Law #14 (WFA Stitching Conservation):** Stitched OOS cumulative return equals `prod_k(1 + ret_OOS_k) - 1` within `1e-6`, and OOS fold intervals are pairwise disjoint.
- **Law #15 (MC Seed Determinism & Quantile Ordering):** Identical `:seed` produces bit-identical results; `0 <= dd-median <= dd-p95 <= dd-p99 <= 100`; `:without-replacement` preserves terminal equity across all paths.
- **Law #16 (Safe-F Monotonicity & Tail Soundness):** Under Common Random Numbers, `risk-of-ruin(safe-f) <= prob-limit-pct`, and loosening `:max-dd-limit-pct` never decreases `:safe-f`; 0-trade inputs stay nil-safe (Law 6).
- **Law #17 (Plateau Scale Invariance & Spike Rejection):** Positive scaling preserves `:median-to-peak-ratio`, `:neighbor-stability`, and `:recommended-cell`; constant positive surface yields `1.0`; lone positive spike among non-positive neighbors is classified `:cliff` with `:recommended-cell nil`.
- **Law #18 (State-Signal Conservation & Outlier Monotonicity):** `(count :position-state) == (count :equity)`; dropping the top winning trade yields `:return-ex-top-1 <= :total-return-pct` whenever top trade PnL `>= 0`.
