# headroom

A daily estimate of the UK Chancellor's fiscal headroom against the stability rule, marked to market: the OBR's official figure, adjusted for moves in gilt yields and Bank Rate expectations since the OBR's forecast window.

Built with the [obr](https://cran.r-project.org/package=obr) and [boe](https://cran.r-project.org/package=boe) R packages.

## Run

```bash
Rscript R/build.R      # writes site/data/headroom.json and headroom.csv
bun run serve.js       # preview at http://localhost:4330
```

## Method

`headroom = official - dGilt x gilt reckoner - dShort x short-rate reckoner`

- **dGilt**: change in the average forward-implied yield on 5, 10 and 30-year gilts issued in each forecast year up to the target year (BoE nominal forward curve).
- **dShort**: change in the average OIS forward rate over the target year (BoE OIS forward curve).
- Both relative to the OBR's fiscal-forecast window. Sensitivities come from the OBR debt interest ready reckoner for the target year.

Backtest (March to October 2026, 2029-30 debt interest): this method gives +GBP 11.3bn against the OBR's +GBP 10.8bn (Table 5.8).

## At each fiscal event

1. Add the new ready reckoner to `data-raw/` (run `fetch_reckoner("<Month YYYY>")` locally; obr.uk may block CI).
2. Update `event` in `R/build.R`: vintage, publication date, first and target years, the fiscal-forecast interest-rate window (from the EFO foreword), and the official figure.
3. Move the old event into the backtest config, with the new EFO's debt interest attribution table.

## Out of scope for the MVP

Inflation (RPI on index-linked gilts), monthly borrowing outturns, growth and receipts are all held at the OBR's forecast.
