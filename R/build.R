# Build the rates-implied headroom series and write site/data/.
# Run from the project root: Rscript R/build.R
# OBR inputs (ready reckoners, attribution tables, windows) live in data-raw/
# as CSV and are refreshed locally with data-raw/obr_inputs.R, so CI depends
# only on the Bank of England.

source("R/compute.R")
source("R/backtest.R")
options(boe.cache_dir = "cache/boe", obr.cache_dir = "cache/obr")
METHOD_VERSION <- "1.1"

# ---- Configuration: update at each fiscal event ----------------------------

vin <- read.csv("data-raw/vintages.csv", stringsAsFactors = FALSE)
rr_all <- read.csv("data-raw/reckoners.csv", stringsAsFactors = FALSE)
att <- read.csv("data-raw/attribution.csv", stringsAsFactors = FALSE)

event <- as.list(vin[vin$vintage == "October 2026", ])
event$target_year <- "2029-30"     # stability rule target year
event$official    <- 14.526715     # EFO Table 6.5 current budget surplus, 2029-30;
                                   # fallback if obr.uk is unreachable from CI

# Next fiscal-forecast interest-rate windows. Dates are not announced: these
# are assumptions based on recent practice and are labelled as such.
next_windows <- list(
  list(label = "Spring 2027 forecast", window_end = "2027-01-29",
       note = "Interim forecast. Recent spring windows closed in late January."),
  list(label = "Autumn 2027 forecast", window_end = "2027-09-15",
       note = "The fiscal rules are now assessed only at the autumn forecast.")
)

# Official headroom against the current-budget rule at each fiscal event,
# from the OBR EFOs (target year 2029-30 throughout).
history <- data.frame(
  vintage  = c("October 2024", "March 2025", "November 2025", "March 2026", "October 2026"),
  date     = c("2024-10-30", "2025-03-26", "2025-11-26", "2026-03-26", "2026-10-28"),
  headroom = c(9.9, 9.9, 22.0, 23.56364, NA),
  stringsAsFactors = FALSE
)

series_from <- "2026-09-01"
history_from <- "2023-01-01"

# ---- Data ------------------------------------------------------------------

message("Fetching BoE curves...")
curves <- list(
  nominal   = get_curve("nominal", "forward", from = history_from),
  ois       = get_curve("ois", "forward", from = history_from),
  inflation = get_curve("inflation", "forward", from = history_from)
)
spot <- get_curve("nominal", "spot", from = series_from)

message("Fetching OBR headroom...")
official <- tryCatch({
  hr <- as.data.frame(suppressWarnings(obr_headroom(vintage = event$vintage)))
  v <- hr$value[hr$period == event$target_year]
  if (length(v) == 1L && abs(v - event$official) > 0.05)
    warning("obr_headroom() differs from configured official figure: ", v)
  if (length(v) == 1L) v else event$official
}, error = function(e) { message("obr.uk unreachable; using configured figure"); event$official })
history$headroom[history$vintage == event$vintage] <- official

rr <- rr_all[rr_all$vintage == event$vintage, ]
k <- function(s) reckoner_value(setNames(rr, c("vintage", "shock", "period", "gbp_bn")), s, event$target_year)
k_g <- k("gilt"); k_s <- k("short"); k_i <- k("inflation")

# ---- Measures --------------------------------------------------------------

message("Computing daily measures since ", history_from, "...")
issue_years <- issue_years_for(event$first_year, event$target_year)
m <- measures_by_date(curves$nominal, curves$ois, issue_years, event$target_year)

ref <- window_avg(m, event$window_end, event$window_days)
m$headroom <- official - (m$gilt - ref[["gilt"]]) * k_g - (m$short - ref[["short"]]) * k_s

s <- m[m$date >= as.Date(series_from), ]
s$d_gilt  <- s$gilt  - ref[["gilt"]]
s$d_short <- s$short - ref[["short"]]
s$gilt_contrib  <- -s$d_gilt  * k_g
s$short_contrib <- -s$d_short * k_s

