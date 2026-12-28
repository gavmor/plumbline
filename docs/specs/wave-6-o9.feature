@O9 @wave6
Feature: Wave 6 (O9) — ORB Session Primitives & Entry Feature Column Cruncher
  As a systematic day trader using Plumbline Studio and Plumbline CLI
  I want DST-safe Opening Range Breakout session primitives, structural OR stops, and a total anti-overfitting Entry Feature Column Cruncher
  So that I can test ORB strategies causally and prune weak trade regimes via explicit declarative rules

  @gap10 @orb @causality
  Scenario: Opening Range tagged lifecycle prevents premature peeking and freezes causally
    Given a multi-session 5m XETR candle series with a 15-minute opening range
    When bars stream through session-context-xf
    Then bars inside the first 15 minutes carry :opening-range [:or/forming ...] and resolve-bar-field :or-high is nil
    And upon completion of the 15-minute window :opening-range becomes [:or/frozen {:high max-h :low min-l ...}]
    And :opening-range remains bit-identical for the rest of that session and resets cleanly on the next session

  @gap10 @orb @gap
  Scenario: Declarative ORB :expr executes on multi-day gap breakout and stays honest on Day 0
    Given a two-session intraday series where Day 2 gaps up +2.0% above Day 1 close and breaks above :or-high after 09:30 local
    When I run the declarative :expr strategy requiring :gap-pct > 0.01, :minute-of-day >= 570, and :c > :or-high with exit at :minute-of-day >= 955
    Then Day 1 carries :prior-session [:prior/none] with nil :gap-pct and zero Day-1 trades
    And Day 2 carries :prior-session [:prior/available ...] and executes a causal round-trip breakout trade

  @gap10 @orb @rvol
  Scenario: Intraday slot-adjusted RVOL emits tagged :rvol-state and flags single-session fallback
    Given a multi-session intraday series with a 3x opening-bar volume surge on Day 3
    When session-context-xf computes :rvol-state
    Then Day 3 opening bar reports [:rvol/slot-adjusted ...] with :rvol near 3.0
    And Day 1 reports [:rvol/rolling-fallback ...] without peeking at future bars

  @gap10 @orb @structural-stops
  Scenario: ORB structural stops [:or-low] and [:or-mid] size 1R causally and never open naked trades
    Given a multi-session ORB series with :stop [:or-low] and :sizing [:risk-r 0.01 {:max-notional-pct 0.5}]
    When a breakout fills at open[t] above :or-low
    Then stop-px equals the frozen :or-low from bar t-1 and r-unit equals fill-px minus or-low
    And if a signal fires before OR completion or gaps open at or below :or-low the entry is skipped with :skipped-invalid-stop

  @gap10 @orb @eod-flat
  Scenario: Built-in :orb enforces 1 trade per session and cancels stale overnight pending buys
    Given a multi-session series with :strategy :orb, :max-entries-per-day 1, and :eod-flat [:exchange-close :XETR]
    When an entry is stopped out intra-session and a breakout signal re-fires on the same day
    Then no second entry is opened on the same session
    And any signal on the final bar of a session does not leak into an overnight fill at the next session open

  @gap11 @features @causality
  Scenario: Entry :features snapshot is frozen causally at decision bar and conserved across buy and sell
    Given a backtest with :fill-timing :next-open
    When a buy signal fires on bar t-1 and fills at open[t]
    Then mutating bar t high, low, close, and volume does not change (:features buy-trade)
    And the closing sell trade carries bit-identical :features to its opening buy trade

  @gap11 @cruncher @conservation
  Scenario: Tie-safe Column Cruncher preserves partition conservation, totality on degenerate inputs, and ranks monotonic edges above noise
    Given closed trades with entry :features including point-mass ties and missing nil values
    When I run crunch-all-columns with 4 buckets
    Then bucket trade counts sum to valid-count and valid-count + missing-count equals closed trade count
    And adjacent buckets satisfy max(B_b) < min(B_{b+1}) with zero split ties
    And degenerate inputs (N=0, N=1, all-nil, all-tied) return explicit [:crunch/insufficient-buckets ...] without throwing
    And a monotonic high-RVOL edge outranks a chronological H1-to-H2 sign-flipping noise column
    And unified monoidal r/warn notices surface multiple-testing caution, low-N buckets, and split-flip flags

  @gap11 @cruncher @expr-synthesis
  Scenario: Tail prune simplifies stacked bounds, guarantees strategy->expr identity, and verifies stateful reality
    Given a crunched column whose lowest bucket has negative expectancy
    When I run preview-bucket-filter, synthesize-filter-expr, and verify-bucket-filter
    Then preview-bucket-filter returns [:ok ...] reducing count and PnL by the exact excluded bucket
    And simplify-and-clauses tightens redundant bounds and rejects contradictory bounds with [:err :contradictory-filter-bounds]
    And every built-in strategy delegates through strategy->expr producing bit-identical baseline trades (Law #23b)
    And verify-bucket-filter reports the stateful Shortcut-vs-Reality Diff and every verified trade satisfies bt/eval-expr

  @cli @o9
  Scenario: CLI supports ORB, --stop-or, --crunch, --prune-worst, --verify-filter, --edn parity, and exit-2 validation
    When I run plumbline-cli backtest --strategy orb --or-minutes 15 --stop-or low --crunch --crunch-buckets 4 --prune-worst --verify-filter --edn
    Then the output includes :column-buckets, :filter-preview, and :verified-filter with a valid :expr AST
    And invalid or conflicting flags (--or-minutes 0 --stop-or low --stop-atr 2.0 --crunch-buckets 1) exit with code 2 and accumulated stderr diagnostics

  @studio @o9
  Scenario: Studio exposes OR Low/Mid stops, orb strategy, and Column Cruncher (O9) with Verify Filter and zero new C++ FFI
    Given Plumbline Studio is open on the Backtest tab
    When I select Strategy "orb" I see the bounded "OR Min" control
    And when I select Lower View "Column Cruncher (O9)", click "Exclude Worst", and click "Verify Filter"
    Then the ranked columns, bucket bar chart, Before vs After preview, synthesized :expr rule, and Verified Stateful diff render with zero UI facade violations
