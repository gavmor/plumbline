# ADR 2026-12-26: Wave 4 (`O7`) — Excursion Diagnostics, MAE/MFE Stop-Sweep, & Trade-on-Chart Inspector

- **Status:** Proposed (Ready for Implementation)
- **Date:** 2026-12-26
- **Repo Path:** [`docs/adr/2026-12-26-wave-4-o7-excursion-diagnostics.md`](file:///home/antigravity/sparcero-workbench/docs/adr/2026-12-26-wave-4-o7-excursion-diagnostics.md)
- **Evidence Chain:**
  - [`podcast-acceptance.md`](file:///home/antigravity/sparcero-workbench/docs/podcast-acceptance.md) · [`podcast-gaps.md`](file:///home/antigravity/sparcero-workbench/docs/podcast-gaps.md) *(closes Gaps #2, #3, and #8; remaining gaps: **13 → 10**)*
  - [`design-studio-o7.md`](file:///home/antigravity/sparcero-workbench/docs/design-studio-o7.md) *(5 podcast-grounded personas, 2 rounds, 20 dot-votes)*
  - [`wave-4-o7.feature`](file:///home/antigravity/sparcero-workbench/docs/specs/wave-4-o7.feature)
  - Companion prior ADR: [`2026-12-26-wave-3-o6-backtest-risk-core.md`](file:///home/antigravity/sparcero-workbench/docs/adr/2026-12-26-wave-3-o6-backtest-risk-core.md)

---

## 1. Why ("So what?")

Wave 3 (`O6`) shipped realistic stop/target execution, overnight gap-through-stop clamping, decoupled 1R/phantom-stop sizing, DST-safe EOD flat-out, pain-first survival KPIs, `ablate-stops`, and `n-bar-edge-ladder`. Yet traders still cannot answer the three empirical questions raised across every excursion and tape-reading episode we mined (**Build 2 / `O7`**, closing **Gaps #2, #3, and #8**):

1. **No per-trade ATR-normalized MAE/MFE or excursion ordering (Gap #2):** Closed trades record only entry price, exit price, and realized R. Traders cannot measure how much adverse heat (`MAE`) winners routinely endure, how much open profit (`MFE`) leaks away as giveback (`Exit Efficiency`), or whether adverse heat occurred *before* favorable expansion — a classic trap when naive scalar MAE/MFE values lack bar timestamps (Dave Mabe & Michael Nauss, CMT, *Line Your Own Pockets* E103; John Sweeney, *Maximum Adverse Excursion*; Thomas Stridsman).
2. **No single-pass MAE stop-sweep ("4-chart shortcut") or volatility-normalized `Entry E-Ratio(h)` (Gap #3):** Finding a stable stop plateau currently requires manually running dozens of backtests, risking both peak-picking curve-fitting and ultra-tight stop slippage delusions (`< 0.50 ATR`), while lacking an uncensored forward-bar `Entry E-Ratio(h)` to decouple pure entry edge from exit leakage (David Bergstrom / Build Alpha, *Better System Trader* Ep. 079; *Line Your Own Pockets* E103).
3. **No visual Trade-on-Chart candle inspection or outlier forensics (Gap #8):** Aggregate backtest tables hide Round-Trippers (high MFE ending flat/red), Stopped-Then-Ran wick harvests, and lottery-ticket concentration (Top-1/3/5 winner dependency). Traders must be able to jump from any `Trade Log` row or outlier queue directly onto the exact OHLC candles where the trade lived and died (Tom Dante, Peter Brandt, Griff).

---

## 2. What Is This? (Decision, Alternatives & Detailed Design)

### Alternatives Considered

| Option | Pros | Cons | Verdict |
|---|---|---|---|
| **A. Flat nullable excursion keys + inline post-exit scan in `step-bar`** | Fewer nested maps; single loop computes `:stopped-then-ran?`. | Permits illegal half-populated ATR/R states (`:atr-valid? false` with non-nil `:mae-atr`); breaks Law 1 / Zero Look-Ahead inside `step-bar`; breaks monoid associativity if percentiles are folded inline. | **Rejected** |
| **B. New ImPlot C++ FFI (`SetNextAxisLimits`, interactive plot picking) + new Studio tab** | Jumps to full-series Charts tab with custom zoom window. | Requires upstream `cljn-cosmo` C++ FFI release; couples layout geometry to ImPlot C++ internals; breaks 1280×800 vertical chrome budget. | **Rejected** |
| **C. Proof-carrying `phase-bar-exposure` + grouped `:atr-excursion`/`:r-excursion` sub-maps + free-monoid `excursion-monoid` + unit-tagged post-hoc `experiment.jank` + pure EDN `excursion-views` + zero-FFI Studio `Lower View` modes** | 100% causal single-pass `step-bar`; makes illegal excursion states unrepresentable; strict monoid associativity; every visual overlay unit-testable without ImGui/FFI; zero new C++ FFI; 0px extra vertical chrome at 1280×800. | Adds one small pure projection namespace (`sparcero.core.excursion-views`) and two modes to `Lower View`. | **Chosen (Design Studio + FP Architecture Consensus)** |

---

### 2.1 Causal `phase-bar-exposure` & Direction-Total Per-Trade Schema (`sparcero.core.backtest`)

Keep [`step-bar`](file:///home/antigravity/sparcero-workbench/src/sparcero/core/backtest.jank) strictly single-pass and 100% causal:
- Freeze `:entry-atr` from bar `t`'s causal `:prev-atr` (never current bar `:atr`) and store integer `:entry-bar-idx` and `:exit-bar-idx` into the candle vector for O(1) `subvec` Trade Replay and O(`T * K`) forward E-Ratio scanning.
- Route every bar's price exposure through one pure **`phase-bar-exposure`** function taking explicit `running-extrema` (`{:min-px :max-px}`, zero implicit inputs) and returning a named map (zero positional tuples):

```clojure
;; (phase-bar-exposure phase bar running-extrema exec-px stop-px target-px)
;;   running-extrema := {:min-px double, :max-px double}
;;   returns         := {:low-exposed double, :high-exposed double, :exit-bar-ambig? boolean}
;;
;; Rules:
;;   Phase 1 (:gap-stop | :target-gap | :eod-stop-open | :eod-target-open | :time-exit | :signal @ open[t]):
;;     {:low-exposed exec-px, :high-exposed exec-px, :exit-bar-ambig? false} ;; NEVER reads h[t]/l[t]
;;   Phase 2 (:stop @ stop-px):
;;     {:low-exposed stop-px, :high-exposed (max open[t] stop-px),
;;      :exit-bar-ambig? (> high[t] (:max-px running-extrema))}
;;   Phase 2 (:target @ target-px):
;;     {:low-exposed (min open[t] target-px), :high-exposed target-px,
;;      :exit-bar-ambig? (< low[t] (:min-px running-extrema))}
;;   Holding / Phase 3 (:eod-flat) / Phase 4 (:same-close):
;;     {:low-exposed low[t], :high-exposed high[t], :exit-bar-ambig? false}
```

- **Strict Earliest-Extremum Timestamps:** `:mae-bar-idx` / `:mae-t-sec` update only on strict adverse improvement (`<` for `:long`, `>` for `:short`); `:mfe-bar-idx` / `:mfe-t-sec` update only on strict favorable improvement (`>` for `:long`, `<` for `:short`). `:excursion-order` is `:mae-first` when `mae-bar-idx < mfe-bar-idx`, `:mfe-first` when `mfe-bar-idx < mae-bar-idx`, and `:same-bar-ambig` when `(= mae-bar-idx mfe-bar-idx)`.
- **Canonical Positive Adverse Magnitude (`T1`, 5–0 unanimous):** `:mae-pct >= 0.0`, `:mae-atr >= 0.0`, `:mae-r >= 0.0` match existing `:max-drawdown-pct >= 0.0`, Sweeney's positive X-axis, `E-Ratio = mean(MFE_h) / mean(MAE_h)`, and `mae-atr >= k` sweep predicates with zero sign-flip bugs.
- **Coupled Optional Sub-Maps (No Scattered `nil`s / No `:atr-valid?` Flag):** Either a complete `:atr-excursion` map or `nil` (when `prev-atr` is `nil` or `<= 1e-12`), and either a complete `:r-excursion` map or `nil` (when `initial-r <= 0`). Direction-agnostic `:min-px` / `:max-px` paired with `:direction` (`:long | :short`) keep price enclosure total across both directions:

```clojure
{:schema/version  1
 :direction       :long            ;; :long | :short
 :entry-bar-idx   142
 :exit-bar-idx    151
 :entry-px        100.00
 :exec-exit-px    101.40

 ;; Direction-agnostic price-space extrema (always populated)
 :min-px          97.85
 :max-px          105.40
 :mae-pct         2.15             ;; positive adverse magnitude >= 0.0
 :mfe-pct         5.40             ;; positive favorable magnitude >= 0.0

 ;; Chronology & efficiency
 :mae-bar-idx     144
 :mfe-bar-idx     149
 :mae-t-sec       1737504000
 :mfe-t-sec       1737936000
 :excursion-order :mae-first       ;; :mae-first | :mfe-first | :same-bar-ambig
 :exit-eff        0.56             ;; favorable-pnl-px / favorable-excursion-px when > 0, else nil

 ;; Coupled ATR-normalized sub-map: complete map or nil (never half-populated)
 :atr-excursion
 {:entry-atr    2.15               ;; frozen causal :prev-atr (> 1e-12)
  :mae-atr      1.00               ;; >= 0.0
  :mfe-atr      2.51               ;; >= 0.0
  :giveback-atr 1.11}              ;; max(0.0, mfe-atr - gross-pnl-atr)

 ;; Coupled R-normalized sub-map: complete map or nil (when initial-r <= 0)
 :r-excursion
 {:initial-r 4.30
  :mae-r     0.50                  ;; >= 0.0
  :mfe-r     1.26}}                ;; >= 0.0
```

---

### 2.2 Strictly Associative `excursion-monoid` & Post-Fold Projection (`sparcero.core.backtest`)

Exact percentiles (`p50`/`p75`/`p90`) and medians are not associative over fixed-size numeric summaries. Therefore `excursion-monoid` (living alongside [`trade-stats-monoid`](file:///home/antigravity/sparcero-workbench/src/sparcero/core/backtest.jank#L933) in `backtest.jank`) carries strictly associative operations with a neutral `:empty` identity — including **free-monoid sample vectors** (`:winner-mae-atrs []`, `:exit-effs []`, combined via `into`) — while `finalize-excursion-summary` projects ratios, quantiles, nil-safe 0-trade extrema, and sample-size flags post-fold:

```clojure
(def excursion-monoid
  {:empty
   {:excursion-valid-n  0
    :skipped-zero-atr   0
    :mae-atr-sum        0.0
    :mfe-atr-sum        0.0
    :giveback-atr-sum   0.0
    :worst-mae-atr      0.0        ;; identity for max over >= 0.0 magnitudes
    :best-mfe-atr       0.0
    :ambig-order-count  0
    :winner-mae-atrs    []         ;; free-monoid sample vectors for exact post-fold quantiles
    :exit-effs          []}

   :combine
   (fn [a b]
     {:excursion-valid-n  (+ (:excursion-valid-n a)  (:excursion-valid-n b))
      :skipped-zero-atr   (+ (:skipped-zero-atr a)   (:skipped-zero-atr b))
      :mae-atr-sum        (+ (:mae-atr-sum a)        (:mae-atr-sum b))
      :mfe-atr-sum        (+ (:mfe-atr-sum a)        (:mfe-atr-sum b))
      :giveback-atr-sum   (+ (:giveback-atr-sum a)   (:giveback-atr-sum b))
      :worst-mae-atr      (max (:worst-mae-atr a)    (:worst-mae-atr b))
      :best-mfe-atr       (max (:best-mfe-atr a)     (:best-mfe-atr b))
      :ambig-order-count  (+ (:ambig-order-count a)  (:ambig-order-count b))
      :winner-mae-atrs    (into (:winner-mae-atrs a) (:winner-mae-atrs b))
      :exit-effs          (into (:exit-effs a)       (:exit-effs b))})})
```

`finalize-excursion-summary` projects `:excursion-summary` alongside `:kpis` in `run-backtest`:
- `:mean-mae-atr`, `:mean-mfe-atr`, `:lifetime-mfe-mae-ratio` *(distinct from uncensored `Entry E-Ratio(h)`)*, `:mean-giveback-atr`, `:worst-mae-atr` (`nil` when `n == 0`), `:best-mfe-atr` (`nil` when `n == 0`), `:winner-mae-p50`, `:winner-mae-p75`, `:winner-mae-p90`, `:median-exit-eff`, `:ambig-order-count`, `:skipped-zero-atr`, `:low-n-warning?` (`< n 30`), `:critical-n?` (`< n 15`).

---

### 2.3 Unit-Tagged Post-Hoc Analyzers & `O6` Synergy (`sparcero.core.experiment` + `sparcero-cli`)

All multi-threshold, multi-horizon, and post-exit diagnostics live strictly in [`sparcero.core.experiment`](file:///home/antigravity/sparcero-workbench/src/sparcero/core/experiment.jank) — preserving `step-bar`'s strict causality — and validate unit-tagged inputs at the boundary via applicative `r/validate-all` (accumulating all parameter errors in one pass):

1. **`mae-stop-sweep [closed-trades k-specs]`** *(Single-Pass "4-Chart Shortcut", `E5`)*:
   - Accepts explicit unit-tagged specs `[[:atr 0.5] [:atr 1.0] ...]` (rejects unknown units or `k <= 0` via `r/validate-all`).
   - O(`T * |K|`) zero-re-simulation pass over closed trades with non-nil `:atr-excursion`: partitions by `(>= (:mae-atr (:atr-excursion t)) k)` to emit per-`k` `{:stop-spec [:atr k] :k k :total-profit-atr :pct-stopped :pct-winners-choked :win-rate-pct :expectancy-atr :ambiguous-hits :slippage-distorted?}`.
   - **Hard Guards:** Flags `k < 0.50` as `:slippage-distorted? true`; scores neighborhood **plateau stability** (`min(score(k-Δ), score(k), score(k+Δ))`) rejecting single-step needle spikes (`min/max < 0.80`) and reporting widest stable `[plateau-lo, plateau-hi]`; emits `:low-n-warning?` (`N < 30`) / `:critical-n?` (`N < 15`); blocks single-pass joint `(stop, target)` optimization (**E103 Two-Pass Ordering Guard**).
2. **`verify-mae-stop-k [spec candle-series fx-rate-fn stop-spec]`** *(Unanimous 5/5 `E6` — "Shortcut-vs-Reality Diff")*:
   - Validates `stop-spec` is `[:atr k]` (`k > 0`).
   - Composes directly onto `O6`'s `exp/run-sweep` + `stop->phantom` 1R-preserving geometry (`:stop [:atr k]`, `:eval-mode :intraday-hl`), returning `{:stop-spec [:atr k] :projected ... :verified ... :delta-expectancy-atr ... :gap-drag-r ... :reentry-trade-delta ...}` so traders see exact gap-through slippage, same-bar ambiguity, and re-entry divergence vs. the single-pass shortcut.
3. **`compute-e-ratio [candle-series closed-trades horizons]`** *(`E7`, shares `O6`'s `n-bar-edge-ladder` horizon grid)*:
   - Validates non-empty positive integer `horizons` (default `[1 3 5 10 20]`).
   - Scans uncensored forward bars `[entry-bar-idx .. entry-bar-idx + h]` for every trade with non-nil `:atr-excursion`, computing `Entry E-Ratio(h) = mean(MFE_h / entry-atr) / mean(MAE_h / entry-atr)` (`nil` when `mean-mae == 0` or `n == 0`) plus directional `path-efficiency = mean(|c[i+h] - entry| / sum(|delta c|))`, alongside `N < 30` / `N < 15` flags.
4. **`annotate-forensic-trades [candle-series closed-trades {:keys [post-exit-bars round-trip-r-min stopped-ran-atr-min]}]`** *(`E10`, strictly post-hoc)*:
   - Validates `post-exit-bars >= 0` (default `10`).
   - Tags `:round-tripper?` (`(and (<= pnl 0.0) (or (>= mfe-r 1.5) (>= mfe-atr 2.0)))`).
   - For `:stop` exits only, scans up to `post-exit-bars` past `:exit-bar-idx` to compute `:post-exit-mfe-atr` and `:stopped-then-ran?` (`>= 1.5 ATR` favorable move past entry).
   - Computes `:fragility-audit` (**Top-1 / Top-3 / Top-5 Winner Removal** expectancy & total-R deltas, `:round-tripper-count`, `:round-tripper-giveback-atr`, `:stopped-then-ran-pct`).
5. **CLI 1:1 Parity (`sparcero-cli backtest`):** Add `--mae-sweep 0.5,1,1.5,2,2.5,3,4`, `--verify-stop-k <k>`, `--e-ratio-horizons 1,3,5,10,20`, and `--fragility-audit`, outputting human tables and deterministic EDN artifacts (`--edn`).

---

### 2.4 Pure Plot Projections (`sparcero.core.excursion-views`) & Zero-FFI Studio Surface

Keep all chart geometry 100% pure and testable without ImGui or C++ FFI in a dedicated namespace **`src/sparcero/core/excursion_views.jank`**:
- **`mae-scatter-view [trades excursion-summary stop-spec active-stop-atr]`** → pure EDN `{:winners [[x y]...] :losers [...] :ambiguous [...] :vlines [...]}`
- **`mfe-giveback-view [forensic-trades]`** → pure EDN `{:winners [...] :round-trippers [...] :capture-diagonal [[x0 y0 x1 y1]]}`
- **`mae-sweep-view [sweep-res verified-res stop-spec]`** → pure EDN `{:expectancy-line ... :pct-stopped-bars ... :vlines ... :verified-point ...}`
- **`e-ratio-view [e-ratio-res]`** → pure EDN `{:bars ... :baseline-y 1.0 :low-n-warning? ...}`
- **`filter-leak-reel [forensic-trades filter-key]`** → pure ordered index list for `:all | :worst-mae | :round-trippers | :stopped-then-ran | :ambiguous`
- **`trade-replay-view [candle-series forensic-trade excursion-summary {:keys [pad stop-spec show-k-line?]}]`** → validates `pad >= 0` and unit-tagged `stop-spec`; slices `subvec` `[max(0, entry-pad) .. min(N, exit+pad+1)]` and returns pure EDN `{:ohlc-bars [...] :markers {:entry :exit :mae :mfe} :segments {:entry :stop :target :p90-heat-envelope :linked-k-stop :giveback-zone} :vlines [...] :anatomy {...}}`.

**Zero new C++ FFI in `cljn-cosmo`:** [`studio.jank`](file:///home/antigravity/sparcero-workbench/src/sparcero/studio.jank) adds existing `ui.plot_named_segments` and `ui.plot_vline` from [`plot_bridge.hpp`](file:///home/antigravity/cljn-cosmo/cpp/plot_bridge.hpp) to `:refer-global`, acting strictly as the thin boundary translator from `excursion-views` EDN → ImPlot buffers:
- **1280×800 Budget (0px extra vertical chrome, zero `.ui-facade-allow`):** Extend `bt-lower-view-options` from 4 → 6 modes: `Drawdown | Exit Audit | Trade Log | Stop Ablation | Excursion & Sweep | Trade Replay`.
  - **`Trade Log` → 1-Click `"Inspect"`:** Benign row action sets `:bt-selected-trade-idx` and switches `Lower View` → `"Trade Replay"`.
  - **Anti-Hindsight Guardrail (`T5`):** `Trade Replay`'s `[:atr k]` stop-line overlay is linked directly to `Excursion & Sweep`'s full-sample `k` control, always shown alongside the full-sample `entry - winner_p90_mae` Normal Heat Envelope (`E9`) and the 1-click **`Verify Stop` (`E6`)** stateful re-run button.
  - **60Hz Discipline & Input Bounds:** 1-slot caches (`excursion-sweep-cache`, `e-ratio-cache`, `forensic-cache`), slice-diffed `install-plot-watch!` (`excursion-plot-slice`, `replay-plot-slice`), declarative `kit.ui-facade` descriptors in `ui_surfaces.jank`, and atom `:validator` enforcing `k > 0` and `pad >= 0`.

---

### 2.5 Executable Algebraic & Domain Laws (`sparcero.core.backtest-laws-test`)

1. **Monoid Law (`excursion-monoid` Identity & Associativity):** Across 100+ deterministic generated triples `(a, b, c)`, `(combine empty a) ≈ a`, `(combine a empty) ≈ a`, and `(combine a (combine b c)) ≈ (combine (combine a b) c)` (epsilon `1e-9` on floating sums; exact `=` on integer counts, `max`, and concatenated sample vectors).
2. **Law 7 (Direction-Total Excursion Sign & Enclosure):** For both `:long` and `:short`, `(<= min-px entry-px max-px)`, `(<= min-px exec-exit-px max-px)`, `(>= mae-pct 0.0)`, `(>= mfe-pct 0.0)`; when `:atr-excursion` is non-nil, `(>= mae-atr 0.0)`, `(>= mfe-atr 0.0)`, and `(<= (- mae-atr) gross-pnl-atr mfe-atr)`.
3. **Law 8 (Chronology & Ambiguity Equivalence):** `(<= entry-bar-idx mae-bar-idx exit-bar-idx)`, `(<= entry-bar-idx mfe-bar-idx exit-bar-idx)`, and `(= mae-bar-idx mfe-bar-idx) <=> (= :same-bar-ambig excursion-order)`.
4. **Law 9 (Exit-Bar Zero Look-Ahead):** Truncating `candles` at `exit-bar-idx` yields bitwise-identical excursions; mutating `high[exit-bar-idx]` / `low[exit-bar-idx]` leaves Phase-1 (`:gap-stop` / `:signal` @ open) excursions bitwise-identical.
5. **Law 10 (Price-Scale Invariance & Zero-ATR Total Safety):** Scaling all OHLC prices by `k > 0` leaves `:atr-excursion`, `:exit-eff`, and `Entry E-Ratio(h)` invariant; when `prev-atr` is `nil` or `<= 1e-12`, `:atr-excursion` is `nil` (never `0.0`, `NaN`, or a half-populated map).
6. **Law 11 (MAE Stop-Sweep Monotonicity):** Across increasing `k > 0` in `[:atr k]`, `pct-stopped(k)` and `pct-winners-choked(k)` are monotonically non-increasing.
7. **Law 12 (E-Ratio Horizon Monotonicity):** For every valid entry, uncensored cumulative `MFE_h` and `MAE_h` are monotonically non-decreasing in `h`.

---

### 2.6 Explicit Scope Deferrals (`O7.5`)
- **`E4` (Early-Window Scale-In Matrix):** Deferred to `O7.5` so Wave 4 stays focused on stop placement, giveback, and forensic candle review before pyramiding.
- **`E8` (`M = 200` Drift-Adjusted Random-Entry E-Ratio Null Band `E_rand95`):** Deferred from automatic 60Hz Studio runs to protect frame budgets; `N < 30` / `N < 15` sample-size gates ship in Core `O7`, while on-demand cached `M = 200` null draws stay an explicit `O7.5` enhancement.

---

## 3. Now What?

Implementing `O7` flips 3 pinned `pod/*` gap contracts (**Gaps #2, #3, and #8**) from `:gap` to `:representable` (reducing remaining recorded podcast gaps from **13 → 10**), adds host `jank` property tests for `excursion-monoid` + Laws #7–#12 + pure `excursion-views` projections, adds CLI e2e checks for `--mae-sweep` / `--verify-stop-k` / `--e-ratio-horizons` / `--fragility-audit`, and adds GOOS `studio-acceptance-test` coverage for `Excursion & Sweep`, `Trade Log -> Inspect`, and `Trade Replay` with zero new C++ FFI and zero `.ui-facade-allow` exemptions.
