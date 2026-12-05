# Build the market-implied headroom series and write site/data/.
# Run from the project root: Rscript R/build.R

source("R/compute.R")
options(boe.cache_dir = "cache/boe", obr.cache_dir = "cache/obr")

# ---- Configuration: update at each fiscal event ----------------------------

event <- list(
  vintage      = "October 2026",
  publication  = "2026-10-28",
  first_year   = "2026-27",        # first year the reckoner shock applies
  target_year  = "2029-30",        # stability rule target year
  window_end   = "2026-09-15",     # fiscal forecast interest-rate window
  window_days  = 5L,               # "five working days to 15 September"
  official     = 14.526715         # EFO Table 6.5 current budget surplus, 2029-30;
                                   # fallback if obr.uk is unreachable from CI
)

# Backtest: March 2026 -> October 2026, against OBR EFO Table 5.8.
backtest_cfg <- list(
  from_vintage = "March 2026", from_window_end = "2026-01-22", from_window_days = 10L,
  obr_gilt = 5.0, obr_short = 5.8,   # Table 5.8, 2029-30, GBP bn
  source = "OBR, Economic and fiscal outlook, October 2026, Table 5.8"
)

series_from <- "2026-09-01"

# ---- Data ------------------------------------------------------------------

message("Fetching BoE curves...")
nom <- get_curve("nominal", "forward", from = "2026-01-01")
ois <- get_curve("ois", "forward", from = "2026-01-01")

issue_years <- issue_years_for(event$first_year, event$target_year)
m <- measures_by_date(nom, ois, issue_years, event$target_year)

message("Fetching OBR headroom and ready reckoners...")
official <- tryCatch({
  hr <- as.data.frame(suppressWarnings(obr_headroom(vintage = event$vintage)))
  v <- hr$value[hr$period == event$target_year]
  if (length(v) == 1L && abs(v - event$official) > 0.05)
    warning("obr_headroom() differs from configured official figure: ", v)
  if (length(v) == 1L) v else event$official
}, error = function(e) { message("obr.uk unreachable; using configured figure"); event$official })
rr  <- fetch_reckoner(event$vintage)
k_g <- reckoner_value(rr, "gilt",  event$target_year)
k_s <- reckoner_value(rr, "short", event$target_year)

# ---- Live series -----------------------------------------------------------

ref <- window_avg(m, event$window_end, event$window_days)
s <- m[m$date >= as.Date(series_from), ]
s$d_gilt  <- s$gilt  - ref[["gilt"]]
s$d_short <- s$short - ref[["short"]]
s$gilt_contrib  <- -s$d_gilt  * k_g
s$short_contrib <- -s$d_short * k_s
s$headroom <- official + s$gilt_contrib + s$short_contrib

last <- s[nrow(s), ]
prev <- s[nrow(s) - 1L, ]
latest <- list(
  date           = format(last$date),
  headroom       = last$headroom,
  change_1d      = last$headroom - prev$headroom,
  change_since   = last$headroom - official,
  gilt_contrib   = last$gilt_contrib,
  short_contrib  = last$short_contrib,
  d_gilt_bp      = 100 * last$d_gilt,
  d_short_bp     = 100 * last$d_short,
  wipeout_bp     = 100 * last$headroom / (k_g + k_s),
  gilt_level     = last$gilt,
  short_level    = last$short
)

# ---- Backtest --------------------------------------------------------------

rr_from <- fetch_reckoner(backtest_cfg$from_vintage)
ref_from <- window_avg(m, backtest_cfg$from_window_end, backtest_cfg$from_window_days)
bt_dg <- ref[["gilt"]]  - ref_from[["gilt"]]
bt_ds <- ref[["short"]] - ref_from[["short"]]
bt <- list(
  from = backtest_cfg$from_vintage, to = event$vintage, year = event$target_year,
  d_gilt_bp = 100 * bt_dg, d_short_bp = 100 * bt_ds,
  ours_gilt  = bt_dg * reckoner_value(rr_from, "gilt",  event$target_year),
  ours_short = bt_ds * reckoner_value(rr_from, "short", event$target_year),
  obr_gilt = backtest_cfg$obr_gilt, obr_short = backtest_cfg$obr_short,
  source = backtest_cfg$source
)
bt$ours_total <- bt$ours_gilt + bt$ours_short
bt$obr_total  <- bt$obr_gilt + bt$obr_short

# ---- Write -----------------------------------------------------------------

out <- list(
  generated = format(Sys.time(), "%Y-%m-%dT%H:%M:%SZ", tz = "UTC"),
  event = c(event, list(official_headroom = official,
                        reference = list(gilt = ref[["gilt"]], short = ref[["short"]]))),
  reckoner = list(gilt = k_g, short = k_s,
                  inflation = reckoner_value(rr, "inflation", event$target_year)),
  latest = latest,
  backtest = bt,
  series = lapply(seq_len(nrow(s)), function(i) list(
    date = format(s$date[i]), headroom = round(s$headroom[i], 2),
    gilt = round(s$gilt_contrib[i], 2), short = round(s$short_contrib[i], 2)))
)

dir.create("site/data", showWarnings = FALSE, recursive = TRUE)
jsonlite::write_json(out, "site/data/headroom.json", auto_unbox = TRUE,
                     digits = 6, pretty = TRUE)
utils::write.csv(data.frame(
  date = format(s$date), headroom_gbp_bn = round(s$headroom, 3),
  gilt_contribution_gbp_bn = round(s$gilt_contrib, 3),
  bank_rate_contribution_gbp_bn = round(s$short_contrib, 3),
  gilt_measure_pct = round(s$gilt, 4), ois_measure_pct = round(s$short, 4)),
  "site/data/headroom.csv", row.names = FALSE)

message(sprintf(
  "Latest %s: headroom GBP %.1fbn (official %.1fbn; gilts %+.1f, Bank Rate %+.1f). Backtest: ours %.1f vs OBR %.1f.",
  latest$date, latest$headroom, official, latest$gilt_contrib,
  latest$short_contrib, bt$ours_total, bt$obr_total))
