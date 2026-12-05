# headroom

A daily, rates-implied estimate of the UK Chancellor's fiscal headroom against the stability rule: the OBR's official figure, repriced for moves in gilt yields and Bank Rate expectations since the OBR's forecast window.

Live at <https://charlescoverdale.github.io/headroom/>. Built with the [obr](https://cran.r-project.org/package=obr) and [boe](https://cran.r-project.org/package=boe) R packages.

## Run

```bash
Rscript R/build.R      # writes site/data/, site/feed.xml and site/og.png (about 25 seconds)
bun run serve.js       # preview at http://localhost:4330
```

CI (`.github/workflows/daily.yml`) runs the build at 13:00 and 18:00 UTC on weekdays, commits the data and deploys to GitHub Pages. A failed run opens an issue labelled `build-failure`.

## Method

`headroom = official - dGilt x gilt reckoner - dShort x short-rate reckoner`

- **dGilt**: change in the average forward-implied yield on 5, 10 and 30-year gilts issued in each forecast year up to the target year (BoE nominal forward curve).
- **dShort**: change in the average OIS forward rate over the target year (BoE OIS forward curve).
- Both relative to the OBR's fiscal-forecast interest-rate window. Sensitivities come from the OBR debt interest ready reckoner for the target year.

## Backtest

`R/backtest.R` applies the method to every fiscal event from November 2023 to October 2026 (seven events, 24 event-years) against the OBR's own attribution of debt interest changes. Gilts and Bank Rate combined: correlation 0.98, mean absolute error GBP 1.9bn. Market-implied RPI was tested and left out of the headline (correlation 0.27), because the OBR uses its own inflation forecast.

## Files

| Path | What |
|---|---|
| `R/compute.R` | Curve measures and helpers |
| `R/backtest.R` | Multi-event backtest |
| `R/build.R` | Pipeline and configuration |
| `R/outputs.R` | RSS feed and social card |
| `data-raw/obr_inputs.R` | Downloads and parses OBR ready reckoners and attribution tables into CSV |
| `data-raw/vintages.csv` | Each EFO's fiscal-forecast interest-rate window |
| `site/` | The page and its generated data |

## At each fiscal event

1. Add the new vintage to `vintages` in `data-raw/obr_inputs.R`: publication date, fiscal-forecast window (from the EFO foreword: use the fiscal window if it differs from the economy one), first forecast year and the chapter table holding "Central government debt interest: changes since...". Run it locally (obr.uk can refuse CI runners).
2. In `R/build.R`, point `event` at the new vintage, set the target year and the official figure, add the event to `history` and update `next_windows`.
3. Bump `METHOD_VERSION` only if the method changes, and add a changelog entry in `site/index.html`.

## Not covered

Inflation, monthly borrowing outturns, growth and receipts are held at the OBR's forecast.