# Spot gilt yields for the comparators and the wipe-out level.
spot_at <- function(d, mat) {
  x <- spot[spot$date == d, ]
  if (!nrow(x)) return(NA_real_)
  stats::approx(x$maturity_years, x$rate_pct, xout = mat, rule = 2)$y
}
s$y10 <- vapply(s$date, spot_at, numeric(1), mat = 10)
s$y30 <- vapply(s$date, spot_at, numeric(1), mat = 30)

# ---- Backtest --------------------------------------------------------------

message("Running backtest...")
bt <- run_backtest(curves, vin, rr_all, att)
bt$pred_rates <- bt$pred_gilt + bt$pred_short
bt$obr_rates  <- bt$obr_gilt + bt$obr_short
fit <- function(p, o) list(n = length(p), corr = cor(p, o), mae = mean(abs(p - o)),
                           rel_err = sum(abs(p - o)) / sum(abs(o)))
bt_stats <- list(
  events = length(unique(bt$to)), points = nrow(bt),
  rates = fit(bt$pred_rates, bt$obr_rates),
  gilt = fit(bt$pred_gilt, bt$obr_gilt),
  short = fit(bt$pred_short, bt$obr_short),
  inflation = fit(bt$pred_infl, bt$obr_infl)
)

# ---- Latest ----------------------------------------------------------------

last <- s[nrow(s), ]
prev <- s[nrow(s) - 1L, ]
adj <- last$headroom - official
band <- max(0.5, bt_stats$rates$rel_err * abs(adj))
wipe_both <- 100 * last$headroom / (k_g + k_s)
wipe_gilt <- 100 * last$headroom / k_g
latest <- list(
  date           = format(last$date),
  headroom       = last$headroom,
  band           = band,
  change_1d      = last$headroom - prev$headroom,
  change_since   = adj,
  gilt_contrib   = last$gilt_contrib,
  short_contrib  = last$short_contrib,
  d_gilt_bp      = 100 * last$d_gilt,
  d_short_bp     = 100 * last$d_short,
  per_bp_gilt    = k_g / 100,
  per_bp_short   = k_s / 100,
  per_bp_both    = (k_g + k_s) / 100,
  wipeout_bp     = wipe_both,
  wipeout_gilt_bp = wipe_gilt,
  y10 = last$y10, y30 = last$y30,
  wipeout_y10    = last$y10 + wipe_gilt / 100,
  gilt_level     = last$gilt,
  short_level    = last$short
)

# ---- Risk: distribution of rate-driven changes to the next windows ---------

# Empirical h-day changes in rates-implied headroom since 2023 (overlapping,
# de-meaned: no drift is assumed). Covers rate moves only.
bdays_between <- function(a, b) {
  d <- seq(as.Date(a) + 1, as.Date(b), by = "day")
  sum(!format(d, "%u") %in% c("6", "7"))
}
hchg <- function(h) {
  x <- m$headroom
  ch <- x[(h + 1):length(x)] - x[1:(length(x) - h)]
  ch - mean(ch)
}
qs <- c(0.05, 0.25, 0.5, 0.75, 0.95)
risk <- lapply(next_windows, function(w) {
  h <- bdays_between(last$date, w$window_end)
  ch <- hchg(min(h, nrow(m) - 50L))
  c(w, list(business_days = h,
            p_below_zero = mean(last$headroom + ch < 0),
            p_below_official = mean(last$headroom + ch < official),
            quantiles = as.list(setNames(last$headroom + stats::quantile(ch, qs, names = FALSE),
                                         c("p05", "p25", "p50", "p75", "p95")))))
})
h1 <- risk[[1]]$business_days
fan_days <- unique(c(seq(5L, h1, by = 5L), h1))
cal <- seq(last$date + 1, as.Date(next_windows[[1]]$window_end), by = "day")
cal <- cal[!format(cal, "%u") %in% c("6", "7")]
fan <- lapply(fan_days, function(h) {
  q <- last$headroom + stats::quantile(hchg(h), qs, names = FALSE)
  list(date = format(cal[min(h, length(cal))]), p05 = q[1], p25 = q[2], p50 = q[3], p75 = q[4], p95 = q[5])
})

