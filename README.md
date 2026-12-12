# headroom

**How much room does the UK Chancellor have left under the fiscal rules today, given what has happened in the bond market since the last official forecast?**

The official answer comes from the Office for Budget Responsibility (OBR) only once or twice a year. This project updates it every working day, for one specific thing that moves constantly: interest rates.

Live at <https://charlescoverdale.github.io/headroom/>.

## The idea in one minute

1. **The rule.** The government's "stability rule" says that by 2029-30, day-to-day spending must be paid for by tax and other revenue. Borrowing is allowed only to invest. Interest on the national debt counts as day-to-day spending.
2. **The headroom.** At each Budget the OBR forecasts how far inside that rule the government will be. That margin is the "headroom". In October 2026 the OBR put it at **GBP 14.5bn**. For scale, that is about 1% of annual public spending.
3. **The problem.** The OBR builds its forecast on market interest rates from a short window before the Budget (for October 2026, the five working days to 15 September). The moment that window closes, rates keep moving. Higher rates mean the government pays more to borrow, which eats directly into the headroom. Lower rates add to it.
4. **The fix.** The OBR publishes its own rule of thumb (the "ready reckoner") for how much debt interest changes when rates rise by one percentage point. This project takes today's rates from the Bank of England, measures how far they have moved since the OBR's window, and applies the OBR's own rule of thumb.

**Why it matters.** If headroom is below zero when the OBR next checks the rule, the Chancellor has to raise taxes, cut spending or miss the rule. And it swings a lot: at the last five forecasts the OBR put it at GBP 9.9bn, 9.9bn, 22.0bn, 23.6bn and 14.5bn. A one percentage point rise in all interest rates costs about GBP 15bn a year by 2029-30, which is most of today's buffer.

The result is a rough, transparent answer to the question commentators ask every time gilts sell off: *"is the Chancellor's headroom gone?"*

## A worked example

Using market data for 3 December 2026:

| Step | GBP bn |
|---|---:|
| OBR official headroom, October 2026 | 14.5 |
| Gilt yields have **fallen** about 20 basis points (0.20 percentage points) since the window. OBR rule of thumb: GBP 8.7bn per percentage point. So 0.20 × 8.7 = | +1.8 |
| Expected Bank Rate has **fallen** about 4 basis points. OBR rule of thumb: GBP 6.2bn per percentage point. So 0.04 × 6.2 = | +0.3 |
| **Rates-implied headroom** | **16.6** |

So on that day, cheaper borrowing had given the Chancellor about GBP 2bn of extra room compared with the Budget forecast.

Two more numbers fall out of the same arithmetic:

- **Each basis point costs about GBP 150m.** A 0.01 percentage point rise in all interest rates reduces headroom by roughly GBP 150m in 2029-30.
- **The wipe-out point.** Rates would need to rise about 1.1 percentage points across the board (or about 1.9 points on gilts alone, taking the 10-year yield from 5.2% to about 7.1%) to erase the headroom entirely.

These figures change daily. The live page has the same step-by-step table, calculated from each day's data, under "New to this?".

## Key terms

| Term | Plain meaning |
|---|---|
| **Gilt** | A UK government bond. Its yield is the interest rate the government pays to borrow for that length of time. |
| **Bank Rate** | The Bank of England's policy rate. It matters for the public finances because Treasury bills and the reserves created by quantitative easing pay interest at roughly this rate. |
| **Market-implied path** | What traders expect rates to be in future years, read off Bank of England yield curves (gilts and overnight index swaps). |
| **Basis point (bp)** | One hundredth of a percentage point. A move from 4.50% to 4.75% is 25bp. |
| **Ready reckoner** | A table the OBR publishes with each forecast showing how much borrowing changes if one input moves by a set amount. |
| **Fiscal event** | A Budget or forecast at which the OBR publishes its Economic and Fiscal Outlook (EFO). |
| **Interest-rate window** | The few days before a forecast over which the OBR averages market rates. Everything after it is "news" the official figure does not include. |

## Can it be trusted?

The method was tested on every fiscal event from November 2023 to October 2026 (seven events, 24 forecast years). For each one, it predicted how much the change in rates between two OBR forecasts would move debt interest, and compared that with what the OBR itself later reported.

- **Correlation with the OBR's own figures: 0.98.**
- **Average miss: about GBP 1.9bn.**

The headline carries a ± range based on that track record. It shows how closely rate moves translate into the OBR's numbers, not how uncertain the whole fiscal forecast is.

