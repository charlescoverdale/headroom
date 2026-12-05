# Secondary outputs: RSS feed and the social-card image.

SITE_URL <- "https://charlescoverdale.github.io/headroom/"

xml_esc <- function(x) {
  x <- gsub("&", "&amp;", x, fixed = TRUE)
  x <- gsub("<", "&lt;", x, fixed = TRUE)
  gsub(">", "&gt;", x, fixed = TRUE)
}

write_feed <- function(out, path, n = 30L) {
  S <- out$series
  idx <- rev(seq_along(S))[seq_len(min(n, length(S)))]
  off <- out$event$official_headroom
  items <- vapply(idx, function(i) {
    d <- S[[i]]
    prev <- if (i > 1L) S[[i - 1L]]$headroom else NA
    flags <- character(0)
    if (!is.na(prev)) {
      if (sign(prev) != sign(d$headroom)) flags <- c(flags, "crossed zero")
      if (sign(prev - off) != sign(d$headroom - off))
        flags <- c(flags, if (d$headroom > off) "rose above the OBR figure" else "fell below the OBR figure")
    }
    title <- sprintf("Rates-implied headroom GBP %.1fbn on %s%s", d$headroom,
                     trimws(format(as.Date(d$date), "%e %B %Y")),
                     if (length(flags)) paste0(" (", paste(flags, collapse = "; "), ")") else "")
    desc <- sprintf(paste0("Against the stability rule in %s. OBR %s figure GBP %.1fbn. ",
                           "Gilt yields %+.1f, Bank Rate expectations %+.1f (GBP bn)."),
                    out$event$target_year, out$event$vintage, off, d$gilt, d$short)
    pub <- format(as.POSIXct(paste(d$date, "18:00:00"), tz = "UTC"), "%a, %d %b %Y %H:%M:%S +0000")
    sprintf(paste0("<item><title>%s</title><link>%s</link><guid isPermaLink=\"false\">headroom-%s</guid>",
                   "<pubDate>%s</pubDate><description>%s</description></item>"),
            xml_esc(title), SITE_URL, d$date, pub, xml_esc(desc))
  }, character(1))
  writeLines(c(
    '<?xml version="1.0" encoding="UTF-8"?>',
    '<rss version="2.0"><channel>',
    "<title>UK fiscal headroom tracker</title>",
    sprintf("<link>%s</link>", SITE_URL),
    "<description>Daily rates-implied estimate of the UK fiscal headroom against the stability rule.</description>",
    "<language>en-gb</language>",
    items, "</channel></rss>"), path)
}

write_og <- function(out, path) {
  navy <- "#0f2a4a"; pale <- "#c9d6e6"
  type <- if (capabilities("cairo")) "cairo" else NULL
  args <- list(filename = path, width = 1200, height = 630, bg = navy)
  if (!is.null(type)) args$type <- type
  do.call(grDevices::png, args)
  on.exit(grDevices::dev.off())
  graphics::par(mar = c(0, 0, 0, 0), family = "sans")
  graphics::plot.new(); graphics::plot.window(c(0, 1200), c(0, 630))
  L <- out$latest
  graphics::text(70, 545, "UK fiscal headroom tracker", adj = 0, col = pale, cex = 2.4)
  graphics::text(70, 440, sprintf("GBP %.1fbn", L$headroom), adj = 0, col = "white", cex = 8, font = 2)
  graphics::text(70, 340, sprintf("Rates-implied headroom, stability rule %s", out$event$target_year),
                 adj = 0, col = pale, cex = 2.1)
  graphics::text(70, 295, sprintf("At market prices on %s. OBR %s figure: GBP %.1fbn.",
                                  trimws(format(as.Date(L$date), "%e %B %Y")), out$event$vintage,
                                  out$event$official_headroom), adj = 0, col = pale, cex = 1.7)
  v <- vapply(out$series, function(d) d$headroom, numeric(1))
  x <- seq(70, 1130, length.out = length(v))
  r <- range(c(v, out$event$official_headroom))
  y <- 60 + (v - r[1]) / diff(r) * 170
  yo <- 60 + (out$event$official_headroom - r[1]) / diff(r) * 170
  graphics::segments(70, yo, 1130, yo, col = "#7b8794", lty = 2, lwd = 2)
  graphics::lines(x, y, col = "white", lwd = 5)
  graphics::points(utils::tail(x, 1), utils::tail(y, 1), pch = 19, col = "white", cex = 2.2)
}
