# Market-implied fiscal headroom: core functions.
#
# Method (see site/index.html, "Method"):
#   headroom_t = OBR headroom at last fiscal event
#              - dGilt_t  x gilt-rate ready reckoner (target year)
#              - dShort_t x short-rate ready reckoner (target year)
# dGilt  = change in the average forward-implied yield on gilts issued over
#          the forecast years up to the target year (5, 10, 30-year mix),
#          relative to the OBR's fiscal conditioning window.
# dShort = change in the average OIS forward rate over the target fiscal year.

suppressPackageStartupMessages({
  library(boe)
  library(obr)
})

`%||%` <- function(a, b) if (is.null(a)) b else a

# ---- OBR debt interest ready reckoner --------------------------------------
# Reckoners are parsed by data-raw/obr_inputs.R into data-raw/reckoners.csv.
# rr: data frame with columns shock, period, gbp_bn.

reckoner_value <- function(rr, shock, period) {
  v <- rr$gbp_bn[rr$shock == shock & rr$period == period]
  if (length(v) != 1L || is.na(v)) stop("No reckoner value for ", shock, " ", period)
  v
}

# ---- BoE curves ------------------------------------------------------------

# Daily curve from `from` to latest: archive (history) + latest-month zip.
get_curve <- function(curve, measure, from) {
  arc <- as.data.frame(boe_curve(curve, measure, from = from))
  lat <- tryCatch(as.data.frame(boe_curve(curve, measure)),
                  error = function(e) arc[0, ])
  out <- rbind(arc, lat[!lat$date %in% arc$date, ])
  out <- out[!is.na(out$rate_pct), c("date", "maturity_years", "rate_pct")]
  out[order(out$date, out$maturity_years), ]
}

fy_start <- function(fy) as.Date(sprintf("%s-04-01", substr(fy, 1, 4)))
fy_end   <- function(fy) as.Date(sprintf("%d-03-31", as.integer(substr(fy, 1, 4)) + 1L))

# Average of the instantaneous forward curve between calendar times a and b
# (years from obs date t), on a quarterly grid. Points before 0.5y are
# clamped to the shortest published maturity.
fwd_avg <- function(x, a, b, step = 0.25) {
  g <- seq(max(a, 0.5), max(b, 0.75), by = step)
  mean(stats::approx(x$maturity_years, x$rate_pct, xout = g, rule = 2)$y)
}

# Gilt measure on one date: mean forward-implied yield on 5/10/30-year gilts
# issued mid-way through each fiscal year from the forecast's first year to
# the target year.
gilt_measure_one <- function(x, t, issue_years, mats = c(5, 10, 30)) {
  mids <- fy_start(issue_years) + 182
  vals <- outer(seq_along(mids), mats, Vectorize(function(i, m) {
    a <- as.numeric(mids[i] - t) / 365.25
    fwd_avg(x, a, a + m)
  }))
  mean(vals)
}

# Short-rate measure on one date: mean OIS forward over the target fiscal year.
short_measure_one <- function(x, t, target_year) {
  a <- as.numeric(fy_start(target_year) - t) / 365.25
  b <- as.numeric(fy_end(target_year) - t) / 365.25
  fwd_avg(x, a, b, step = 1 / 12)
}

measures_by_date <- function(nom_fwd, ois_fwd, issue_years, target_year) {
  dates <- sort(intersect(unique(nom_fwd$date), unique(ois_fwd$date)))
  data.frame(
    date  = as.Date(dates, origin = "1970-01-01"),
    gilt  = vapply(dates, function(t) gilt_measure_one(
      nom_fwd[nom_fwd$date == t, ], t, issue_years), numeric(1)),
    short = vapply(dates, function(t) short_measure_one(
      ois_fwd[ois_fwd$date == t, ], t, target_year), numeric(1))
  )
}

# Average of the measures over the last k business days up to `end`.
window_avg <- function(m, end, k) {
  w <- utils::tail(m[m$date <= as.Date(end), ], k)
  c(gilt = mean(w$gilt), short = mean(w$short))
}

# Forecast years from the first forecast year up to the target year.
issue_years_for <- function(first_year, target_year) {
  y0 <- as.integer(substr(first_year, 1, 4)); y1 <- as.integer(substr(target_year, 1, 4))
  sprintf("%d-%02d", y0:y1, (y0:y1 + 1L) %% 100L)
}
