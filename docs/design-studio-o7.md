# Labs Design Studio — Wave 4 (`O7`: Excursion Diagnostics, MAE/MFE Stop-Sweep, & Trade-on-Chart Inspector)

Memorialized output of a facilitated 2-round **Design Studio** workshop ([`labs-practices-skill`](https://github.com/gavmor/labs-practices-skill), `references/practices/design-studio/index.md`) for **`O7` (Excursion Diagnostics, MAE/MFE Stop-Sweep, & Trade-on-Chart Inspector)**, closing **Gaps #2, #3, and #8** from [`podcast-gaps.md`](file:///home/antigravity/sparcero-workbench/docs/podcast-gaps.md) (reducing remaining recorded podcast gaps from **13 → 10**).

---

## 1. Framing & Podcast-Grounded Personas

**How Might We (HMW):**
> *"How might we design `O7` (per-trade ATR-normalized MAE/MFE, excursion timestamps + two-pass ordering guard, single-pass MAE stop-sweep '4-chart shortcut', volatility-normalized E-Ratio / path efficiency, and Trade-on-Chart candle inspection) across `backtest.jank`, `experiment.jank`, `sparcero-cli`, and the 1280×800 Dear ImGui Studio Backtest tab (`kit.ui-facade`, ideally zero new C++ FFI) so traders diagnose stop placement, giveback, and outlier trades without curve-fitting or hidden settings?"*

| Persona | Podcast Interviewee Grounding | Verified Primary Sources | Core Design Lens for `O7` |
|---|---|---|---|
| **Dave & Michael** | **Dave Mabe** & **Michael Nauss, CMT** | *Line Your Own Pockets* E103 verbatim transcript (`03:53–06:33`, `15:10`, `22:35–25:42`, `36:47–41:55`) | Literal `$10→$9→$12→$11` MAE/MFE anatomy; ATR normalization across price regimes; single-pass 4-chart MAE stop-sweep hunting wide plateaus; `< 0.50 ATR` tight-stop slippage trap; scalar timestamp ordering trap & E103 two-pass stop-first rule; early-window scale-in excursions. |
| **David Bergstrom** | **David Bergstrom** (Founder, Build Alpha) | *Better System Trader* [Ep. 079](https://bettersystemtrader.com/79/); [Build Alpha E-Ratio](https://www.buildalpha.com/eratio/) | Volatility-normalized **E-Ratio** (`mean(MFE_h/ATR_0) / mean(MAE_h/ATR_0)` over uncensored forward bars `h = 1..K` vs. `1.0` random baseline); plateau-stability scoring over peak-picking; hard sample-size gates (`N < 30` amber, `N < 15` red); drift-adjusted null bands. |
| **Sweeney & Stridsman / Reid** | **John Sweeney** + **Thomas Stridsman** + **Adrian Reid** | *Maximum Adverse Excursion* (Wiley, 1997); *Trading Systems That Work*; *Enlightened Stock Trading* | Winner vs. Loser MAE separation scatter; MFE giveback & Exit Efficiency (`y = x` capture diagonal); explicit distinction between **Trade Drawdown (per-trade MAE)** and **Portfolio Drawdown** so traders do not panic-override normal winner heat. |
| **Dante, Brandt & Griff** | **Tom Dante**, **Peter Brandt**, & **Griff** | *Chat With Traders*; *Factor Trading* ("Round-Trippers"); *PropFirmTrader* | Visual candle-by-candle Trade-on-Chart inspection ("stats whisper; candles scream"); Round-Trippers & Stopped-Then-Ran post-exit forensics; Top-1/3/5 winner-removal fragility audit; zero-friction outlier tape-reading loop. |
| **Principal Architect** | `cljn-cosmo` & Functional Design Architect | [`backtest.jank`](file:///home/antigravity/sparcero-workbench/src/sparcero/core/backtest.jank), [`experiment.jank`](file:///home/antigravity/sparcero-workbench/src/sparcero/core/experiment.jank), [`studio.jank`](file:///home/antigravity/sparcero-workbench/src/sparcero/studio.jank), [`plot_bridge.hpp`](file:///home/antigravity/cljn-cosmo/cpp/plot_bridge.hpp) | Proof-carrying `phase-bar-exposure` in causal `step-bar`; integer bar indices for O(1) `subvec` replay; strictly associative `trade-stats-monoid` extension; zero new C++ FFI; 1280×800 budget; 60Hz slice-diffed `install-plot-watch!`; 1:1 CLI/EDN/UI parity. |

---

## 2. Round 1 Divergent Elements (`E1`–`E13`) & Round 2 Dot-Vote Tally

Each persona independently sketched 4 panels (Core Data Model & Laws, Analytical Sweeps & Anti-Overfitting Guards, Studio 1280×800 UX & Trade Replay, Signature Wildcard), then reviewed the 13-element gallery wall, critiqued 6 tensions (`T1`–`T6`), and cast **4 dot-votes** (at least 2 on other personas' elements; **20 dots total**):

| Rank | ID | Element (Author) | Dots | Voters | Key Rationale |
|---:|---|---|---:|---|---|
| **#1** | **`E6`** | **E103 Two-Pass Ordering Guard + "Shortcut-vs-Reality Diff" (`verify-mae-stop-k`)** *(Dave & Michael / Architect / Bergstrom)* | **5 / 5** | Dave/Michael, Bergstrom, Sweeney/Stridsman, Dante/Brandt, Architect | **Unanimous (5–0).** Blocks blind single-pass joint `(stop, target)` curve-fitting and overlays full stateful `run-sweep` actuals directly onto projected MAE sweep curves to expose gap-through slippage, same-bar ambiguity, and re-entry drift. |
| **#2** | **`E1`** | **Proof-Carrying `phase-bar-exposure` + Frozen Causal `:entry-atr` + Bar-Index Coordinates** *(Architect)* | **3** | Dave/Michael, Bergstrom, Sweeney/Stridsman | Makes zero look-ahead on exit bars, excursion enclosure, and O(1) `subvec` windowed replay mathematical consequences of single-pass dataflow. |
| **#2** | **`E9`** | **Sweeney Winner/Loser MAE & MFE Giveback Scatters + Live Heat Budget Card + `p90` Heat Envelope** *(Sweeney & Stridsman / Reid)* | **3** | Sweeney/Stridsman, Dante/Brandt, Architect | Highest diagnostic signal per pixel; contrasts Trade Drawdown (`Winner MAE p50/p90`) vs. Portfolio Max DD and plots `entry - winner_p90_mae` on Trade Replay candles via existing `plot_named_segments`. |
| **#2** | **`E12`** | **"The Leak Reel" Outlier Filters + Linked `k ATR` Stop-Line Overlay on Candles** *(Dante, Brandt & Griff)* | **3** | Dave/Michael, Dante/Brandt, Architect | Turns passive candle replay into a fast prop-desk forensic loop (`All \| Worst MAE \| Round-Trippers \| Stopped-Then-Ran \| Ambiguous` + `[< Prev \| Next >]` + Giveback Zone), refined with Round 2's anti-hindsight guardrail. |
| **#5** | **`E7`** | **Uncensored Volatility-Normalized `Entry E-Ratio(h)` Curve (`h = 1..K`) vs. `1.0`** *(Bergstrom / Dante & Brandt / Architect)* | **2** | Bergstrom, Sweeney/Stridsman | Cleanly separates pure entry directional edge from exit leakage; composes directly onto `O6`'s `n-bar-edge-ladder` horizon grid. |
| **#6** | **`E5`** | **Single-Pass MAE Stop-Sweep ("4-Chart Shortcut") + `< 0.50 ATR` Slippage Guard + Plateau Stability** *(Dave & Michael / Sweeney / Architect)* | **1** | Dave/Michael | Prerequisite engine for unanimous `E6`; replaces 25 blind backtests with one O(`T * |K|`) plateau-seeking sweep and red-flags ultra-tight slippage cliffs. |
| **#6** | **`E8`** | **`N < 30` / `N < 15` Sample-Size Gates + Drift-Adjusted Null Band (`E_rand95`)** *(Bergstrom)* | **1** | Bergstrom | Split by consensus: hard `N < 30` (amber) / `N < 15` (red) sample-size gates ship in **Core `O7`**; `M = 200` Monte Carlo null band deferred to on-demand CLI/O7.5 to protect Studio's 16ms 60Hz budget. |
| **#6** | **`E10`** | **Post-Hoc Forensic Tags (`:round-tripper?`, `:stopped-then-ran?` `K=10`) + Top-1/3/5 Winner Removal** *(Dante, Brandt & Griff)* | **1** | Architect | Strictly post-hoc O(`T*K`) / O(`T log T`) audit in `experiment.jank`; preserves causal `step-bar` while exposing lottery-ticket fragility and premature stop-outs. |
| **#6** | **`E11`** | **Zero-FFI Windowed Trade-on-Chart Replay (`plot_ohlc_candles` + 60Hz Slice Watch)** *(Architect / All)* | **1** | Dante/Brandt | Structural backbone for `E12` using existing `plot_bridge.hpp` symbols only; zero changes to `cljn-cosmo`. |
| — | `E2, E3, E13` | Per-Trade Excursion Anatomy (`E2`), Associative Monoid + Zero-ATR Guard (`E3`), Studio Consolidation & CLI/EDN Parity (`E13`) | *(converged baseline)* | All 5 | Integrated directly into the reconciled blueprint with 5–0 alignment. |
| *Defer* | **`E4`** | **Early-Window (Scale-In) Excursions + Scale-In Matrix** *(Dave & Michael)* | **0** | *(deferred to `O7.5`)* | Unanimously deferred (including by Dave & Michael themselves) to keep Wave 4 razor-focused on stop placement, giveback, and outlier forensics before pyramiding. |

---

## 3. Six Key Tensions Resolved in Round 2 Critique

1. **`T1` — MAE Sign Convention (5–0 unanimous):** Architect's Round 1 used signed `mae-atr <= 0.0`, while the four trader personas used positive adverse magnitude `mae-atr >= 0.0`. **Resolution:** Canonical **positive adverse magnitude** (`:mae-atr >= 0.0`, `:mae-pct >= 0.0`, `:mae-r >= 0.0`, `:mfe-atr >= 0.0`). Matches existing `:max-drawdown-pct >= 0.0` in `backtest.jank`, Sweeney's positive left-to-right X-axis, `E-Ratio = mean(MFE_h) / mean(MAE_h)`, and `mae-atr >= k` stop-sweep predicates with zero sign-flip bugs. Price-space enclosure stays exact: `:mae-px <= :entry-px <= :mfe-px` and `:mae-px <= :exec-exit-px <= :mfe-px` (longs); signed return satisfies `(- :mae-atr) <= :gross-pnl-atr <= :mfe-atr`.
2. **`T2` — Studio `Lower View` Budget at 1280×800 (5–0 unanimous):** Existing `Lower View` has 4 modes (`Drawdown | Exit Audit | Trade Log | Stop Ablation`). **Resolution:** Add **exactly 2 modes** (6 total, **0px extra vertical chrome**, zero `.ui-facade-allow`, zero new C++ FFI):
   - **`Excursion & Sweep`**: 1-line sub-toolbar (`MAE Scatter | MFE Giveback | Stop Sweep | E-Ratio`, linked `k ATR` slider, `Verify Stop` button, Heat Budget & `N < 30` badge) over 1 ImPlot canvas.
   - **`Trade Replay`**: 1-line Leak Reel bar (`All | Worst MAE | Round-Trippers | Stopped-Then-Ran | Ambiguous`, `[< Prev | Next >]`, `Pad`, linked `k ATR` stop-line toggle) over 1 auto-fitted `plot_ohlc_candles` canvas. Clicking `"Inspect"` on any clipped `Trade Log` row jumps straight to `Trade Replay` in 1 click.
3. **`T3` — Uncensored Horizon E-Ratio vs. Realized Lifetime MFE:MAE (5–0 unanimous):** **Resolution:** Ship **both** under unmistakable names so entry quality is never conflated with exit management:
   - **`Entry E-Ratio(h)`** (`experiment.jank/compute-e-ratio`): uncensored forward bars `h = 1..K` from `:entry-bar-idx` measuring pure entry edge.
   - **`Lifetime MFE/MAE`** + **`Median Exit Eff %`** (`backtest.jank` `:excursion-summary`): realized closed-trade excursion ratio reflecting active stops/exits.
4. **`T4` — Post-Exit `:stopped-then-ran?` vs. Zero Look-Ahead Law (5–0 unanimous):** **Resolution:** Strict layer separation. `step-bar` in `backtest.jank` stays **100% causal** with zero post-exit state. Post-exit `K = 10` bar MFE scanning (`:post-exit-mfe-atr`, `:stopped-then-ran?`), `:round-tripper?` tagging, and Top-1/3/5 Winner Removal live strictly post-hoc in `experiment.jank/annotate-forensic-trades` indexed via `:exit-bar-idx`.
5. **`T5` — Cross-Critique Guardrails & Scope Cut (`E4`, `E8`, `E9`, `E12`):**
   - **Anti-hindsight guardrail on `E12` (Bergstrom + Sweeney/Reid critique):** Dragging a freehand stop line across 5 cherry-picked losing candles invites hindsight overfitting. **Resolution:** Link `Trade Replay`'s `k ATR` stop-line overlay directly to the full-sample `MAE Stop-Sweep` `k` control, always display the full-sample `entry - winner_p90_mae` **Normal Heat Envelope (`E9`)** alongside it, and pair it with the 1-click **`Verify Stop` (`E6`)** stateful re-run button.
   - **No dogmatic `< p85` hard-error on `E9` (Dave & Michael critique):** Right-skewed systems can legitimately choke 20% of winners to amputate 70% of full losers. **Resolution:** Display Winner MAE `p50 / p75 / p90` and `% Winners Choked` neutrally in the **Live Heat Budget** strip; let the 4-chart plateau + Shortcut-vs-Reality Diff decide.
   - **60Hz frame-budget guard on `E8` (Architect + Dave/Michael critique):** Auto-running `M = 200` Monte Carlo random-entry draws on every slider change risks breaking 16ms frame budgets in Studio. **Resolution:** Keep `N < 30` (amber) / `N < 15` (red) sample-size gates in **Core `O7`**; defer `M = 200` `E_rand95` null-band generation to **`O7.5`** (or an explicit CLI-only / on-demand cached pass). Defer **`E4` (Early-Window Scale-In Matrix)** to **`O7.5`**.
6. **`T6` — Composition with `O6` (`n-bar-edge-ladder` & `ablate-stops`, 5–0 unanimous):**
   - `compute-e-ratio` shares the exact same `horizons` vector (`[1 3 5 10 20]`) with `O6`'s `n-bar-edge-ladder` so CLI horizon tables report both close-to-close realized R and intrabar `Entry E-Ratio(h)`.
   - `verify-mae-stop-k` delegates directly to `O6`'s `exp/run-sweep` + `stop->phantom` 1R-preserving plumbing so Shortcut-vs-Reality Diff reuses 100% of Wave 3's stateful execution engine.

---

## 4. Converged `O7` Design Blueprint

### 4.1 Proof-Carrying `phase-bar-exposure` & Per-Trade EDN Schema (`sparcero.core.backtest`)

Every closed trade in `step-bar` freezes causal `:entry-atr` (`:prev-atr` at entry bar — never current `:atr`), records integer `:entry-bar-idx` and `:exit-bar-idx`, and routes every bar's price exposure through one pure **`phase-bar-exposure`** function with explicit `running-extrema` input and a named map return (zero implicit inputs, zero positional tuples):

```clojure
;; Signature (zero implicit inputs, named map return):
;;   phase-bar-exposure(phase, bar, running-extrema, exec-px, stop-px, target-px)
;;   running-extrema := {:min-px double, :max-px double}
;;   returns         := {:low-exposed double, :high-exposed double, :exit-bar-ambig? boolean}
;;
;; Phase exposure table:
;;   - Phase 1 (:gap-stop / :target-gap / :eod-stop-open / :signal @ open[t]):
;;       {:low-exposed exec-px, :high-exposed exec-px, :exit-bar-ambig? false} ;; zero post-exit look-ahead
;;   - Phase 2 (:stop @ stop-px):
;;       {:low-exposed stop-px, :high-exposed (max open[t] stop-px),
;;        :exit-bar-ambig? (> high[t] (:max-px running-extrema))}
;;   - Phase 2 (:target @ target-px):
;;       {:low-exposed (min open[t] target-px), :high-exposed target-px,
;;        :exit-bar-ambig? (< low[t] (:min-px running-extrema))}
;;   - Holding / Phase 3 (:eod-flat) / Phase 4 (:same-close):
;;       {:low-exposed low[t], :high-exposed high[t], :exit-bar-ambig? false}
```

*Update rule:* `:mae-t-sec` / `:mae-bar-idx` update on strict `<` (`low-exposed < min-px` for `:long`, symmetric `>` for `:short`); `:mfe-t-sec` / `:mfe-bar-idx` update on strict `>` (`high-exposed > max-px` for `:long`, symmetric `<` for `:short`) for deterministic earliest-extremum timestamps.

**Additive Per-Trade Excursion Fields (`:schema/version 1`, direction-total, coupled optional sub-maps):**
Grouping ATR- and R-normalized fields into atomic optional sub-maps (`:atr-excursion` and `:r-excursion`) eliminates scattered `nil`s and `:atr-valid?` booleans, making half-populated states unrepresentable:

```clojure
{:schema/version  1
 :direction       :long            ;; :long | :short
 :entry-bar-idx   142              ;; exact index into candles vec (O(1) subvec replay & E-Ratio)
 :exit-bar-idx    151
 :entry-px        100.00
 :exec-exit-px    101.40

 ;; Direction-agnostic price-space extrema (always populated)
 :min-px          97.85            ;; lowest exposed price during trade
 :max-px          105.40           ;; highest exposed price during trade
 :mae-pct         2.15             ;; positive adverse magnitude >= 0.0
 :mfe-pct         5.40             ;; positive favorable magnitude >= 0.0

 ;; Chronology & ordering
 :mae-bar-idx     144
 :mfe-bar-idx     149
 :mae-t-sec       1737504000
 :mfe-t-sec       1737936000
 :excursion-order :mae-first       ;; :mae-first | :mfe-first | :same-bar-ambig
 :exit-eff        0.56             ;; favorable-pnl-px / favorable-excursion-px when > 0, else nil

 ;; Coupled ATR-normalized fields: either a complete map or nil (when prev-atr nil or <= 1e-12)
 :atr-excursion
 {:entry-atr    2.15               ;; frozen causal :prev-atr at entry bar (> 1e-12)
  :mae-atr      1.00               ;; >= 0.0
  :mfe-atr      2.51               ;; >= 0.0
  :giveback-atr 1.11}              ;; max(0.0, mfe-atr - gross-pnl-atr)

 ;; Coupled R-normalized fields: either a complete map or nil (when initial-r <= 0)
 :r-excursion
 {:initial-r 4.30
  :mae-r     0.50                  ;; >= 0.0
  :mfe-r     1.26}}                ;; >= 0.0
```

### 4.2 Strictly Associative `excursion-monoid` & Executable Algebraic Laws

- **Free-Monoid Split (`sparcero.core.backtest`):** Exact quantiles (`p50`/`p75`/`p90`) and medians are not associative over fixed numeric summaries. Keep `excursion-monoid` strictly limited to associative operations with a neutral `:empty` identity (sums, counts, `max` over `>= 0.0` magnitudes, and free-monoid sample vectors `:winner-mae-atrs []` / `:exit-effs []` combined via `into`), and compute `:mean-*`, `:lifetime-mfe-mae-ratio`, `:winner-mae-p50/p75/p90`, `:median-exit-eff`, and `:low-n-warning?` / `:critical-n?` solely inside `finalize-excursion-summary` (projecting `nil` for ratios/extrema/quantiles on 0 valid trades).
- **Executable Property Laws (`sparcero.core.backtest-laws-test`):**
  - **Monoid Law (Identity & Associativity):** For arbitrary `excursion-monoid` values `a, b, c`, `(combine empty a) ≈ a`, `(combine a empty) ≈ a`, and `(combine a (combine b c)) ≈ (combine (combine a b) c)` (epsilon `1e-9` on floating sums; exact `=` on integers, `max`, and concatenated sample vectors).
  - **Law 7 (Direction-Total Excursion Sign & Enclosure):** For both `:long` and `:short`, `min-px <= entry-px <= max-px`, `min-px <= exec-exit-px <= max-px`, `mae-pct >= 0.0`, `mfe-pct >= 0.0`; when `:atr-excursion` is non-nil, `mae-atr >= 0.0`, `mfe-atr >= 0.0`, and `(- mae-atr) <= gross-pnl-atr <= mfe-atr`.
  - **Law 8 (Chronology & Ambiguity Equivalence):** `entry-bar-idx <= mae-bar-idx <= exit-bar-idx`, `entry-bar-idx <= mfe-bar-idx <= exit-bar-idx`, and `(= mae-bar-idx mfe-bar-idx) <=> (= :same-bar-ambig excursion-order)`.
  - **Law 9 (Exit-Bar Zero Look-Ahead):** Truncating `candles` at `exit-bar-idx` yields bitwise-identical excursions; mutating `h[exit-bar-idx]`/`l[exit-bar-idx]` leaves Phase-1 (`:gap-stop` / `:signal` @ open) excursions bitwise-identical.
  - **Law 10 (Price-Scale Invariance & Zero-ATR Total Safety):** Scaling all OHLC prices by `k > 0` leaves `:atr-excursion`, `:exit-eff`, and `Entry E-Ratio(h)` invariant; when `prev-atr` is `nil` or `<= 1e-12`, `:atr-excursion` is `nil` (never `0.0`, `NaN`, or a half-populated map).
  - **Law 11 (MAE Stop-Sweep Monotonicity):** Across increasing `k > 0` in `[:atr k]`, `pct-stopped(k)` and `pct-winners-choked(k)` are monotonically non-increasing.
  - **Law 12 (E-Ratio Horizon Monotonicity):** For every valid entry, uncensored cumulative `MFE_h` and `MAE_h` are monotonically non-decreasing in `h`.

### 4.3 Unit-Tagged Post-Hoc Analyzers (`sparcero.core.experiment` + `sparcero-cli`)

All multi-threshold, multi-horizon, and post-exit diagnostics live strictly in **`sparcero.core.experiment`** (keeping `backtest.jank` single-pass & 100% causal), taking explicit unit-tagged inputs (`[:atr k]`) validated at the boundary via applicative `r/validate-all`:

| Pure Function (`experiment.jank`) | Purpose, Unit-Tagged Contract & Anti-Overfitting Guards | CLI Flag (`sparcero-cli backtest`) |
|---|---|---|
| **`mae-stop-sweep`** `[trades k-specs]` | Accepts unit-tagged `k-specs` (`[[:atr 0.5] [:atr 1.0] ...]`, validated `k > 0`). O(`T * \|K\|`) single-pass 4-chart projection (`Total Profit ATR`, `% Stopped`, `% Winners Choked`, `Expectancy ATR`, `Ambiguous Hits`). Flags `k < 0.50` as `:slippage-distorted? true`; computes neighborhood **plateau stability** `[plateau-lo, plateau-hi]` rejecting single-step needle spikes; rejects joint `(stop, target)` optimization (E103 Two-Pass Guard). | `--mae-sweep 0.5,1,1.5,2,2.5,3,4` |
| **`verify-mae-stop-k`** `[spec candles fx-fn stop-spec]` | **"Shortcut-vs-Reality Diff" (`E6`):** Accepts unit-tagged `[:atr k]` (`k > 0`), delegates to `O6`'s `run-sweep` + `stop->phantom` under `:intraday-hl` stop-first, returning exact `{:projected :verified :delta-expectancy-atr :gap-drag-r :reentry-trade-delta}`. | `--verify-stop-k <k>` |
| **`compute-e-ratio`** `[candles trades horizons]` | Validates non-empty positive integer `horizons`. Uncensored forward scan `h ∈ horizons` (sharing `n-bar-edge-ladder`'s horizon grid) emitting `{:h :n :mean-mfe-atr :mean-mae-atr :e-ratio :path-efficiency}` vs. `1.0` baseline + `N < 30` / `N < 15` flags. | `--e-ratio-horizons 1,3,5,10,20` |
| **`annotate-forensic-trades`** `[candles trades opts]` | Post-hoc tags (`:round-tripper?` when `mfe-r >= 1.5` & `pnl <= 0`; `:post-exit-mfe-atr` & `:stopped-then-ran?` scanning `K = 10` bars past `:exit-bar-idx` on `:stop` exits) + **Top-1 / Top-3 / Top-5 Winner Removal** fragility audit (`:fragility-audit`). | `--fragility-audit` (included in `--edn` artifact) |

### 4.4 Pure Plot Projections (`sparcero.core.excursion-views`) & Zero-FFI Studio Translation

Separate all chart geometry from ImPlot C++ FFI: **`sparcero.core.excursion-views`** computes pure EDN plot specifications (`mae-scatter-view`, `mfe-giveback-view`, `mae-sweep-view`, `e-ratio-view`, `trade-replay-view`, Leak Reel filtering, `entry - winner_p90_mae` Normal Heat Envelope segments, linked `[:atr k]` line, and MFE→Exit Giveback bracket coordinates) — 100% unit-testable in host `jank` without ImGui or C++ FFI.

**Zero new C++ FFI in `cljn-cosmo` is required.** `studio.jank` acts strictly as the thin boundary translator feeding those EDN structures into existing [`plot_bridge.hpp`](file:///home/antigravity/cljn-cosmo/cpp/plot_bridge.hpp) calls (adding `ui.plot_named_segments` and `ui.plot_vline` to `:refer-global`), backed by 1-slot caches, slice-diffed `install-plot-watch!` (`excursion-plot-slice`, `replay-plot-slice`), declarative `kit.ui-facade` descriptors, and atom bounds validation (`k > 0`, `pad >= 0`):

| Pure Projection (`excursion_views.jank`) | Thin [`plot_bridge.hpp`](file:///home/antigravity/cljn-cosmo/cpp/plot_bridge.hpp) Boundary Translation (`studio.jank`) |
|---|---|
| **`mae-scatter-view`** | `begin_plot_axes(..., time_x=false)` + 3× `plot_named_scatter` (Winners / Losers / Ambiguous) + `plot_named_line` (`y = 0`) + `plot_vline` (active `:stop`, linked `[:atr k]`, Winner `p90` MAE) |
| **`mfe-giveback-view`** | `begin_plot_axes(..., time_x=false)` + 2× `plot_named_scatter` (Winners / Round-Trippers) + `plot_named_segments` (`y = x` 100% capture diagonal) |
| **`mae-sweep-view`** | `plot_named_line` (Expectancy ATR) + `plot_named_bars` (`% Stopped`) + `plot_vline` (`0.5 ATR` slippage floor, linked `[:atr k]`) + `plot_named_scatter` (verified `E6` actual point overlay) |
| **`e-ratio-view`** | `begin_plot_axes(..., time_x=false)` + `plot_named_bars` (`E(h)`) + `plot_named_line` (`y = 1.0` random baseline) |
| **`trade-replay-view`** | `ohlc_clear/push("bt-replay")` (`subvec` `[entry-pad .. exit+pad]`) + `plot_ohlc_candles` + `plot_named_segments` (Entry, Stop, Target, `entry - winner_p90_mae` Normal Heat Envelope, linked `[:atr k]` line, MFE→Exit Giveback bracket) + `plot_named_scatter` (Entry ▲, Exit ▼, MAE ◆, MFE ★) + `plot_vline` (Entry, Exit, MAE, MFE) |

```text
+---------------------------+---------------------------------------------------------------+
| Sidebar (280px)           | [!] Warnings: 2 gap-stops | 3 Round-Trippers | N=42 (OK)      |
| Range / Strategy / Costs  +---------------------------------------------------------------+
| Risk Core [pill + drawer] | 7x2 Survival KPI Strip (MAR, PF, AvgR, MaxDD, Streak, UW...)  |
|                           +---------------------------------------------------------------+
|                           | ImPlot 1: Equity Curve + Running Peak Watermark               |
|                           +---------------------------------------------------------------+
|                           | Lower View (6 modes — 0px extra vertical chrome):             |
|                           | [Drawdown|Exit Audit|Trade Log|Stop Ablation|Excursion|Replay]|
|                           |                                                               |
|                           | Mode 5 — Excursion & Sweep:                                   |
|                           |  [MAE Scatter|MFE Giveback|Stop Sweep|E-Ratio] k:[1.75] [Ver] |
|                           |  Heat Budget: Win MAE p50=0.62 p90=1.38 ATR vs PortDD -14.1%  |
|                           |  [ ImPlot 2: Active scatter / sweep + Verified diff / E-Ratio]|
|                           |                                                               |
|                           | Mode 6 — Trade Replay (1-click from Trade Log "Inspect"):     |
|                           |  [All|Worst MAE|Round-Trip|Stop->Ran|Ambig] [< Prev | Next >] |
|                           |  Pad:[10] [x] Show k=1.75 ATR + p90 Heat  [Verify Stop]       |
|                           |  Anatomy: #14 Entry 101.2 ATR 2.1 | MAE 0.9 | MFE 2.4 | +0.3R |
|                           |  [ ImPlot 2: Auto-fitted OHLC candles + markers + segments ]  |
+---------------------------+---------------------------------------------------------------+
```

*All controls live as declarative `kit.ui-facade` descriptors in `ui_surfaces.jank` (`facade/selection`, `facade/bounded-numeric`, `facade/benign`, `facade/toggle`) — zero `.ui-facade-allow` exemptions.*

### 4.5 Explicit Deferrals to `O7.5` / Later Waves
- **`E4` (Early-Window Scale-In Matrix):** Unanimously deferred so Wave 4 focuses purely on stop placement, giveback, and forensic candle review before adding pyramiding degrees of freedom.
- **`E8` (`M = 200` Drift-Adjusted Random-Entry E-Ratio Null Band `E_rand95`):** Deferred from automatic 60Hz Studio runs to avoid frame hitches; `N < 30` / `N < 15` sample-size gates ship in Core `O7`, while optional pre-indexed `M = 200` null draws can be added behind a CLI flag / on-demand button in `O7.5`.

---

## 5. Next Step
All five FP architecture refinements (free-monoid quantiles, grouped `:atr-excursion`/`:r-excursion` sub-maps, explicit `phase-bar-exposure` signature, unit-tagged boundary validation, and pure EDN plot projections) are folded directly into the companion **Wave 4 (`O7`) ADR** ([`wave_4_o7_adr.md`](file:///home/antigravity/.gemini/jetski/brain/v1/default/jetski_remote_agents_3p_devbox/f026230e-627d-437d-bf1d-d9b563590da8/wave_4_o7_adr.md)) and **Gherkin acceptance spec** ([`wave_4_o7_gherkin_spec.md`](file:///home/antigravity/.gemini/jetski/brain/v1/default/jetski_remote_agents_3p_devbox/f026230e-627d-437d-bf1d-d9b563590da8/wave_4_o7_gherkin_spec.md)).
