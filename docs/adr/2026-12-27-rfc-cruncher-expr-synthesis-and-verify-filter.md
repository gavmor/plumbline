# RFC 2026-12-27: Declarative `:expr` Filter Synthesis & Two-Pass Stateful `Verify Filter` Diff

- **Status:** Accepted — Refined (Wave 6 / `O9` Decision #2; Option A refined with `[:always]` literal, direct `strategy->expr` delegation, AST interval-simplifier, degenerate-input totality, stateless pure core, and unified `kit.result` `r/ok`/`r/err`/`r/warn`)
- **Date:** 2026-12-27
- **Related Docs:**
  - [Wave 6 (`O9`) Labs Design Studio](../design-studio-o9.md)
  - [ADR 2026-12-27: Wave 6 (`O9`) — ORB Session Primitives & Entry Feature Column Cruncher](./2026-12-27-wave-6-o9-orb-and-column-cruncher.md)
  - [ADR 2026-12-26: Wave 4 (`O7`) — Excursion Diagnostics & Two-Pass `Verify Stop`](./2026-12-26-wave-4-o7-excursion-diagnostics.md)
  - [Wave 6 (`O9`) Gherkin Spec](../specs/wave-6-o9.feature)

---

## 1. Problem & Motivation

In Wave 6 (`O9`), the Entry Feature **Column Cruncher** (`plumbline.core.features`) slices closed trades by entry-bar features (`:gap-pct`, `:rvol`, `:minute-of-day`, `:or-range-pct`, `:vwap-dist-bps`, `:atr-pct`, etc.) and identifies weak tail buckets to prune (*Line Your Own Pockets* E46, E52, E74).

A fast `O(T)` **post-hoc filter preview** (`preview-bucket-filter`) lets a trader click `"Exclude Worst"` on a column and immediately see the subset PnL, Win%, and Avg R delta at 60fps. **However, post-hoc trade-subset deletion is a shortcut — not stateful reality.** Deleting trades from a finished ledger diverges from stateful backtesting via three mechanisms:

1. **Position-Slot Liberation (Unblocked Signals):** Rejecting Trade #4 keeps the engine flat during Trade #4's bars, allowing a previously blocked signal on bar $t+3$ to enter.
2. **Daily Entry-Cap Liberation (`:max-entries-per-day 1`):** Skipping an early low-RVOL ORB fakeout frees the day's 1-trade allowance for a later breakout.
3. **Compounding & Risk-Sizing Path Drift:** Removing an early trade changes `:cash`/`equity` for all subsequent `[:fixed-pct]` / `[:risk-r]` position sizes.

Wave 4 (`O7`) solved the exact same Shortcut-vs-Reality gap via [`verify-mae-stop-k`](../../src/plumbline/core/experiment.jank#L641-L720). Meanwhile, LYoP E74 demands **zero hidden checkboxes**: every filter must compile into an explicit, saveable `:expr` AST.

---

## 2. Selected Design (Option A — Refined)

1. **Stage 1 (Instant `O(T)` Total Preview):** `preview-bucket-filter` returns `r/ok` / `r/err`, evaluates the synthesized midpoint-cutpoint `:expr` clause directly against `(:features tr)` via `bt/eval-expr`, and runs a `±10% IQR` threshold-cliff check (emitting `:cliff-check [:cliff/skipped :zero-iqr]` when `IQR == 0`).
2. **Stage 2 (Declarative AST Synthesis + Interval Simplifier):** `strategy->expr` + `simplify-and-clauses` + `synthesize-filter-expr` compiles ANY strategy + filter clause into a minimal, contradiction-free canonical `:expr` hypothesis spec (zero hidden state, exact simplified `entry-filter-dof`).
3. **Stage 3 (Explicit 1-Click Stateful Reality Check):** `verify-bucket-filter` (100% stateless in `plumbline.core.features`; cached strictly in `studio.jank`'s `o9-verify-filter-cache`) executes `bt/run-backtest` on the synthesized spec and returns `r/ok` / `r/err` with the **Shortcut-vs-Reality Diff** and unified monoidal `r/warn` notices.

---

## 3. Detailed Technical Design

### 3.1 Guaranteeing Law #23b (`strategy->expr` Desugaring Identity) by Construction

Rather than maintaining two parallel implementations (imperative built-in strategy functions vs. `:expr` ASTs) that could drift by 1 ULP or diverge on `:buy-and-hold` edge cases:

1. **Add literal `[:always]` (and boolean `true`) to `bt/eval-expr`:** `:buy-and-hold` desugars to `:buy [:always], :sell nil` — total over all finite prices including `0.0` or negative spreads.
2. **Hoist `:max-entries-per-day` into `phase-4-signal`:** Applied uniformly to every strategy (including `:expr`; `:orb` defaults to `1`, others `nil` = unlimited).
3. **Single Source of Truth in `backtest.jank`:** Every built-in strategy in `strategies` **delegates directly to `(strategy->expr params)`** at strategy compilation time before `transduce`:

| Built-in `:name` | Canonical `:buy` AST | Canonical `:sell` AST | Preserved Gate |
|---|---|---|---|
| `:sma-crossover` | `[:gt :sma-fast :sma-slow]` | `[:lt :sma-fast :sma-slow]` | Optional `:max-entries-per-day` |
| `:ema-crossover` | `[:gt :ema-fast :ema-slow]` | `[:lt :ema-fast :ema-slow]` | Optional `:max-entries-per-day` |
| `:vwap-reversion` | `[:lt :c [:mul :vwap (- 1.0 z-band)]]` | `[:gt :c :vwap]` | Optional `:max-entries-per-day` |
| `:buy-and-hold` | `[:always]` | `nil` | Optional `:max-entries-per-day` |
| `:orb` | `[:and :or-complete? [:gte :session-minute or-minutes] [:gt :c :or-high] ...optional gap/rvol/cutoff...]` | `nil` *(exits via O6 risk plan)* | `:max-entries-per-day` (default `1`) |
| `:expr` | `(:buy strategy)` *(identity)* | `(:sell strategy)` *(identity)* | Optional `:max-entries-per-day` |

Because built-in strategies execute the exact AST produced by `strategy->expr`, **Law #23b holds by construction** (strict bit-identity, zero ULP drift).

### 3.2 Degenerate-Input Totality & Midpoint Cutpoints (`bucket-filter->expr`)

For `partition-tie-safe-buckets`:
- When $K < 2$ (`valid-count == 0`, `N == 1`, or all valid values tied into 1 atomic run), `crunch-column` returns explicit tagged `:status [:crunch/insufficient-buckets {:reason :empty-trades | :all-values-missing | :all-values-tied}]` and `:buckets` with `0` or `1` entry — **never** dividing by zero or indexing a non-existent midpoint $\tau_0$.
- `bucket-filter->expr` returns `r/err :insufficient-buckets :buckets ...` when $K < 2$, and `kit.ui-facade` renders `Exclude Worst` / `Keep Top` as `disabled-action` with an explicit `:disabled-reason`.
- When $K \ge 2$, strict tie-safe separation `max(B_b) < min(B_{b+1})` guarantees exact midpoint cutpoints $\tau_b = \frac{\max(B_b) + \min(B_{b+1})}{2}$:

| Action (`mode`) | Target Bucket | Synthesized Clause | DoF Cost | Guardrail |
|---|---|---|---|---|
| `:exclude-worst` | Lowest (`b = 0`) | `[:gt col τ_0]` | `1` | Preferred tail prune |
| `:exclude-worst` | Highest (`b = K-1`) | `[:lt col τ_{K-2}]` | `1` | Preferred tail prune |
| `:exclude-worst` | Interior (`0 < b < K-1`) | `[:or [:lt col τ_{b-1}] [:gt col τ_b]]` | `2` | `r/warn :two-sided-range-overfit` |
| `:keep-top` | Lowest (`b = 0`) | `[:lt col τ_0]` | `1` | Preferred tail keep |
| `:keep-top` | Highest (`b = K-1`) | `[:gt col τ_{K-2}]` | `1` | Preferred tail keep |
| `:keep-top` | Interior (`0 < b < K-1`) | `[:and [:gt col τ_{b-1}] [:lt col τ_b]]` | `2` | `r/warn :two-sided-range-overfit` |

### 3.3 Pure AST Interval-Simplifier (`simplify-and-clauses` & `synthesize-filter-expr`)

When stacking filters, `simplify-and-clauses` flattens `[:and ...]`, merges redundant single-column bounds (`[:gt :rvol 1.2]` + `[:gt :rvol 1.5]` → `[:gt :rvol 1.5]`), rejects contradictory bounds (`[:gt :rvol 2.0]` + `[:lt :rvol 1.0]` → `r/err :contradictory-filter-bounds`), and counts `entry-filter-dof` on the simplified AST:

```clojure
(defn- flatten-and [expr]
  (if (and (vector? expr) (= :and (first expr)))
    (mapcat flatten-and (rest expr))
    [expr]))

(defn- bound-op? [clause]
  (and (vector? clause)
       (= 3 (count clause))
       (contains? #{:gt :gte :lt :lte} (first clause))
       (keyword? (second clause))
       (number? (nth clause 2))))

(defn- tighter-lower [[op1 v1 :as b1] [op2 v2 :as b2]]
  (let [d1 (double v1) d2 (double v2)]
    (cond
      (> d1 d2) b1
      (< d1 d2) b2
      (= op1 :gt) b1
      :else b2)))

(defn- tighter-upper [[op1 v1 :as b1] [op2 v2 :as b2]]
  (let [d1 (double v1) d2 (double v2)]
    (cond
      (< d1 d2) b1
      (> d1 d2) b2
      (= op1 :lt) b1
      :else b2)))

(defn- interval-contradiction? [[l-op l-val] [u-op u-val]]
  (let [dl (double l-val) du (double u-val)]
    (or (> dl du)
        (and (<= (cpp/fabs (- dl du)) 1e-12)
             (not (and (= l-op :gte) (= u-op :lte)))))))

(defn simplify-and-clauses
  "Merges single-column bounds and detects contradictions.
   Returns [:ok {:clauses [...] :dof n}] or [:err {:code :contradictory-filter-bounds ...}]."
  [clauses]
  (let [bounds (filter bound-op? clauses)
        others (vec (distinct (remove bound-op? clauses)))
        grouped
        (reduce
         (fn [acc [op col v]]
           (if (contains? #{:gt :gte} op)
             (update-in acc [col :lower] #(if % (tighter-lower % [op (double v)]) [op (double v)]))
             (update-in acc [col :upper] #(if % (tighter-upper % [op (double v)]) [op (double v)]))))
         {}
         bounds)
        contradictions
        (vec (for [[col {:keys [lower upper]}] grouped
                   :when (and lower upper (interval-contradiction? lower upper))]
               {:col col :lower lower :upper upper}))]
    (if (seq contradictions)
      (r/err :contradictory-filter-bounds :buy
             (str "Contradictory filter bounds: " (pr-str contradictions)))
      (let [merged-bounds
            (mapcat (fn [[col {:keys [lower upper]}]]
                      (cond-> []
                        lower (conj [(first lower) col (second lower)])
                        upper (conj [(first upper) col (second upper)])))
                    (sort-by (comp name key) grouped))
            all-clauses (vec (concat others merged-bounds))]
        (r/ok {:clauses all-clauses
               :dof     (count all-clauses)})))))

(defn synthesize-filter-expr
  "Desugars `spec` via `strategy->expr`, conjoins `clause`, and simplifies redundant bounds."
  [spec clause]
  (let [base-spec (strategy->expr spec)
        existing  (get-in base-spec [:strategy :buy])
        raw-list  (if (or (nil? existing) (= existing [:always]))
                    [clause]
                    (concat (flatten-and existing) [clause]))]
    (r/rmap (simplify-and-clauses raw-list)
            (fn [{:keys [clauses dof]}]
              (let [new-buy (if (= 1 (count clauses))
                              (first clauses)
                              (into [:and] clauses))]
                {:spec             (assoc-in base-spec [:strategy :buy] new-buy)
                 :entry-filter-dof dof})))))
```

### 3.4 Two-Track `preview-bucket-filter` & `verify-bucket-filter` + Unified `r/warn`

Both functions live in stateless `plumbline.core.features`, return explicit `r/ok` / `r/err` results, and merge warnings strictly via `r/warn` + `r/merge-warnings`:

- **`preview-bucket-filter [closed-trades col-kw mode crunch-res]`:**
  - Returns `r/err` if `crunch-res` has `:status [:crunch/insufficient-buckets ...]` or `mode` is invalid.
  - Partitions `closed-trades` via `(bt/eval-expr clause (:features tr))`.
  - Runs `±10% IQR` threshold-cliff check:
    - If `(<= iqr 1e-12)`: records `:cliff-check [:cliff/skipped :zero-iqr]` (never silently evaluates the same cutpoint 3 times).
    - Otherwise evaluates `thr ± 0.10 * iqr`, returning `:cliff-check [:cliff/ok {:minus ... :exact ... :plus ...}]` or `[:cliff/detected {...}]` + `r/warn :filter-threshold-cliff`.
- **`verify-bucket-filter [spec candle-series fx-rate-fn col-kw mode crunch-res]`** (optional 7-arity accepts `backtest-fn`):
  - Composes `r/rbind` over `bucket-filter->expr` → `synthesize-filter-expr` → `preview-bucket-filter` → `backtest-fn` (baseline + synthesized spec).
  - Returns `r/ok {:col :mode :clause :synthesized-spec :entry-filter-dof :baseline :projected :verified :diff {:unlocked-trade-delta ... :delta-pnl-vs-base ... :delta-pnl-vs-proj ... :delta-avg-r-vs-base ... :delta-avg-r-vs-proj ... :delta-dd-vs-base ...} :warnings merged-warnings}`.
  - Merges Stage-1 + Cruncher + Stage-3 warnings through `r/merge-warnings`: `:filter-path-divergence`, `:filter-threshold-cliff`, `:low-trades-per-dof`, `:filter-stacking-warning`, `:two-sided-range-overfit`, `:cruncher-in-sample-only`.

### 3.5 CLI & Zero-FFI Studio Integration (All Caches Strictly in `studio.jank`)

- **CLI (`plumbline.cli`):** `--prune-worst` runs Stage 1 + prints synthesized `:expr`; `--verify-filter` runs Stage 3 + prints Shortcut-vs-Reality Diff table and attaches `:verified-filter` to `--edn` / `--out`.
- **Studio (`ui_surfaces.jank` + `studio.jank`):**
  - `o9-cruncher-cache` and `o9-verify-filter-cache` live strictly in `studio.jank` (never inside `plumbline.core.features`).
  - `Column Cruncher (O9)` toolbar exposes `Column`, `Buckets` (`3`/`4`/`5`), `Exclude Worst`, `Keep Top`, `Verify Filter`, and `Clear Filter` via `kit.ui-facade` (disabling filter actions cleanly when `[:crunch/insufficient-buckets ...]` or 0 closed trades).

---

## 4. Executable Algebraic Laws (Law #23a–#23c)

- **Law #23a (Preview Exactness, AST Equivalence & Interval Simplification):** Excluding bucket $b$ subtracts exact `(:count b)` and `(:total-pnl b)`; `bt/eval-expr` on synthesized `:expr` yields the exact same kept indices as `preview-bucket-filter`; `simplify-and-clauses` tightens redundant bounds (`dof` not inflated) and rejects contradictory bounds via `r/err :contradictory-filter-bounds`.
- **Law #23b (`strategy->expr` Desugaring Identity — By Construction):** For every built-in strategy (`:sma-crossover`, `:ema-crossover`, `:vwap-reversion`, `:buy-and-hold`, `:orb`), `(bt/run-backtest (strategy->expr spec) cs fx)` produces bit-identical `:trades` and `:kpis` to `(bt/run-backtest spec cs fx)`.
- **Law #23c (Verify-Filter Soundness):** Every trade opened in `(:verified ...)` satisfies `(bt/eval-expr clause (:features tr)) == true`.