# ---- Write -----------------------------------------------------------------

r2 <- function(x, d = 3) round(x, d)
out <- list(
  generated = format(Sys.time(), "%Y-%m-%dT%H:%M:%SZ", tz = "UTC"),
  method_version = METHOD_VERSION,
  event = list(vintage = event$vintage, publication = event$publication,
               first_year = event$first_year, target_year = event$target_year,
               window_end = event$window_end, window_days = event$window_days,
               official_headroom = official,
               reference = list(gilt = ref[["gilt"]], short = ref[["short"]])),
  reckoner = list(gilt = k_g, short = k_s, inflation = k_i),
  latest = latest,
  risk = risk,
  fan = fan,
  history = lapply(seq_len(nrow(history)), function(i) as.list(history[i, ])),
  backtest = list(stats = bt_stats, points = lapply(seq_len(nrow(bt)), function(i) {
    b <- bt[i, ]
    list(from = b$from, to = b$to, year = b$year, ahead = b$ahead,
         d_gilt_bp = r2(b$d_gilt_bp, 1), d_short_bp = r2(b$d_short_bp, 1),
         pred_gilt = r2(b$pred_gilt), pred_short = r2(b$pred_short),
         obr_gilt = r2(b$obr_gilt), obr_short = r2(b$obr_short),
         pred_infl = r2(b$pred_infl), obr_infl = r2(b$obr_infl))
  })),
  series = lapply(seq_len(nrow(s)), function(i) list(
    date = format(s$date[i]), headroom = round(s$headroom[i], 2),
    gilt = round(s$gilt_contrib[i], 2), short = round(s$short_contrib[i], 2),
    y10 = round(s$y10[i], 3), y30 = round(s$y30[i], 3),
    bank_rate = round(s$short[i], 3)))
)

dir.create("site/data/archive", showWarnings = FALSE, recursive = TRUE)
jsonlite::write_json(out, "site/data/headroom.json", auto_unbox = TRUE,
                     digits = 6, pretty = TRUE, na = "null")
jsonlite::write_json(c(list(generated = out$generated, method_version = METHOD_VERSION,
                            vintage = event$vintage, official = official), latest),
                     sprintf("site/data/archive/%s.json", latest$date),
                     auto_unbox = TRUE, digits = 6, pretty = TRUE)
utils::write.csv(data.frame(
  date = format(s$date), headroom_gbp_bn = round(s$headroom, 3),
  gilt_contribution_gbp_bn = round(s$gilt_contrib, 3),
  bank_rate_contribution_gbp_bn = round(s$short_contrib, 3),
  gilt_measure_pct = round(s$gilt, 4), ois_measure_pct = round(s$short, 4),
  gilt_10y_spot_pct = round(s$y10, 4), gilt_30y_spot_pct = round(s$y30, 4)),
  "site/data/headroom.csv", row.names = FALSE)
utils::write.csv(bt, "site/data/backtest.csv", row.names = FALSE)

source("R/outputs.R")
write_feed(out, "site/feed.xml")
write_og(out, "site/og.png")

message(sprintf(paste0(
  "Latest %s: headroom GBP %.1fbn +/- %.1f (official %.1fbn; gilts %+.1f, Bank Rate %+.1f). ",
  "Backtest: %d events, %d points, corr %.2f, MAE %.1f."),
  latest$date, latest$headroom, band, official, latest$gilt_contrib, latest$short_contrib,
  bt_stats$events, bt_stats$points, bt_stats$rates$corr, bt_stats$rates$mae))
