# Labs Design Studio Report — Wave 5 (`O8`): Quantitative Validation Suite

Facilitated multi-agent Design Studio across 4 practitioner-grounded personas translating **Podcast Gaps #14–#18** into a cohesive, zero-FFI validation suite for **Plumbline**.

## Participants
1. **Robert Pardo & Tomas Nesnidal Persona (`o8-pardo-nesnidal`)** — Walk-Forward Analysis (BST Ep. 060), rolling regimes (BST Ep. 184), and outlier stress (LYoP E111).
2. **Dr. Howard Bandy & Kevin Davey Persona (`o8-bandy-davey`)** — Seeded Monte Carlo Risk of Ruin, Safe-F / CAR-25, and per-bar state signals (BST Ep. 061).
3. **John Ehlers & Cesar Alvarez Persona (`o8-ehlers-alvarez`)** — 50th-percentile-to-peak plateau ratio and L1=1 neighborhood stability (BST Ep. 003).
4. **Principal Plumbline Architect Persona (`o8-plumbline-architect`)** — Stratified ClojureNative module boundaries, zero-FFI Studio UX, and FP invariants.

## Converged Architecture Decisions
1. **Leak-Free WFA Warmup (`:trade-gate-idx`):** OOS folds prepend `W = max(slow-win, atr-win, 0)` trailing IS bars so `indicator-xf` warms up causally with zero dropped OOS bars and zero pre-OOS trades, flattening mark-to-market at `oos-end`.
2. **Seeded Pure PRNG + Common Random Numbers (`Safe-F`):** Explicit 64-bit SplitMix64 state (no global RNG). Default `:with-replacement` bootstrap (retaining `:without-replacement` as sequence-only diagnostic); binary search `Safe-F` in `[0, 1]` over a single fixed draw matrix so `risk-of-ruin(f)` is strictly monotonic in `f`.
3. **Alvarez/Ehlers Plateau Scoring:** `:median-to-peak-ratio` returns `0.0` when `peak <= 0` (preventing negative-ratio inversion); `:neighbor-stability` averages L1=1 grid neighbors; `:recommended-cell` maximizes `score * neighbor-stability` among non-`:cliff` positive cells so isolated spikes are never recommended.
4. **High-N State Signals, Period Reset Curves & Outlier Stress:** Emit 1:1 per-bar `:position-state` (`:long | :flat`) on `:curves`, group equity into UTC calendar-period reset curves (`:yearly-curves`) + rolling N-trade regime windows, and expose `:return-ex-top-1` / `:return-ex-top-3` / `:return-ex-worst-1` outlier sensitivity on `:kpis`.
5. **Stratified Zero-FFI UI:** New pure `plumbline.core.validation` and `plumbline.core.validation-views` modules; 7th Backtest `Lower View` (`"Validation (O8)"`) with 4 sub-views (`"Walk-Forward"`, `"Monte Carlo"`, `"Plateau Grid"`, `"Regimes & Stress"`), explicit 1-slot trigger caches (`"Run WFA"`, `"Run MC"`, `"Run Plateau"`), and zero `.ui-facade-allow` exemptions.
