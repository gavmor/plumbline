# Plumbline

**Plumbline Studio** (`plumbline-studio.com`) and **Plumbline CLI** (`plumbline-cli.com`) — a single-file portable Cosmopolitan APE desktop workbench (native Dear ImGui + ImPlot + imnodes) and headless CLI for EU/UK market research, MiFID II tape forensics, and causal quantitative backtesting.

Built on [`gavmor/cljn-cosmo`](https://github.com/gavmor/cljn-cosmo) (kit `0.6.0`, including `kit.scenarios`, `kit.ui-facade`, `kit.ui-components`, `kit.diag`, `kit.result`, `kit.net`, `kit.time`, and `:ui/test-driver`), with built-in adapters for the four free [Sparcero](https://sparcero.com) market data APIs ([HN #50987780](https://news.ycombinator.com/item?id=50987780)):

- **EU & UK MiFID II Post-Trade** — 38 venues, 15m delayed, 15.5-month intraday candles (`1d`/`5d`/`30d`/`90d`/`all`), virtualized microsecond transaction tapes (`ImGuiListClipper`, `XETA`/`XEMA` segments, `XLON` string-number coercion, institutional block-jump), EOD
- **US Equities (IEX)** — midquotes, intraday candles, daily `.jsonl` OHLCV history since 2016 (with heuristic split-cliff advisory detection)
- **Central-Bank FX Rates** — 46 currencies (ECB / Fed / BoC / IMF since 1971) with EUR triangulation and historical timeseries export
- **ISIN Resolver** — ISO-6166 Luhn-validated ISIN ↔ OpenFIGI ↔ per-MIC tickers and venue currencies, plus non-fatal `:venue-derived` fallback for EU sovereign/corporate bonds & structured products
- **Wave 3 Risk Core (`O6`) & Wave 4 Excursion Forensics (`O7`)** — ATR/trailing stops, 1R risk sizing, overnight gap-concentration audit, Stop Ablation, MAE/MFE Scatter, single-pass MAE Stop-Sweep with E6 stateful `Verify Stop` Two-Pass Guard, E-Ratio horizons, and zero-FFI Trade Replay & Leak Reel
- **Wave 5 Validation Suite (`O8`) & Wave 6 ORB + Column Cruncher (`O9`)** — Rolling/anchored Walk-Forward Analysis (WFA + WFE), Parameter Plateau stability, deterministic Monte Carlo (`safe-f` & ruin), Regime curves, Outlier-Removal sensitivity, DST-safe Opening Range Breakouts (`orb`), structural `OR Low` / `OR Mid` stops with `:skipped-invalid-stop` adverse gap guard, 14-column causal Entry Feature Column Cruncher (Spearman ρ, Welch `t` vs. HLZ hurdle, H1→H2 split stability), AST `:expr` rule synthesis with `±10% IQR` cliff checks, and two-pass stateful `Verify Filter`

Both binaries run out of the box with **no API token** in **OFFLINE SAMPLE** mode, routing sample wire fixtures through the exact same `plumbline.core.api` decoders and `plumbline.core.model` validators as live HTTPS.

---

## Tutorial Videos

Both narrated story tutorials are 100% pure-GUI **Plumbline Studio** walkthroughs (zero CLI) recorded directly from live Dark-theme OpenGL sessions with 2nd-person voiceover. Click either poster to watch or download the HD MP4.

### Episode 1 — *"The Stop That Lied"* (Waves 1–4: Explorer, MiFID II Tape, Risk Core, MAE Sweep & Verify Stop)

[![Watch Episode 1 — The Stop That Lied](docs/videos/01-the-stop-that-lied-poster.png)](docs/videos/01-the-stop-that-lied.mp4)

> **[Watch / Download MP4 (`2:40`, `8.2 MB`, 1280×920 @ 30fps)](docs/videos/01-the-stop-that-lied.mp4)** · **[Direct Raw MP4](https://github.com/gavmor/plumbline/raw/main/docs/videos/01-the-stop-that-lied.mp4)**

<details>
<summary>Episode 1 Story Beats (0:00 – 2:40)</summary>

| Timestamp | Act | What You Do |
| :--- | :--- | :--- |
| `0:00 – 0:08` | **Opening** | *"Every backtest tells a story. Here is how you cross-examine one in Plumbline Studio — before you risk real capital."* |
| `0:08 – 0:40` | **Act I · The Idea** | Verify `SAP SE` (`DE0007164600`) in **Explorer**, read intraday XETRA swings (`185 → 168 EUR`) in **Charts**, and jump to `>= 50k EUR` institutional blocks on the **MiFID II Tape**. |
| `0:40 – 1:20` | **Act II · Risk Discipline** | Run the naive no-stop backtest (`+3.65%` hiding `-1.90%` DD), open **Risk Core** to add a `2.0x ATR` stop + `1% R` sizing (cutting DD 4× to `-0.46%` and surfacing the `12.5%` overnight gap audit), then check **Stop Ablation**. |
| `1:20 – 1:48` | **Act III · The Mirage** | Inspect **MAE Scatter** (`Win MAE p90 = 0.36 ATR` vs `2.0x` stop), then open **Stop Sweep** where the blue shortcut curve promises **`+1.28 ATR`** at a tighter `k = 1.50 ATR`. |
| `1:48 – 2:05` | **Act IV · The Reveal** | Click **`Verify Stop`** — Plumbline's full stateful re-backtest drops reality straight down to **`+0.65 ATR`** (**`-0.63 ATR` mirage**, `ReEntry?=1`). |
| `2:05 – 2:28` | **Act V · The Crime Scene** | Open the forensic **Trade Log**, click **`Inspect #1`**, and walk through **Trade Replay** (`Entry 173.97 → +0.40 ATR → Stop 171.05`, `MAE 2.02 ATR`). |
| `2:28 – 2:40` | **Closing** | *"Test the story before you trade the chart."* |

</details>

### Episode 2 — *"The First Fifteen Minutes"* (Wave 6 / `O9`: Opening Range Breakouts, Structural `OR Low` Stops & Column Cruncher)

[![Watch Episode 2 — The First Fifteen Minutes](docs/videos/02-the-first-fifteen-minutes-poster.png)](docs/videos/02-the-first-fifteen-minutes.mp4)

> **[Watch / Download MP4 (`3:35`, `12 MB`, 1280×920 @ 30fps)](docs/videos/02-the-first-fifteen-minutes.mp4)** · **[Direct Raw MP4](https://github.com/gavmor/plumbline/raw/main/docs/videos/02-the-first-fifteen-minutes.mp4)**

<details>
<summary>Episode 2 Story Beats (0:00 – 3:35)</summary>

| Timestamp | Act | What You Do |
| :--- | :--- | :--- |
| `0:00 – 0:10` | **Opening** | *"Everyone says: just filter out your losing trades. Here's how you build an Opening Range Breakout, and stress-test every entry filter, in Plumbline Studio."* |
| `0:10 – 0:50` | **Act I · Day-0 Honesty & Multi-Day ORB** | Select **`orb`** on single-session `SAP SE` to see bounded `OR Min` / `Min Gap %` / `Min RVOL` controls and the honest `[:prior/none]` warning, then load a 22-session XETRA intraday CSV (`21` raw breakouts, `+2.06%`, `-5.26%` DD). |
| `0:50 – 1:39` | **Act II · Structural `OR Low` Stop & ISO UTC Audit** | Open **Risk Core**, select structural **`OR Low`** + **`Risk % (1R)`** sizing (numeric stop & Phantom ATR inputs vanish; DD drops 6× to `-0.85%`, PF hits `1.73`, and 1 adverse gap-open is safely skipped via `:skipped-invalid-stop`), then inspect causal Day-2+ ISO UTC fills in the **Trade Log**. |
| `1:39 – 2:10` | **Act III · 14-Column Feature Cruncher** | Open **`Column Cruncher (O9)`** to rank all 14 causal entry features by Spearman ρ, Welch `t` vs. HLZ multiple-testing hurdle (`2.91`), and H1→H2 split stability (`:rvol` tops the board stepping from `-1.09R` to `+1.76R`). |
| `2:10 – 3:03` | **Act IV · Shortcut vs. Stateful Reality** | Click **`Exclude Worst`** for the instant **`Before vs After (In-Sample Shortcut)`** (`+278.89 → +459.70 EUR`, `Avg R +0.64R`, `[:gt :rvol 0.49]`, `±10% IQR` cliff check), then click **`Verify Filter`** to desugar `orb` → `:expr` and prove **`Verified Stateful Reality`** (`+463.22 EUR`, `15` trades, `unlocked +0`, `DoF 4`). |
| `3:03 – 3:22` | **Act V · Zero-NaN Honesty** | Return to single-session Day-0 `SAP SE` and select `:gap-pct` — Plumbline reports `0 valid / 2 missing` (`requires >= 2 sessions`) and cleanly disables `Exclude Worst` and `Keep Top` with zero `NaN`s. |
| `3:22 – 3:35` | **Closing** | *"Crunch the features. Verify the filter. Never trade a shortcut."* |

</details>

---

## Screenshots

### 1. Multi-Venue & ISIN Explorer (All Four APIs + Persistent Instrument Bar)
AstraZeneca (`GB0009895292`) across London (`XLON`, `GBX` pence normalized to `GBP` at ingress), CBOE Europe (`BCXE`, `GBX`), Stockholm (`XSTO`, `SEK`), and Xetra (`XETR`, `EUR`) converted to `EUR` via ECB FX, paired with US IEX quotes, ISIN Resolver listings/FIGIs, Central-Bank FX rates, and the persistent `Instrument` / `Presets` / `Base CCY` bar.

![Plumbline Studio — Multi-Venue & ISIN Explorer](docs/screenshots/studio-explorer.png)

### 2. Arbitrary EU Bond & Structured-Product ISIN Lookup (`O4`)
Typing any ISO-6166 ISIN (such as German Bund `DE0001102580`) validates the check digit before dispatching HTTP, auto-selects an active quoting venue (`SINT`), quotes across `SINT`, `TGAT`, and `XDUS` with cross-venue spread in bps, and gracefully falls back to `:venue-derived` with an inline amber notice when the equity Mapper returns `404` (zero red `NET ERROR`).

![Plumbline Studio — Arbitrary EU Bond ISIN Lookup](docs/screenshots/studio-explorer-bund.png)

### 3. Multi-Day Candlesticks, Venue/Currency Selectors & Trade Tape Overlay (`O1`)
AstraZeneca (`GB0009895292`, `XLON 5m`) with interactive `Venue`, `Currency` (`Auto` dominant vs explicit override), `Interval`, and `Range` (`1d`/`5d`/`30d`/`90d`/`all`) selectors, monoidal amber `:dropped-series` banner when minority venue currencies exist, OHLC candlesticks, SMA/session-resetting VWAP overlays, and synced volume bars.

![Plumbline Studio — Intraday Charts & Venue/Currency Selectors](docs/screenshots/studio-charts.png)

### 4. Full-Day Microsecond MiFID II Transaction Tape (`O5`)
SAP SE (`DE0007164600`, `XETR`) microsecond transaction tape with `Venue`, `Segment` (`XETA` lit vs `XEMA` midpoint), `Currency`, and `Min Size` filters, single-pass eager KPI strip (`Prints`, `Volume`, `Turnover`, `Tape VWAP`, `Range`, `Blocks`, `Segments`), amber-highlighted institutional block notionals, virtualized `ImGuiListClipper` scrolling, `Next Block (>= 50k)` jump, and one-click `Export Tape CSV`.

![Plumbline Studio — Microsecond MiFID II Transaction Tape](docs/screenshots/studio-tape.png)

### 5. Backtesting Workbench, Risk Core (`O6`), Excursion Forensics (`O7`), Validation (`O8`) & Column Cruncher (`O9`)
Single-pass backtester defaulting to next-bar open execution (`Fill Timing`: `Next Open` vs `Same Close (Legacy)`), timeframe-aware Sharpe annualization, collapsible **Risk Core** (`Stop: ATR / Trailing ATR / OR Low / OR Mid`, `Sizing: Risk % (1R)`, overnight gap-concentration & `:skipped-invalid-stop` audits), **Stop Ablation**, **Excursion & Sweep** (`MAE Scatter`, analytical `Stop Sweep`, `Verify Stop` Two-Pass Guard, `E-Ratio`), **Trade Replay** & Leak Reel, **Validation (O8)** (`WFA`, `Monte Carlo`, `Plateau`, `Regimes`), **Column Cruncher (O9)** (14-column causal ranking, `Exclude Worst` / `Keep Top` shortcut + `Verify Filter` stateful diff), inline **Local Data (CSV/JSONL)** loader, toggleable 5-stage `imnodes` pipeline graph, and `.edn` export.

![Plumbline Studio — Backtest Workbench & Forensics](docs/screenshots/studio-backtest.png)

### 6. Dark Cockpit Theme (*Ibad Night*)
One-click Light/Dark palette switch synced across Dear ImGui, ImPlot, and imnodes.

![Plumbline Studio — Dark Theme Charts](docs/screenshots/studio-charts-dark.png)

---

## Use Cases

1. **Cross-Venue EU/UK Execution, Bonds & Spread Triage (`O1` / `O4`)**
   European equities and bonds trade fragmented across exchanges, MTFs, and SIs (`XETR`, `XPAR`, `XAMS`, `XLON`, `BCXE`, `SINT`, `TGAT`, `XDUS`) in mixed currencies—and London quotes in pence (`GBX`). `plumbline-cli prices --isins DE0001102580 --base EUR` or **Plumbline Studio**'s **Explorer** normalizes `GBX → GBP` at ingress, triangulates via ECB FX, and compares spreads in bps without 100× sub-unit bugs or equity-only assumptions.

2. **Full-Day Microsecond MiFID II Tape Analysis & Export (`O5`)**
   Inspect lit vs. midpoint segment prints (`XETA` vs. `XEMA`), institutional blocks, and session Tape VWAP interactively in **Plumbline Studio**'s **Tape** tab, or stream full-day 12-column microsecond CSV/JSONL directly into Python/DuckDB/ClickHouse via `plumbline-cli export transactions --isin GB0009895292 --mic XLON --date 2026-12-22 --format csv`.

3. **Zero-Friction CSV/JSONL Data Pipe & BYO Split-Adjusted Backtesting (`O2` / `O3`)**
   Export clean RFC-4180 CSV or JSONL for candles, cross-venue prices, FX rates, historical FX timeseries, or microsecond transactions (`plumbline-cli export <candles|prices|transactions|fx|fx-history>`), and feed split-adjusted local files back into `plumbline-cli backtest --csv/--jsonl` or Studio's **Local Data (CSV/JSONL)** loader.

4. **Risk Core, Stop Ablation & Excursion Forensics (`O6` / `O7`)**
   Cross-examine trading strategies with ATR/trailing stops, 1R position sizing, automatic overnight gap-concentration audits, Stop Ablation, MAE/MFE Stop-Sweeps with stateful `Verify Stop` (Two-Pass Guard), E-Ratio horizons, and Trade Replay directly in **Plumbline Studio** or headlessly via `plumbline-cli backtest --stop-atr 2.0 --risk-r 0.01 --mae-sweep 0.5,1,1.5,2 --verify-stop-k 1.5`.

5. **Out-of-Sample Validation, ORB & Entry Feature Column Cruncher (`O8` / `O9`)**
   Run Walk-Forward Analysis (`--wfa`), Monte Carlo (`--mc-runs 1000`), Parameter Plateau stability, DST-safe Opening Range Breakouts (`--strategy orb --or-minutes 15 --stop-or low`), and 14-column entry feature crunching with stateful filter verification (`--crunch --crunch-col rvol --prune-worst --verify-filter`) in Studio or CLI.

6. **Multi-Currency FX-Hedged vs. Unhedged PnL Attribution**
   Toggling **FX Hedged** in Studio (or `--fx-hedged` in CLI) locks entry FX versus marking proceeds at spot FX, isolating pure equity return from currency drift on EUR-based UK/US portfolios.

7. **Air-Gapped Research via Watchlist Sync & Frozen Snapshots**
   `SPARCERO_API_TOKEN=... plumbline-cli sync --watchlist watchlist.edn --cache-dir data/cache` fetches MiFID II quotes/candles, US IEX midquotes, and FX rates concurrently with conditional `ETag` / `If-None-Match` (`304 Not Modified`) caching and writes a self-contained `latest-snapshot.edn` for offline replay.

8. **Single-Sourced Acceptance Testing (`kit.scenarios` + `kit.ui-facade` + `:ui/test-driver`)**
   Both APEs bundle a 116-scenario `kit.scenarios` catalog (`plumbline-cli scenarios`, covering core transport/market/experiment, 24 practitioner-podcast `pod/` scenarios, 24 `wave1/`, 10 `wave2/`, 6 `wave3/`, 10 `wave4/`, 10 `wave5/`, and 10 `wave6/` scenarios). Studio surfaces are projected as pure `kit.ui-facade` data checked by host-`jank` observation laws and verified end-to-end in CI on a renderless `:ui/test-driver` null backend (`studio-acceptance-linux`).

---

## Quickstart (No API Token Required)

```sh
# 1. Run UI facade gate + 379 host jank unit/law/scenario tests
/path/to/cljn-cosmo/bin/cosmo check-ui-facade . src
jank --module-path src:test:/path/to/cljn-cosmo/src run-main plumbline.test-runner

# 2. Build both fat APE binaries (x86_64 + aarch64) via cljn-cosmo v0.6.0 (no Java/Leiningen)
/path/to/cljn-cosmo/bin/cosmo build .

# 3. CLI commands (offline sample mode)
sh ./target/plumbline-cli.com scenarios
sh ./target/plumbline-cli.com scenarios --filter wave6/
sh ./target/plumbline-cli.com scenarios --gaps
sh ./target/plumbline-cli.com resolve DE0007164600
sh ./target/plumbline-cli.com prices --isins DE0001102580 --base EUR
sh ./target/plumbline-cli.com export candles --isin DE0007164600 --mic XETR --range 30d --format csv
sh ./target/plumbline-cli.com export transactions --isin DE0007164600 --mic XETR --format csv
sh ./target/plumbline-cli.com export fx-history --pair EUR/GBP --start 2025-12-24 --end 2025-12-26 --format csv
sh ./target/plumbline-cli.com backtest --strategy sma --fast 4 --slow 12 --stop-atr 2.0 --risk-pct 1.0 --mae-sweep 0.5,1.0,1.5,2.0
sh ./target/plumbline-cli.com backtest --strategy orb --or-minutes 15 --stop-or low --risk-pct 1.0 --crunch --prune-worst --verify-filter

# 4. Launch Plumbline Studio (optional startup env overrides)
sh ./target/plumbline-studio.com
PLUMBLINE_TAB=tape sh ./target/plumbline-studio.com
PLUMBLINE_TAB=charts PLUMBLINE_THEME=dark PLUMBLINE_INST=ASML sh ./target/plumbline-studio.com
PLUMBLINE_SCREENSAVER=1 sh ./target/plumbline-studio.com

# 5. Live Sparcero API mode (free key from sparcero.com)
SPARCERO_API_TOKEN=your_key sh ./target/plumbline-cli.com sync --watchlist watchlist.edn --cache-dir data/cache
SPARCERO_API_TOKEN=your_key sh ./target/plumbline-studio.com
```

### Studio Startup Environment Overrides
| Variable | Values | Default |
|---|---|---|
| `SPARCERO_API_TOKEN` | Sparcero API key (enables live HTTPS; stays in-memory only) | unset (offline sample) |
| `PLUMBLINE_TAB` | `explorer`, `charts`, `tape`, `backtest` | `explorer` |
| `PLUMBLINE_THEME` | `light`, `dark` | `light` |
| `PLUMBLINE_INST` | Substring match on preset list (e.g., `AZN`, `ASML`, `DE0007164600`) | `DE0007164600 (SAP)` |
| `PLUMBLINE_PIPELINE` | `1` / `true` to show the imnodes pipeline graph on startup | off |
| `PLUMBLINE_SCREENSAVER` | `1` / `true` to launch directly into fullscreen animated chart screensaver | off |
| `PLUMBLINE_DEBUG` / `KIT_DEBUG` | `1` milestones + state notices + UI breadcrumbs; `2` per-frame echo | `0` |
| `KIT_WINDOW_W` / `KIT_WINDOW_H` | Initial window dimensions in pixels | `1280` × `800` |

### Architecture & Research Docs
- [Wave 1 ADR (`O1`–`O4`)](docs/adr/2026-12-23-wave-1-trust-export-and-multi-asset.md) & [Wave 1 Gherkin Spec](docs/specs/wave-1.feature)
- [RFC: Historical FX Timeseries Export (`/cgi/timeseries/`)](docs/adr/2026-12-25-rfc-fx-timeseries-export.md)
- [RFC: `cljn-cosmo` `ImGuiListClipper` C++ FFI](docs/adr/2026-12-25-rfc-imgui-list-clipper-ffi.md)
- [Wave 3 ADR (`O6`: Risk Core & Stop Ablation)](docs/adr/2026-12-26-wave-3-o6-backtest-risk-core.md) & [Wave 3 Gherkin Spec](docs/specs/wave-3-o6.feature)
- [Wave 4 ADR (`O7`: Excursion Diagnostics & Trade Replay)](docs/adr/2026-12-26-wave-4-o7-excursion-diagnostics.md) & [Wave 4 Gherkin Spec](docs/specs/wave-4-o7.feature)
- [Wave 5 ADR (`O8`: Walk-Forward, Monte Carlo & Plateau Validation)](docs/adr/2026-12-27-wave-5-o8-validation-suite.md) & [Wave 5 Gherkin Spec](docs/specs/wave-5-o8.feature)
- [Wave 6 ADR (`O9`: ORB Session Primitives & Column Cruncher)](docs/adr/2026-12-27-wave-6-o9-orb-and-column-cruncher.md), [RFC: ORB Structural Stops](docs/adr/2026-12-27-rfc-orb-structural-stops.md), [RFC: Cruncher `:expr` Synthesis & Verify Filter](docs/adr/2026-12-27-rfc-cruncher-expr-synthesis-and-verify-filter.md), & [Wave 6 Gherkin Spec](docs/specs/wave-6-o9.feature)
- [GOOS Blind Probe & Triage Report (`M1`–`M7`)](docs/wip-probe-report.md)
- [Empirical Audit: Live Sparcero APIs & HN #50987780](docs/empirical-audit-s1-s3.md)
- [Solution Prioritization 2×2 Roadmap](docs/solution-prioritization.md)
- [Podcast Acceptance Mapping](docs/podcast-acceptance.md) & [Podcast Gaps 1–19](docs/podcast-gaps.md)