Market-implied inflation was tested too and left out, because it matched the OBR poorly (correlation 0.27): the OBR uses its own inflation forecast, not market pricing. Inflation is available as a "what if" lever on the page instead.

## What it does not tell you

- **It is not an OBR forecast.** The official figure only changes at fiscal events. Call this the "rates-implied" or "market-implied" headroom, never "the OBR's headroom".
- **It covers interest rates only.** Growth, tax receipts, inflation and monthly borrowing figures are held at the OBR's forecast. These often move headroom by more than rates do. A strong rates figure can be swamped by a weak growth downgrade.
- **The rule of thumb is linear.** It assumes a rate move lasts the whole forecast period. Large or short-lived moves are approximations.
- **The target year matters.** Headroom is measured in 2029-30 only. A different year would give a different figure.

## Reading the live page

- **Headline:** today's rates-implied headroom with its ± range, next to the OBR's official figure.
- **Chart:** the daily series since the last forecast.
- **What has moved it:** the gilt and Bank Rate contributions, as in the worked example.
- **Scenarios:** move gilts, Bank Rate or inflation and see the result.
- **The next forecast:** a range for where rates-implied headroom could be by the next OBR window, based on how much it has moved over similar periods since 2023. Rate moves only.
- **Track record:** the backtest, event by event.

## For journalists and researchers

- Quote it as: *"rates-implied headroom of GBP Xbn (± Ybn), against GBP 14.5bn in the OBR's October 2026 forecast"*, with the date of the market data.
- Each day's figures are archived and never revised: `site/data/archive/YYYY-MM-DD.json`.
- The full series is at [`data/headroom.csv`](https://charlescoverdale.github.io/headroom/data/headroom.csv), the backtest at [`data/backtest.csv`](https://charlescoverdale.github.io/headroom/data/backtest.csv), and there is an [RSS feed](https://charlescoverdale.github.io/headroom/feed.xml) that flags when headroom crosses zero or the OBR figure.
- In R:

```r
d <- jsonlite::fromJSON("https://charlescoverdale.github.io/headroom/data/headroom.json")
d$latest$headroom
```

Independent analysis: not an official statistic, and not affiliated with HM Treasury or the OBR. Sources: OBR Economic and Fiscal Outlook (ready reckoners and chapter tables) and Bank of England yield curves, via the [obr](https://cran.r-project.org/package=obr) and [boe](https://cran.r-project.org/package=boe) R packages.

---

## For maintainers

### Run

```bash
Rscript R/build.R      # writes site/data/, site/feed.xml and site/og.png (about 25 seconds)
bun run serve.js       # preview at http://localhost:4330
```

CI (`.github/workflows/daily.yml`) runs the build at 13:00 and 18:00 UTC on weekdays, commits the data and deploys to GitHub Pages. A failed run opens an issue labelled `build-failure`.

### Method, formally

`headroom = official - dGilt x gilt reckoner - dShort x short-rate reckoner`

- **dGilt**: change in the average forward-implied yield on 5, 10 and 30-year gilts issued in each forecast year up to the target year (BoE nominal forward curve).
- **dShort**: change in the average OIS forward rate over the target year (BoE OIS forward curve).
- Both relative to the OBR's fiscal-forecast interest-rate window. Sensitivities come from the OBR debt interest ready reckoner for the target year.

### Files

| Path | What |
|---|---|
| `R/compute.R` | Curve measures and helpers |
| `R/backtest.R` | Multi-event backtest |
| `R/build.R` | Pipeline and configuration |
| `R/outputs.R` | RSS feed and social card |
| `data-raw/obr_inputs.R` | Downloads and parses OBR ready reckoners and attribution tables into CSV |
| `data-raw/vintages.csv` | Each EFO's fiscal-forecast interest-rate window |
| `site/` | The page and its generated data |

### At each fiscal event

1. Add the new vintage to `vintages` in `data-raw/obr_inputs.R`: publication date, fiscal-forecast window (from the EFO foreword: use the fiscal window if it differs from the economy one), first forecast year and the chapter table holding "Central government debt interest: changes since...". Run it locally (obr.uk can refuse CI runners).
2. In `R/build.R`, point `event` at the new vintage, set the target year and the official figure, add the event to `history` and update `next_windows`.
3. Bump `METHOD_VERSION` only if the method changes, and add a changelog entry in `site/index.html`.
4. Update the official figure and worked example in this README.
