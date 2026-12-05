# Multi-event backtest: predicted versus OBR-attributed changes in debt
# interest at each fiscal event, by channel and forecast year.

# Average of a per-date measure over the last k curve dates up to `end`.
window_measure <- function(curve, end, k, fun) {
  d <- utils::tail(sort(unique(curve$date[curve$date <= as.Date(end)])), k)
  mean(vapply(d, function(t) fun(curve[curve$date == t, ], as.Date(t, origin = "1970-01-01")),
              numeric(1)))
}

infl_measure_one <- function(x, t, target_year) short_measure_one(x, t, target_year)

run_backtest <- function(curves, vintages, rr, att, min_ahead = 2L) {
  ev <- unique(att[, c("to", "from")])
  out <- list()
  for (i in seq_len(nrow(ev))) {
    vf <- vintages[vintages$vintage == ev$from[i], ]
    vt <- vintages[vintages$vintage == ev$to[i], ]
    y0 <- as.integer(substr(vf$first_year, 1, 4))
    yrs <- unique(att$year[att$to == ev$to[i]])
    yrs <- yrs[as.integer(substr(yrs, 1, 4)) >= y0 + min_ahead]
    for (y in yrs) {
      k <- function(s) {
        v <- rr$gbp_bn[rr$vintage == vf$vintage & rr$shock == s & rr$year == y]
        if (length(v) == 1L) v else NA_real_
      }
      if (is.na(k("gilt"))) next
      iy <- issue_years_for(vf$first_year, y)
      d <- function(curve, fun) {
        window_measure(curve, vt$window_end, vt$window_days, fun) -
          window_measure(curve, vf$window_end, vf$window_days, fun)
      }
      dg <- d(curves$nominal, function(x, t) gilt_measure_one(x, t, iy))
      ds <- d(curves$ois, function(x, t) short_measure_one(x, t, y))
      di <- d(curves$inflation, function(x, t) infl_measure_one(x, t, y))
      a <- function(comp) att$gbp_bn[att$to == ev$to[i] & att$component == comp & att$year == y]
      out[[length(out) + 1L]] <- data.frame(
        from = ev$from[i], to = ev$to[i], year = y,
        ahead = as.integer(substr(y, 1, 4)) - y0,
        d_gilt_bp = 100 * dg, d_short_bp = 100 * ds, d_infl_bp = 100 * di,
        pred_gilt = dg * k("gilt"), pred_short = ds * k("short"), pred_infl = di * k("inflation"),
        obr_gilt = a("gilt"), obr_short = a("short"), obr_infl = a("inflation"))
    }
  }
  do.call(rbind, out)
}
