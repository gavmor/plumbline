# Wave 6 (`O9`) Labs Design Studio — ORB Primitives & Entry Feature Column Cruncher

**Date:** 2026-12-27  
**Target Gaps Closed:** Podcast Gaps **#10** (`pod/lyop-e74-orb-gap-and-time-of-day-fields`) & **#11** (`pod/lyop-e74-entry-feature-column-library`)  
**Remaining Gaps After Wave 6:** `5` → **`3`** (`[12 13 19]`)  
**Architectural Constraint:** **Zero new C++ FFI** and **zero `.ui-facade-allow` exemptions**.

---

## 1. Grounded Personas & Empirical Sources

1. **Dave Mabe Cruncher Persona** (*Line Your Own Pockets* E46 "Library of Columns", E52, E74, E103 & MabeKit Strategy Cruncher):
   - Standardized entry-bar feature column library + quantile bucket cruncher + 1-click tail pruning compiled straight into declarative `:expr` AST (zero hidden checkboxes) + "Worst Market Indicator" anti-overfitting guardrails.
2. **Michael Nauss & Zarattini / Fetna ORB Persona** (*Line Your Own Pockets* E74 ORB skeleton; Zarattini, Aziz & Barbon 2023/2024 ORB "Stocks in Play"; Mulham Fetna 2026 skeptical 225-cell ORB replication):
   - DST-safe exchange-local session clock, strictly causal Opening Range completion (`nil` until OR closes), non-fabricated Day-0 gaps, intraday slot-adjusted RVOL (`:rvol` / `:cum-rvol` with explicit single-session `:rolling-fallback`), 1-trade-per-session gating, stale overnight pending-`:buy` expiry under `:eod-flat`, and ORB-native structural stops (`[:or-low]`, `[:or-mid]`).
