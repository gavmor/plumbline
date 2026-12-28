# RFC 2026-12-27: ORB-Native Structural Stops (`[:or-low]` & `[:or-mid]`)

- **Status:** Accepted — Refined (Wave 6 / `O9` Decision #1; Option A aligned with tagged `:opening-range` sum type)
- **Date:** 2026-12-27
- **Related Docs:**
  - [Wave 6 (`O9`) Labs Design Studio](../design-studio-o9.md)
  - [ADR 2026-12-27: Wave 6 (`O9`) — ORB Session Primitives & Entry Feature Column Cruncher](./2026-12-27-wave-6-o9-orb-and-column-cruncher.md)
  - [ADR 2026-12-26: Wave 3 (`O6`) — Backtest Risk Core](./2026-12-26-wave-3-o6-backtest-risk-core.md)
  - [Wave 6 (`O9`) Gherkin Spec](../specs/wave-6-o9.feature)

---

## 1. Problem & Motivation

Wave 3 (`O6`) established Plumbline's tagged `:risk` sum-type contract in [`src/plumbline/core/backtest.jank`](../../src/plumbline/core/backtest.jank#L521-L537), supporting four stop variants:

```clojure
:stop [:none] | [:pct p] | [:atr k] | [:trailing-atr k]
```

In Wave 6 (`O9`), Opening Range Breakout (`:orb`) becomes a first-class strategy alongside `session-context-xf` (`:opening-range [:or/forming | :or/frozen | :or/unavailable]`). Across both podcast evidence and academic ORB literature, **structural Opening Range stops** are the canonical 1R risk definition for ORB:

1. **Michael Nauss (*Line Your Own Pockets* E74, `35:33`):** Defines ORB risk directly from the opening range extremes — break above `:or-high`, place the stop at `:or-low` (1R = `entry - or-low`), and size via 1R risk fraction.
2. **Zarattini & Aziz (2023) / Zarattini, Barbon & Aziz (2024) / Mulham Fetna (2026):** Compare three canonical ORB stop geometries:
   - **Classic ORB (`[:or-low]`):** Stop at the opposite edge of the opening range (`1R = fill_px - or_low`), paired with `[:r-mult k]` targets or `:eod-flat`.
   - **Tight-Risk Midpoint ORB (`[:or-mid]`):** Stop at the midpoint of the opening range (`1R = fill_px - 0.5 * (or_high + or_low)`), cutting initial risk in half on wide opening-range days.
   - **Volatility ORB (`[:atr k]`):** Existing O6 ATR stop (already supported).

---

## 2. Options Considered

### Option A (Selected) — Extend O6 `:stop` & `:phantom` Sum Types with `[:or-low]` and `[:or-mid]`
Add two zero-parameter structural variants to the `:stop` (and `:phantom`) algebraic sum type:
- `[:or-low]` — stop placed at the session's causally frozen `:opening-range` `:low` (`r-unit = fill-px - low`).
- `[:or-mid]` — stop placed at the session's causally frozen midpoint `0.5 * (high + low)` (`r-unit = fill-px - mid`).

Thread an explicit, **read-only causal entry context** `entry-ctx` containing `{:prev-atr ... :opening-range [:or/forming | :or/frozen | :or/unavailable]}` (strictly pre-fill, never bar $t$'s `h`/`l`/`c`/`v`) into `r-dist-fn`.

### Option B — Keep `:orb` on Existing `[:pct p]` / `[:atr k]` / `[:trailing-atr k]` Stops Only
Leave O6's `validate-risk`, `distance-builders`, `ui_surfaces.jank`, and `cli.jank` untouched in Wave 6; defer structural price-level stops to a future wave.

---

## 3. Detailed Technical Design (Option A — Tagged-Variant Alignment)

### 3.1 Sum-Type Contract & Applicative Validation (`plumbline.core.backtest`)

```clojure
;; Canonical :stop sum type:
;;   [:none]
;;   [:pct p]           ; 0 < p < 1
;;   [:atr k]           ; k > 0
;;   [:trailing-atr k]  ; k > 0
;;   [:or-low]          ; 1-element vector — zero numeric parameter
;;   [:or-mid]          ; 1-element vector — zero numeric parameter
```

In [`validate-risk`](../../src/plumbline/core/backtest.jank#L170-L181):
- Accept `(:or-low :or-mid)` iff `(= 1 (count stop))` (rejects accidental payloads like `[:or-low 2.0]`).
- In `valid-phantom-spec?` ([`backtest.jank#L134-L140`](../../src/plumbline/core/backtest.jank#L134-L140)): accept `[:or-low]` and `[:or-mid]` so `ablate-stops` promotes active OR stops directly into `:phantom [:or-low]` / `:phantom [:or-mid]` for identical 1R sizing.
- `risk-dof` counts `[:or-low]` / `[:or-mid]` as `1` DoF; `defines-r-distance?` returns `true`, unlocking `[:target [:r-mult k]]` and `[:sizing [:risk-r ...]]`.

### 3.2 Data-Directed `distance-builders` Matching Tagged `:opening-range`

No boolean `:or-complete?` flag or coupled `nil` fields are needed: `distance-builders` pattern-matches `opening-range` strictly on `:or/frozen`:

```clojure
;; Built in phase-1-open-fill (under :next-open) strictly from bar t-1's frozen state:
{:prev-atr      prev-atr                 ;; bar t-1's Wilder ATR
 :opening-range (:opening-range pending-ctx)} ;; [:or/forming ...] | [:or/frozen ...] | [:or/unavailable ...]

(def ^:private distance-builders
  "Data-directed builders: spec -> (fn [entry-px entry-ctx] -> positive price-distance or nil)."
  {:none         (fn [_] (fn [_ _] nil))
   :pct          (fn [[_ p]]
                   (let [pd (double p)]
                     (fn [entry-px _] (* (double entry-px) pd))))
   :atr          (fn [[_ k]]
                   (let [kd (double k)]
                     (fn [_ {:keys [prev-atr]}]
                       (when (and prev-atr (pos? (double prev-atr)))
                         (* kd (double prev-atr))))))
   :trailing-atr (fn [[_ k]]
                   (let [kd (double k)]
                     (fn [_ {:keys [prev-atr]}]
                       (when (and prev-atr (pos? (double prev-atr)))
                         (* kd (double prev-atr))))))
   :or-low       (fn [_]
                   (fn [entry-px {:keys [opening-range]}]
                     (when (= :or/frozen (first opening-range))
                       (let [d (- (double entry-px) (double (:low (second opening-range))))]
                         (when (> d 1e-12) d)))))
   :or-mid       (fn [_]
                   (fn [entry-px {:keys [opening-range]}]
                     (when (= :or/frozen (first opening-range))
                       (let [{:keys [high low]} (second opening-range)
                             mid (* 0.5 (+ (double high) (double low)))
                             d   (- (double entry-px) mid)]
                         (when (> d 1e-12) d)))))})
```

### 3.3 Safe-by-Construction Guard — Undefined or Breached Structural Stop (`:skipped-invalid-stop`)

Whenever `stop-active?` is `true` and `(r-dist-fn fill-px entry-ctx)` returns `nil` or `<= 0` (incomplete `:or/forming`, `:or/unavailable`, or adverse next-open gap where `fill-px <= stop-px`):
- `open-position` **must never** open a naked unprotected position (even under `[:fixed-pct p]` sizing!).
- Instead, it clears `:pending-signal`, increments `[:risk-audit :skipped-invalid-stop]`, and `build-risk-audit-warnings` emits a monoidal `r/warn :skipped-invalid-stop` notice.

### 3.4 Compatibility with `ablate-stops`, CLI & Zero-FFI Studio

- **`plumbline.core.experiment` (`stop->phantom`):** Maps `[:or-low]` → `[:or-low]` and `[:or-mid]` → `[:or-mid]`.
- **`plumbline.cli`:** Adds `--stop-or low|mid` validated via applicative `r/validate-all` (rejects invalid values and conflicting stop flags like `--stop-or low --stop-atr 2.0` with exit `2`).
- **`plumbline.core.ui-surfaces` (Zero FFI, Zero `.ui-facade-allow`):** Adds `"OR Low"` and `"OR Mid"` to `stop-kind-options`, hides `:bt-risk-stop-val` when selected (zero numeric parameter), keeps `:bt-risk-eval-mode` / `:bt-risk-target-r` / `:bt-risk-sizing-kind` active, and renders `"OR Low (HL)"` / `"OR Mid (EOD)"` in `risk-summary-pill`.

---

## 4. Algebraic & Law Verification

- **Law #1 & #21 (No Look-Ahead):** Mutating entry bar $t$'s `h`/`l`/`c`/`v` (holding `o[t]` fixed) never alters `stop-px`, `r-unit`, or `qty`.
- **Law #2 (Gap-Through-Stop):** Open gap below frozen `or-low` after entry fills at `open[t]` with `:gap-stop` and `realized-r < -1.0`.
- **Law #4, #5 & #24 (Conservation, Notional Cap & Scale Invariance):** Multiplying OHLC prices by $c > 0$ scales `stop-px` and `r-unit` by exact $c$, leaving `realized-r` and `total-return-pct` bit-invariant.
- **Unprotected-Entry Safety:** With `:stop [:or-low]` or `[:or-mid]`, **zero** open trades ever carry `:stop-px nil`.
