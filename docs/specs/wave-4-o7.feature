@wave4 @O7
Feature: Wave 4 (O7) — Excursion Diagnostics, MAE/MFE Stop-Sweep, & Trade-on-Chart Inspector
  As a systematic equity researcher evaluating EU/UK MiFID II and US strategies,
  I want causal per-trade ATR-normalized MAE/MFE with chronology & exit efficiency,
  a single-pass MAE stop-sweep guarded by an E103 two-pass Shortcut-vs-Reality Diff,
  volatility-normalized Entry E-Ratio(h) and post-hoc outlier forensics,
  and a zero-FFI windowed Trade-on-Chart candle inspector in Studio,
  So that I can diagnose stop placement, profit giveback, and outlier fragility
  without curve-fitting, look-ahead bias, or hidden settings.

  Background:
    Given candle series enter sparcero.core.backtest exclusively as validated ":sparcero/candle-series"
    And ":fill-timing" defaults to ":next-open"
    And all pure core rules are single-sourced in kit.scenarios for host jank and sparcero-cli.com
    And all visual overlays are computed as pure EDN structures in sparcero.core.excursion-views before reaching plot_bridge.hpp

  @O7 @gap-2 @excursions
  Rule: Closed trades track causal MAE/MFE with explicit phase exposure, chronology, and atomic optional sub-maps

    Scenario: Literal $10 -> $9 -> $12 -> $11 trade records exact positive MAE, MFE, giveback, exit efficiency, and chronology (closes Gap #2)
      Given a multi-bar USD candle series with known causal prev-atr = 1.0 at bar 1 open and 0 bps costs where:
        | bar | o    | h    | l    | c    |
        | 1   | 10.0 | 10.5 | 9.0  | 9.5  |
        | 2   | 9.5  | 12.0 | 9.5  | 11.5 |
        | 3   | 11.0 | 11.5 | 10.5 | 11.0 |
      And a strategy that enters long on bar 1 open at 10.0 and exits on bar 3 open at 11.0
      When I run the backtest with ":risk {:stop [:pct 0.20] :sizing [:fixed-pct 1.0]}"
      Then the closed trade records ":direction :long", ":entry-bar-idx 1", and ":exit-bar-idx 3"
      And ":min-px" equals 9.0 and ":max-px" equals 12.0
      And ":mae-pct" equals 10.0 and ":mfe-pct" equals 20.0
      And ":mae-bar-idx" equals 1 and ":mfe-bar-idx" equals 2 and ":excursion-order" equals ":mae-first"
      And ":exit-eff" equals 0.5 within 1e-9
      And ":atr-excursion" is a complete map with ":entry-atr 1.0", ":mae-atr 1.0", ":mfe-atr 2.0", and ":giveback-atr 1.0"
      And ":r-excursion" is a complete map with ":initial-r 2.0", ":mae-r 0.5", and ":mfe-r 1.0"

    Scenario: Phase-1 open exit exposes only execution price and never leaks exit-bar high or low
      Given a long trade entered at 100.0 on bar 1 open that triggers a ":gap-stop" or ":signal" exit on bar 3 open at 94.0
      And bar 3 subsequently prints an intrabar low of 80.0 and high of 125.0
      When I run the backtest with 0 bps costs
      Then "phase-bar-exposure" exposes only "{:low-exposed 94.0 :high-exposed 94.0 :exit-bar-ambig? false}" on bar 3
      And ":min-px" is never dragged down to 80.0 and ":max-px" is never inflated to 125.0

    Scenario: Same-bar MAE and MFE extrema are tagged :same-bar-ambig without fabricating intrabar order
      Given a long trade entering at 100.0 on bar 1 open where bar 1 has low 96.0 and high 107.0
      And bar 2 opens at 102.0 and closes the position via ":signal"
      When I run the backtest
      Then ":mae-bar-idx" equals 1 and ":mfe-bar-idx" equals 1
      And ":excursion-order" equals ":same-bar-ambig"
      And ":excursion-summary :ambig-order-count" equals 1

    Scenario: Zero or warmup prev-atr yields nil :atr-excursion rather than half-populated fields or NaN
      Given a candle series whose entry occurs before ATR warmup completes (or where prev-atr <= 1e-12)
      When I run the backtest
      Then the closed trade has ":atr-excursion nil" (never 0.0, NaN, or a partially populated map)
      And ":excursion-summary :skipped-zero-atr" equals 1
      And ":excursion-summary :excursion-valid-n" excludes that trade from ATR averages

    Scenario: Zero-trade backtest produces nil-safe excursion summary with low-N flags
      Given a candle series and a strategy whose buy predicate is always false
      When I run the backtest
      Then ":excursion-summary :excursion-valid-n" equals 0
      And ":mean-mae-atr", ":mean-mfe-atr", ":lifetime-mfe-mae-ratio", ":worst-mae-atr", ":best-mfe-atr", ":winner-mae-p50", ":winner-mae-p90", and ":median-exit-eff" are all nil
      And ":low-n-warning?" is true and ":critical-n?" is true

  @O7 @gap-3 @sweep @e-ratio
  Rule: Single-pass MAE stop-sweep, E103 two-pass reality check, and Entry E-Ratio(h) separate edge from curve-fitting

    Scenario: Single-pass MAE stop-sweep evaluates unit-tagged ATR grid with slippage floor and plateau detection (closes Gap #3)
      Given a baseline backtest with closed trades spanning MAE from 0.2 to 3.5 ATR
      When I run "mae-stop-sweep" with unit-tagged grid "[[:atr 0.25] [:atr 0.5] [:atr 1.0] [:atr 1.5] [:atr 2.0] [:atr 3.0]]"
      Then each row reports ":stop-spec", ":total-profit-atr", ":pct-stopped", ":pct-winners-choked", ":win-rate-pct", ":expectancy-atr", and ":ambiguous-hits"
      And the "[:atr 0.25]" row is explicitly flagged ":slippage-distorted? true" while ">= 0.50 ATR" rows are false
      And ":pct-stopped" and ":pct-winners-choked" are monotonically non-increasing as k increases
      And plateau stability detects the widest stable "[plateau-lo, plateau-hi]" band rather than a single-step needle spike

    Scenario: Verify-Stop Shortcut-vs-Reality Diff overlays stateful run-sweep actuals against single-pass projection (E6)
      Given a baseline hypothesis with phantom 1R sizing and a candidate stop "[:atr 1.5]" from "mae-stop-sweep"
      When I run "verify-mae-stop-k" with "[:atr 1.5]"
      Then it delegates to O6's stateful "run-sweep" under ":intraday-hl" stop-first execution
      And returns both ":projected" (single-pass shortcut) and ":verified" (stateful run) metrics
      And explicitly reports ":delta-expectancy-atr", ":gap-drag-r", and ":reentry-trade-delta"

    Scenario: Uncensored Entry E-Ratio(h) measures pure entry edge across holding horizons distinct from lifetime MFE/MAE
      Given a multi-day EUR candle series and closed trades with valid ":atr-excursion"
      When I run "compute-e-ratio" over horizons "[1 3 5 10 20]"
      Then each horizon h reports ":n", ":mean-mfe-atr", ":mean-mae-atr", ":e-ratio", ":path-efficiency", ":low-n-warning?", and ":critical-n?"
      And per-trade forward cumulative MFE_h and MAE_h are monotonically non-decreasing in h
      And the output remains distinct from ":excursion-summary :lifetime-mfe-mae-ratio"

    Scenario: Applicative boundary validation rejects malformed sweep, verify, and E-Ratio inputs in one pass
      When I invoke experiment boundary validation with invalid unit tag "[:pct 1.5]", non-positive "[:atr -0.5]", empty horizons "[]", and negative pad "-2"
      Then validation returns ":err" accumulating every invalid-parameter error code in one pass without throwing

  @O7 @gap-8 @forensics @views
  Rule: Post-hoc forensic audits and pure EDN plot projections remain decoupled from step-bar and ImPlot FFI

    Scenario: Post-hoc forensic audit tags Round-Trippers, Stopped-Then-Ran trades, and Top-K Winner fragility without mutating step-bar
      Given a completed backtest containing:
        | trade | exit_reason | mfe_r | realized_r | post_exit_10bar_mfe_atr |
        | #1    | :signal     | 2.1   | -0.4       | 0.0                     |
        | #2    | :stop       | 0.3   | -1.0       | 2.2                     |
        | #3    | :signal     | 5.0   | +4.5       | 0.0                     |
      When I run "annotate-forensic-trades" with "{:post-exit-bars 10}"
      Then trade #1 is tagged ":round-tripper? true"
      And trade #2 is tagged ":stopped-then-ran? true" with ":post-exit-mfe-atr" >= 2.2
      And ":fragility-audit" reports expectancy and total-R deltas after removing Top-1, Top-3, and Top-5 winners
      And "backtest/run-backtest" itself never reads bars after ":exit-bar-idx"

    Scenario: Pure excursion-views projects Leak Reel filters and windowed Trade Replay geometry as plain EDN (closes Gap #8)
      Given a candle series and annotated forensic trades with a selected trade at ":entry-bar-idx 20" and ":exit-bar-idx 26"
      When I call "excursion-views/trade-replay-view" with "{:pad 5 :stop-spec [:atr 1.5] :show-k-line? true}"
      Then ":ohlc-bars" contains exactly the 17 candles from index 15 through 31 inclusive
      And ":markers" contains exact ":entry", ":exit", ":mae", and ":mfe" coordinates
      And ":segments" contains horizontal levels for ":entry", ":p90-heat-envelope", ":linked-k-stop", and ":giveback-zone"
      And "excursion-views/filter-leak-reel" filters cleanly across ":all", ":worst-mae", ":round-trippers", ":stopped-then-ran", and ":ambiguous"

  @O7 @cli
  Rule: sparcero-cli exposes full O7 diagnostics with deterministic EDN parity

    Scenario: sparcero-cli backtest runs MAE sweep, stop verification, E-Ratio horizons, and fragility audit end-to-end
      Given the bundled SAP XETR 5m candle fixture
      When I run "sparcero-cli backtest --mae-sweep 0.5,1,1.5,2,3 --verify-stop-k 1.5 --e-ratio-horizons 1,3,5,10 --fragility-audit --edn"
      Then the command exits 0 and prints valid EDN containing ":excursion-summary", ":mae-sweep", ":verified-stop", ":e-ratio", and ":fragility-audit"
      And running the same command twice produces deterministic output

  @O7 @studio @ui-facade
  Rule: Studio Backtest tab integrates Excursion & Sweep and Trade Replay at 1280x800 with zero new C++ FFI

    Scenario: Lower View switches cleanly to Excursion & Sweep and Trade Replay with 1-click Trade Log inspection
      Given Studio is open on the "Backtest" tab at 1280x800 with a completed backtest
      When the user switches "Lower View" to "Excursion & Sweep"
      Then the toolbar displays sub-views "MAE Scatter | MFE Giveback | Stop Sweep | E-Ratio", linked "k ATR" control, "Verify Stop" button, Live Heat Budget strip, and N-sample badge
      When the user clicks "Verify Stop"
      Then Studio executes "verify-mae-stop-k" via a 1-slot cache and displays the Shortcut-vs-Reality Diff
      When the user switches to "Trade Log" and clicks "Inspect" on a closed trade row
      Then "Lower View" automatically switches to "Trade Replay" focused on that trade's windowed OHLC candles
      And the Leak Reel filter pills ("All | Worst MAE | Round-Trippers | Stopped-Then-Ran | Ambiguous"), "[< Prev | Next >]" buttons, linked "k ATR" toggle, and "p90 Heat" envelope render with zero new C++ FFI
      And the repository retains zero ".ui-facade-allow" exemptions

  @O7 @laws
  Rule: Executable monoid and domain laws hold across arbitrary generated series and trades

    Scenario: excursion-monoid satisfies left identity, right identity, and associativity
      Given 100 deterministic generated excursion-monoid triples (a, b, c)
      When I verify identity and associativity laws
      Then "(combine empty a) ≈ a", "(combine a empty) ≈ a", and "(combine a (combine b c)) ≈ (combine (combine a b) c)" hold within 1e-9 for floating sums and exactly for counts, maxima, and sample vectors

    Scenario: Laws #7 through #12 hold across arbitrary valid candle series and O7 configs
      Given deterministic generated valid ":sparcero/candle-series" and ":risk" configurations
      When I evaluate Laws #7 through #12
      Then direction-total price enclosure and positive MAE/MFE bounds hold (Law 7)
      And chronology and ":same-bar-ambig" equivalence hold (Law 8)
      And truncating or mutating post-open exit-bar H/L leaves Phase-1 excursions bitwise-identical (Law 9)
      And positive price scaling leaves ":atr-excursion", ":exit-eff", and "Entry E-Ratio(h)" invariant while zero-ATR yields nil ":atr-excursion" (Law 10)
      And MAE stop-sweep "% stopped" and "% winners choked" are monotonically non-increasing in k (Law 11)
      And uncensored forward MFE_h and MAE_h are monotonically non-decreasing in h (Law 12)