3. **Quant Statistician Persona** (Harvey-Liu-Zhu 2016 multiple-testing; Bailey & López de Prado 2014 DSR; Alvarez/Bandy empirical discipline):
   - Run-grouped remaining-mass adaptive tie-safe quantile bucketing (`O(N log N)`, strict interval separation, zero tie-splitting), composite `:crunch-score` in `[0, 1]` fusing tie-safe Spearman monotonicity (with small-$K$ shrinkage), Welch $t$-stat vs. Abramowitz-Stegun Bonferroni/HLZ $t$-hurdle for $M$ columns, and causal H1→H2 chronological split stability, plus 6 executable algebraic/statistical laws (**Laws #19–#24**).
4. **Plumbline Architect Persona** (Stratified ClojureNative, `kit.ui-facade`, 60fps reactive ImPlot, CLI `--edn` parity):
   - Stratified DAG: `model` → `backtest` → `features` → `feature-views` / `experiment` → `cli` / `ui-surfaces` / `studio`.
   - 8th Backtest `Lower View` **`Column Cruncher (O9)`** + `"orb"` strategy option with conditional ORB params, 1-slot pure cache `o9-cruncher-cache`, slice-diffed `cruncher-plot-slice`, and `:include-column-buckets?` defaulting to `(not sweep?)` so Gap #11 passes out-of-the-box with zero WFA/grid overhead.

---

## 2. Key Tensions Resolved (4-0 Consensus)

| Tension | Resolution |
|---|---|
| **`:minute-of-day` UTC vs. Exchange-Local** | **Exchange-Local `[0..1439]`** using Plumbline's zero-JVM DST rules (`eu-uk-dst?`, `us-dst?`, UTC fallback for unknown MICs), PLUS `:utc-minute-of-day` and `:session-minute` (`minute-of-day - open-local`, negative pre-market). `session-date` uses exchange-local date so US late-day bars never split at `00:00 UTC`. |
| **Opening Range Look-Ahead Risk** | Private `:or-hi-acc` / `:or-lo-acc` accumulate during `session-minute < or-minutes`; `:or-high`, `:or-low`, `:or-range-pct` remain strictly **`nil`** (`:or-complete? false`) until `session-minute + bar-minutes >= or-minutes`. Missing full OR window or coarse bars (`bar-minutes > or-minutes`) never fabricate an OR. |
| **U-Shaped Intraday Volume Curve vs. Single-Session Fixtures** | Streaming **slot-adjusted RVOL** (trailing `rvol-lookback-days` prior sessions at the same `:minute-of-day` slot, strictly causal read-before-write) for both `:rvol` and `:cum-rvol`. On Day 0 / single-session datasets (e.g., 96-bar SAP 5m fixture), explicitly fall back to trailing bar-volume SMA excluding bar $t$, tagging `:rvol-mode :rolling-fallback` + advisory warning. |
| **Entry Feature Causality Under `:next-open`** | Freeze `:pending-features` in `phase-4-signal` on decision bar $d = t-1$ (never reading `h[t]`, `l[t]`, `c[t]`, `v[t]` at fill bar $t$), attach `:features` onto **both** `:buy` (Gap #11) and closing `:sell` (O(T) crunching with zero join). Guarantees synthesized `:expr` rules evaluate against the exact same bar $d$ on full re-run. |
| **Overnight Stale `:buy` Leak Under `:eod-flat`** | Store `:pending-sig-session (:session-date bar)` in `phase-4-signal`; expire stale cross-session `:pending-signal :buy` in `phase-1-open-fill` when `(:eod-flat-active? plan)` is true. |
| **Gap #10 1-Day SAP Fixture vs. Non-Fabricated `:gap-pct`** | Preserve `sample_data.jank`'s 96-bar SAP 5m fixture unchanged (verifying honest `:gap-pct nil` single-session degradation) and close `pod/lyop-e74-orb-gap-and-time-of-day-fields` on a deterministic 2-session intraday gap + OR breakout fixture running the exact unchanged `:expr` AST. |
| **Naive Percentile Slicing vs. Tie-Safe Rule Equivalence** | **Run-Grouped Remaining-Mass Adaptive Partitioning** groups equal feature values into atomic runs so `max(B_b) < min(B_{b+1})` strictly holds, zero trades drop or duplicate, and midpoint cutpoints $\tau_b = \frac{\max(B_b)+\min(B_{b+1})}{2}$ provide an exact 1:1 bijection with synthesized `:expr` predicates. |
| **Raw Best-Bucket PnL Curve-Fitting Trap** | Rank columns by bounded `:crunch-score = M_mono * E_eff * W_split` in `[0, 1]`, penalizing interior spikes, scaling $t$-hurdle for $M$ tested columns (Harvey-Liu-Zhu), and zeroing score on chronological H1→H2 sign flips (`:split-flip?`). |

---

## 3. Canonical Starter Column Library (14 Causal Columns)

Attached as `:features` on every `:buy` and `:sell` trade (all values `nil` or finite `double`; missing values land in explicit `:missing` bucket, never silently dropped):

| # | Keyword | Formula (Causal at Decision Bar $d$) | Warmup / Day-0 Rule |
|---|---|---|---|
| 1 | `:prev-day-close` | Last regular `:c` of strictly prior session | `nil` on Day 0 |
| 2 | `:gap-pct` | `(day-open - prev-day-close) / prev-day-close` (fractional: `0.01` = +1%) | `nil` on Day 0 |
| 3 | `:gap-atr` | `(day-open - prev-day-close) / prev-session-end-atr` | `nil` on Day 0 or `atr <= 1e-12` |
| 4 | `:minute-of-day` | Exchange-local minute `[0..1439]` (UTC fallback if unknown MIC) | Never `nil` |
| 5 | `:session-minute` | `minute-of-day - open-local` (or elapsed mins from first session bar) | Never `nil` |
| 6 | `:or-range-pct` | `(or-high - or-low) / day-open` | `nil` until OR completes |
| 7 | `:or-dist-atr` | `(c - or-high) / atr` | `nil` until OR completes or `atr <= 1e-12` |
| 8 | `:rvol` | `v / mean(prior-sessions-slot-v)` (causal rolling SMA fallback on Day 0) | `nil` on bar 0 or baseline `<= 0` |
| 9 | `:cum-rvol` | `day-cum-v / mean(prior-sessions-slot-cum-v)` | `nil` on Day 0 or cold slot |
| 10 | `:vwap-dist-bps` | `10000.0 * (c - vwap) / vwap` | `nil` if `vwap <= 1e-12` |
| 11 | `:atr-pct` | `atr / c` (fractional volatility) | `nil` if `atr` nil or `c <= 1e-12` |
| 12 | `:bar-range-atr` | `(h - l) / atr` | `nil` if `atr <= 1e-12` |
| 13 | `:day-range-pos` | `(c - day-low) / (day-high - day-low)` in `[0, 1]` | `nil` if `day-high == day-low` |
| 14 | `:trend-slope-atr` | `(ema-fast - ema-slow) / atr` | `nil` if `atr <= 1e-12` |

*(Enriched bars also expose `:or-high`, `:or-low`, `:or-complete?`, `:day-open`, `:rvol-mode`, `:utc-minute-of-day`, and `:atr-14` for `:expr` rules.)*

---

## 4. Open Questions for Review Before Implementation

1. **ORB-Native Structural Stops (`[:or-low]` / `[:or-mid]`):** Should we include `[:or-low]` and `[:or-mid]` in O6's `distance-builders` in Wave 6 (2 lines + validator entry, directly enabling Nauss E74 / Zarattini 1R ORB stops), or keep `:orb` using existing `[:atr k]` / `[:pct p]` stops only? *(Design Studio recommends **including `[:or-low]` / `[:or-mid]`**.)*
2. **One-Click "Apply Filter" in Studio:** Should Wave 6 Studio stop at **instant post-hoc Filter Preview + copyable `:expr` AST** (zero-risk, 100% pure), or also include a **"Verify Re-Run"** button (mirroring Wave 4's `Verify Stop` Shortcut-vs-Reality Diff)? *(Design Studio recommends **instant Filter Preview + `Verify Filter` re-run diff** for complete consistency with Wave 4 `O7`!)*
