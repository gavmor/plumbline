# ADR 2026-12-27: Wave 6 (`O9`) — ORB Session Primitives & Entry Feature Column Cruncher

## Status
Accepted — Refined (incorporates 4-Persona Labs Design Studio + functional architecture review + RFC #3 Option A & RFC #4 Option A; closes Podcast Gaps **#10** and **#11**, reducing remaining gaps from `5` → `3`: `[12 13 19]`).

## Context
Waves 1–5 established causal `:next-open` execution (`O2`), multi-venue/bond ingestion (`O1`/`O3`/`O4`), microsecond tape virtualization (`O5`), Risk Core + Stop Ablation (`O6`), MAE/MFE Excursion Diagnostics + Two-Pass `Verify Stop` (`O7`), and the Quantitative Validation Suite (`O8`: WFA, Parameter Plateau, Monte Carlo Safe-F, Regimes & Outlier Stress). Two core day-trading research gaps remain from *Line Your Own Pockets* (E46, E52, E74) and empirical ORB literature (Zarattini et al. 2024; Fetna 2026):
1. **Gap #10 (ORB Session Primitives):** `indicator-xf` lacks exchange-local time-of-day, cross-day gap, causally frozen opening range (`:or-high`/`:or-low`), and intraday slot-adjusted relative volume (`:rvol`), preventing Opening Range Breakout from running as a declarative `:expr` or starter strategy.
2. **Gap #11 (Entry Feature Column Library & "Column Cruncher"):** Trades carry no causal `:features` snapshot at entry and Plumbline has no quantile bucket slicer, monotonic/split-half feature ranker, or declarative `:expr` filter preview/synthesizer.

## Decision

### 1. Stratified Module Layout (Zero New C++ FFI, Zero `.ui-facade-allow`, Strictly Stateless Pure Core)
- [`src/plumbline/core/model.jank`](../../src/plumbline/core/model.jank):
  - Generalize `exchange-close-schedules` into data-directed `exchange-session-schedules` (preserving `exchange-close-schedules` and `exchange-close-utc-min` backward-compatibly) and add `exchange-session-info`, `exchange-open-utc-min`, and `exchange-local-clock` (`:session-date`, `:minute-of-day` in `[0..1439]`, `:utc-minute`, `:open-local`, `:tz-offset-min`; UTC fallback for unknown MICs).
- [`src/plumbline/core/backtest.jank`](../../src/plumbline/core/backtest.jank):
  - Add pure `session-context-step` / `session-context-xf` (`map-accum-xf`) composed inside `indicator-xf`, emitting **tagged sum-type variants** so illegal/half-populated states are unrepresentable:
    ```clojure
    {:clock          {:session-date   "2026-12-27"
                      :minute-of-day  585   ;; [0..1439] exchange-local
                      :utc-minute     525   ;; [0..1439] UTC
                      :session-minute 45    ;; elapsed mins since session open
                      :open-local     540
                      :tz-offset-min  60}
     :prior-session  [:prior/none]
                  ;; | [:prior/available {:prev-day-close ... :day-open ... :gap-pct ... :gap-atr ...}]
     :opening-range  [:or/forming {:high ... :low ... :bar-count ...}]
                  ;; | [:or/frozen {:high ... :low ... :range-pct ... :dist-atr ...}]
                  ;; | [:or/unavailable :or-resolution-coarser-than-window | :missing-or-window]
     :rvol-state     [:rvol/slot-adjusted {:rvol ... :cum-rvol ... :slot-n ...}]
                  ;; | [:rvol/rolling-fallback {:rvol ... :cum-rvol nil :slot-n 0}]
     :bar-features   {:vwap-dist-bps ... :atr-pct ... :bar-range-atr ...
                      :day-range-pos ... :trend-slope-atr ... :atr-14 ...}}
    ```
  - Add a single pure field projector `resolve-bar-field` used by `bt/eval-expr` so flat user-facing `:expr` keywords (`:or-high`, `:or-low`, `:or-range-pct`, `:or-dist-atr`, `:or-complete?`, `:prev-day-close`, `:day-open`, `:gap-pct`, `:gap-atr`, `:minute-of-day`, `:utc-minute-of-day`, `:session-minute`, `:rvol`, `:cum-rvol`, `:vwap-dist-bps`, `:atr-pct`, `:bar-range-atr`, `:day-range-pos`, `:trend-slope-atr`, `:atr-14`) pattern-match cleanly over the tagged variants (`:or-high` returns `:high` strictly on `:or/frozen`, `nil` otherwise; `:gap-pct` returns `:gap-pct` strictly on `:prior/available`, `nil` on `:prior/none`).
  - Add literal `[:always]` (and boolean `true`) support to `eval-expr`.
  - Hoist optional `:max-entries-per-day` enforcement into `phase-4-signal` for **all** strategies (including `:expr`; `:orb` defaults to `1`), and implement every built-in strategy (`:sma-crossover`, `:ema-crossover`, `:vwap-reversion`, `:buy-and-hold`, `:orb`) by **delegating directly to `strategy->expr`** at compilation time — guaranteeing **Law #23b (Desugaring Identity) by construction** (zero 1-ULP drift, zero `:buy-and-hold` price-domain edge cases).
  - Adopt **RFC #3 Option A**: extend O6's `:stop` & `:phantom` sum types and `distance-builders` with zero-parameter structural stops `[:or-low]` and `[:or-mid]`, reading strictly from pre-fill `entry-ctx` `{:prev-atr ... :opening-range ...}` (`:or/frozen` only), and add the `:skipped-invalid-stop` guard in `open-position` so active stops can never degrade into naked unprotected entries.
  - Freeze causal `:pending-features` (14 canonical columns projected via `resolve-bar-field`), `:pending-entry-ctx`, and `:pending-sig-session` in `phase-4-signal`; attach `:features` onto both `:buy` (`open-position`) and `:sell` (`close-position`) records; expire stale cross-session `:pending-signal :buy` in `phase-1-open-fill` when `(:eod-flat-active? plan)` is true.
  - Preserve the strict numeric-only `:kpis` invariant (zero non-numeric values added to `:kpis`).
- [`src/plumbline/core/features.jank`](../../src/plumbline/core/features.jank) *(new 100% stateless pure core — zero atoms, zero caches)*:
  - `starter-feature-columns` registry (14 canonical columns) + applicative smart-constructor validators (`validate-crunch-opts`, `validate-orb-opts` via `r/validate-all`).
  - `partition-tie-safe-buckets`: total `O(N log N)` run-grouped remaining-mass adaptive partitioning guaranteeing atomic tie runs, strict interval separation (`max(B_b) < min(B_{b+1})`), zero dropped/duplicated trades, and explicit `:missing` accounting.
  - **Total degenerate-input handling:** When $K < 2$ (0 trades, 1 trade, all-`nil`, or constant/all-tied feature), `crunch-column` returns an explicit tagged `:status [:crunch/insufficient-buckets {:reason :empty-trades | :all-values-missing | :all-values-tied}]` (zero exceptions, zero undefined midpoints $\tau_0$, disabling filter buttons cleanly via `kit.ui-facade` `:disabled-reason`).
  - `crunch-column` & `crunch-all-columns`: folds each bucket via `bt/trade-stats-monoid` + `bt/excursion-monoid` + `bt/compute-outlier-sensitivity`; ranks columns by composite `:crunch-score = M_mono * E_eff * W_split` in `[0, 1]` combining tie-safe Spearman $\rho$ (small-$K$ shrinkage $\frac{K-1}{K}$), Welch $t$-stat vs. Abramowitz-Stegun Harvey-Liu-Zhu multiple-testing $t$-hurdle for $M$ columns, and causal H1→H2 chronological split stability (cutpoints fitted on H1 alone, projected onto H2).
  - **Adopt RFC #4 Option A + AST Interval-Simplifier:**
    - `bucket-filter->expr` returns `r/ok` / `r/err` (rejecting $K < 2$ cleanly); `simplify-and-clauses` merges redundant single-column bounds (`[:gt :rvol 1.2]` + `[:gt :rvol 1.5]` → `[:gt :rvol 1.5]`), rejects contradictory bounds (`[:gt :rvol 2.0]` + `[:lt :rvol 1.0]` → `r/err :contradictory-filter-bounds`), and computes exact simplified `entry-filter-dof`.
    - `synthesize-filter-expr` returns `r/ok {:spec ... :entry-filter-dof ...}` or `r/err ...` (single `let` binding, zero duplicate calls).
    - `preview-bucket-filter` returns `r/ok` / `r/err` (instant `O(T)` post-hoc preview evaluated via `bt/eval-expr`, plus `±10% IQR` threshold-cliff check emitting `:cliff-check [:cliff/skipped :zero-iqr]` when `IQR == 0`).
    - `verify-bucket-filter` returns `r/ok` / `r/err` (stateful Shortcut-vs-Reality Diff exposing `:unlocked-trade-delta`, `:delta-pnl-vs-proj`, `:filter-path-divergence`).
  - **Unified monoidal warnings (`r/warn` + `r/merge-warnings`):** Every warning across `crunch-column`, `crunch-all-columns`, `preview-bucket-filter`, and `verify-bucket-filter` flows through Plumbline's `kit.result` monoidal warning channel (`:cruncher-multiple-testing`, `:cruncher-low-n`, `:cruncher-split-flip`, `:filter-threshold-cliff`, `:filter-path-divergence`, `:bucket-outlier-hijacked`, `:interior-spike-trap`, `:two-sided-range-overfit`, `:low-trades-per-dof`, `:filter-stacking-warning`, `:cruncher-in-sample-only`).
  - Executable law checkers (`check-o9-orb-laws`, `check-o9-cruncher-laws`).
- [`src/plumbline/core/feature_views.jank`](../../src/plumbline/core/feature_views.jank) *(new pure EDN projections)*:
  - `cruncher-rank-view`, `cruncher-buckets-view`, `filter-preview-view`.
- [`src/plumbline/core/experiment.jank`](../../src/plumbline/core/experiment.jank):
  - Extend `cli-flags->hypothesis` with `"orb"` (`:or-minutes`, `:min-gap-pct`, `:min-rvol`) and `--stop-or low|mid`; extend `stop->phantom` for `[:or-low]` & `[:or-mid]`.
  - Attach `:column-buckets` in `run-hypothesis` controlled by `:include-column-buckets?` (defaulting to `(not sweep?)`, so single runs close Gap #11 cleanly while multi-run sweeps and WFA folds pay zero overhead).
- [`src/plumbline/cli.jank`](../../src/plumbline/cli.jank):
  - New `backtest` flags validated at the boundary via applicative `r/validate-all`: `--strategy orb`, `--or-minutes N`, `--min-gap-pct N`, `--min-rvol N`, `--stop-or low|mid`, `--crunch`, `--crunch-col <kw>`, `--crunch-buckets N`, `--prune-worst`, `--verify-filter` (full `--edn` parity + exit-2 validation).
- [`src/plumbline/core/ui_surfaces.jank`](../../src/plumbline/core/ui_surfaces.jank) & [`src/plumbline/studio.jank`](../../src/plumbline/studio.jank):
  - Add `"OR Low"` and `"OR Mid"` to `stop-kind-options` (hiding `:bt-risk-stop-val`), add `"orb"` to `strategy-options` (conditional `OR Min`, `Min Gap %`, `Min RVOL`), and add 8th Backtest `Lower View` **`Column Cruncher (O9)`** (`Column`, `Buckets`, `Exclude Worst`, `Keep Top`, `Verify Filter`, `Clear Filter`, Bucket Bar Chart via `plot-named-bars` + `plot-named-line`, Bucket Breakdown table, Ranked Columns table, `Before vs After` delta strip + synthesized `:expr` AST + verified stateful diff).
  - Keep **all** stateful 1-slot caches (`o9-cruncher-cache` and `o9-verify-filter-cache`) strictly inside `studio.jank` (never inside `plumbline.core.features`), paired with slice-diffed `cruncher-plot-slice` in `install-plot-watch!`.

### 2. Six Executable Algebraic & Statistical Laws (Laws #19–#24)
- **Law #19 (Session/ORB Strict Causality):** Mutating bars `> t` never alters bar `t`'s `:opening-range`, `:prior-session`, `:rvol-state`, `:bar-features`, or any trade `:features` with `entry-bar-idx <= t`.
- **Law #20 (Opening-Range Lifecycle & Freeze):** During OR bars, `:opening-range` is `[:or/forming ...]` (`resolve-bar-field :or-high` is `nil`); post-OR it transitions to `[:or/frozen {:high max-h :low min-l ...}]`, remains bit-identical across the rest of the session, and resets cleanly on the next session; with `[:or-low]`/`[:or-mid]`, zero opened trades ever have `:stop-px nil`.
- **Law #21 (Entry Feature Snapshot Zero-Leak Conservation):** Under `:next-open`, mutating entry bar `t`'s `:h`, `:l`, `:c`, `:v` (keeping `o[t]` fixed) never alters `(:features buy-tr)` or structural `stop-px`/`r-unit`, and every closed `:sell` trade carries bit-identical `:features` to its opening `:buy`.
- **Law #22 (Column Cruncher Partition Conservation, Tie-Safety & Degenerate Totality):** `sum(bucket :n) == :valid-count`, `:valid-count + :missing-count == closed-count`, `sum(bucket :total-pnl) == total-pnl(valid)` within `1e-9`, zero dropped/duplicated trade indices, strict separation `max(B_b) < min(B_{b+1})` under heavy ties, and zero exceptions (explicit `:crunch/insufficient-buckets`) on `N = 0`, `N = 1`, all-`nil`, and constant-value features.
- **Law #23 (Filter Preview Exactness, Desugaring Identity & AST Soundness):**
  - **23a:** Excluding bucket `b` subtracts exact `(:count b)` and `(:total-pnl b)` from valid totals, and `bt/eval-expr` on synthesized `:expr` matches `preview-bucket-filter` kept indices exactly; `simplify-and-clauses` tightens redundant bounds and rejects contradictions.
  - **23b (By Construction):** For every built-in strategy (`:sma-crossover`, `:ema-crossover`, `:vwap-reversion`, `:buy-and-hold`, `:orb`), `(bt/run-backtest (strategy->expr spec) cs fx)` produces bit-identical `:trades` and `:kpis` to `(bt/run-backtest spec cs fx)`.
  - **23c:** Every trade opened in `verify-bucket-filter`'s `:verified` run satisfies `(bt/eval-expr clause (:features tr)) == true`.
- **Law #24 (Scale Invariance of Dimensionless Features):** Multiplying all OHLC prices by any `c > 0` leaves `:gap-pct`, `:gap-atr`, `:or-range-pct`, `:or-dist-atr`, `:rvol`, `:cum-rvol`, `:vwap-dist-bps`, `:atr-pct`, `:bar-range-atr`, `:day-range-pos`, and `:trend-slope-atr` invariant within `1e-9`; scaling all volumes by `k > 0` leaves `:rvol` and `:cum-rvol` invariant within `1e-9`.

## Consequences
- **Positive:** Makes illegal session/OR/RVOL/crunch states unrepresentable via tagged sum types, guarantees `strategy->expr` identity by construction, keeps `plumbline.core.features` 100% pure/stateless, prevents naked structural-stop entries, and defends against filter-stacking & multiple-testing mirages — all with zero C++ FFI changes.
- **Trade-offs:** Single-session datasets (like the 96-bar SAP 5m offline fixture) honestly emit `[:prior/none]` and `[:rvol/rolling-fallback ...]`; multi-day ORB gap/RVOL workflows require multi-session feeds (`--range 5d|30d|90d` or local multi-day CSV/JSONL).
