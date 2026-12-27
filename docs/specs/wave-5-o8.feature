@O8 @wave5
Feature: Wave 5 (O8) — Quantitative Validation Suite (WFA, Plateau, Monte Carlo Safe-F, Regimes & Outlier Stress)
  As a systematic trader using Plumbline Studio and Plumbline CLI
  I want out-of-sample Walk-Forward validation, parameter-plateau stability, seeded Monte Carlo Risk-of-Ruin / Safe-F, per-bar state signals, and outlier stress testing
  So that I can reject curve-fit strategies and size capital safely before going live

  @gap14 @wfa
  Scenario: Rolling Walk-Forward Analysis produces leak-free OOS curve and WFE
    Given a multi-window candle series and an SMA crossover parameter grid
    When I run Walk-Forward Analysis with is-bars 40 and oos-bars 15
    Then each fold optimizes parameters strictly on its in-sample window
    And out-of-sample folds warm up indicators causally without pre-OOS trades
    And the stitched OOS equity return equals the multiplicative product of fold OOS returns
    And a finite WFE ratio or explicit non-positive-IS warning is emitted

  @gap15 @plateau
  Scenario: Parameter-plateau analysis rejects an isolated cliff spike
    Given a 3x3 parameter grid where one cell is positive and all neighbors are negative
    When I compute parameter-plateau stability
    Then median-to-peak-ratio is 0.0
    And the isolated spike is classified as :cliff with neighbor-stability 0.0
    And recommended-cell is nil

  @gap15 @plateau
  Scenario: Parameter-plateau analysis prefers broad stability over a brittle peak
    Given a 3x3 parameter grid with a broad positive plateau
    When I compute parameter-plateau stability
    Then median-to-peak-ratio is between 0.5 and 1.0
    And recommended-cell selects the highest score * neighbor-stability plateau cell

  @gap16 @monte-carlo
  Scenario: Seeded Monte Carlo is deterministic and computes Safe-F & CAR-25
    Given a closed trade sequence and risk tolerance max-dd 20% with prob-limit 5%
    When I run Monte Carlo twice with seed 42 and 500 trials
    Then both runs return bit-identical dd-median-pct, dd-p95-pct, risk-of-ruin-pct, safe-f, and car-25
    And 0 <= dd-median-pct <= dd-p95-pct <= dd-p99-pct <= 100
    And risk-of-ruin at safe-f is at most 5%

  @gap17 @state-signals @regimes
  Scenario: Backtest emits 1:1 per-bar position-state series and period reset curves
    Given an EMA crossover backtest over 96 bars
    When the backtest completes with curves enabled
    Then curves.position-state has length 96 with :long or :flat states
    And yearly-curves contains rebased period breakdowns starting at 0% return

  @gap18 @outlier-stress
  Scenario: Outlier-removal sensitivity reveals single-trade return dependency
    Given a strategy whose gain comes from a single +40% outlier trade
    When compute-kpis runs
    Then return-ex-top-1 is substantially lower than total-return-pct
    And outlier-sensitivity flags :outlier-dependent? when removing top winners collapses return

  @studio @o8
  Scenario: Studio Validation (O8) lower view runs WFA, Monte Carlo, Plateau, and Regimes without blocking
    Given Plumbline Studio is open on the Backtest tab
    When I select Lower View "Validation (O8)"
    And I trigger "Run WFA", switch to "Monte Carlo" and click "Run MC", switch to "Plateau Grid" and click "Run Plateau", and view "Regimes & Stress"
    Then every sub-view renders cleanly with zero UI facade violations
