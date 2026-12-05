# Refresh OBR inputs used by the backtest and the live estimate.
# Run locally (obr.uk sits behind Cloudflare and can refuse CI runners):
#   Rscript data-raw/obr_inputs.R
# Writes data-raw/reckoners.csv and data-raw/attribution.csv.

library(readxl)
ua <- "obr R package (https://github.com/charlescoverdale/obr)"
dir <- "data-raw/obr"
dir.create(dir, showWarnings = FALSE, recursive = TRUE)

get <- function(slug, file) {
  path <- file.path(dir, file)
  if (!file.exists(path)) {
    httr2::request(paste0("https://obr.uk/download/", slug, "/")) |>
      httr2::req_user_agent(ua) |> httr2::req_perform(path = path)
  }
  path
}

# Vintages, ready reckoner sources and the fiscal-forecast interest-rate window
# (from each EFO foreword; the fiscal forecast sometimes takes a later window
# than the economy forecast, and that is the one that sets debt interest).
vintages <- data.frame(
  vintage = c("March 2023", "November 2023", "March 2024", "October 2024",
              "March 2025", "November 2025", "March 2026", "October 2026"),
  publication = c("2023-03-15", "2023-11-22", "2024-03-06", "2024-10-30",
                  "2025-03-26", "2025-11-26", "2026-03-26", "2026-10-28"),
  window_end = c("2023-02-08", "2023-10-11", "2024-01-23", "2024-09-12",
                 "2025-02-12", "2025-10-21", "2026-01-30", "2026-09-15"),
  window_days = c(5L, 10L, 10L, 10L, 10L, 10L, 10L, 5L),
  first_year = c("2023-24", "2023-24", "2024-25", "2024-25",
                 "2025-26", "2025-26", "2026-27", "2026-27"),
  attribution = c(NA, "4:T4.12", "4:T4.11", "5:T5.13", "5:T5.12", "5:T5.10",
                  "4:T4.8", "5:T5.8"),
  stringsAsFactors = FALSE
)
slug <- function(v) tolower(gsub(" ", "-", v))

# ---- Ready reckoners -------------------------------------------------------

parse_new <- function(path) {
  sh <- excel_sheets(path)
  sh <- sh[vapply(sh, function(s) {
    x <- suppressMessages(read_excel(path, s, col_names = FALSE, n_max = 6))
    any(grepl("ready reckoner", unlist(x), ignore.case = TRUE)) && s != "Contents"
  }, logical(1))]; sh <- sh[length(sh)]
  raw <- as.data.frame(suppressMessages(read_excel(path, sh, col_names = FALSE)))
  lab <- apply(raw, 1, function(r) paste(na.omit(r[!grepl("^[0-9.eE-]+$", r)]), collapse = " "))
  hdr <- which(apply(raw, 1, function(r) sum(grepl("^[0-9]{4}-[0-9]{2}$", r)) >= 3))[1]
  yc <- which(grepl("^[0-9]{4}-[0-9]{2}$", unlist(raw[hdr, ])))
  shocks <- c(gilt = "increase in gilt rates", short = "increase in short rates",
              inflation = "increase in inflation")
  do.call(rbind, lapply(names(shocks), function(s) {
    r <- which(grepl(shocks[[s]], lab, ignore.case = TRUE))[1]
    data.frame(shock = s, year = unlist(raw[hdr, yc]),
               gbp_bn = as.numeric(unlist(raw[r, yc])))
  }))
}

# 2023 format: a shock-year by effect-year matrix in GBP m for a 1pp rise in
# one year only. A sustained 1pp rise is the column sum.
parse_old <- function(path) {
  raw <- as.data.frame(suppressMessages(read_excel(path, "Debt_interest_RR", col_names = FALSE)))
  hdr <- which(apply(raw, 1, function(r) sum(grepl("^[0-9]{4}-[0-9]{2}$", r)) >= 3))[1]
  yc <- which(grepl("^[0-9]{4}-[0-9]{2}$", unlist(raw[hdr, ])))
  yc <- yc[yc > 2]
  blocks <- c(inflation = "RPI inflation", gilt = "Gilt rates", short = "Short rates")
  starts <- vapply(blocks, function(b) which(grepl(b, raw[[1]], fixed = TRUE))[1], integer(1))
  do.call(rbind, lapply(names(blocks), function(s) {
    rows <- starts[[s]] + 0:(length(yc) - 1L)
    m <- sapply(yc, function(j) as.numeric(raw[rows, j]))
    data.frame(shock = s, year = unlist(raw[hdr, yc]), gbp_bn = colSums(m, na.rm = TRUE) / 1000)
  }))
}

rr <- do.call(rbind, lapply(vintages$vintage, function(v) {
  if (grepl("2023", v)) {
    p <- get(sprintf("%s-economic-and-fiscal-outlook-ready-reckoner", slug(v)),
             sprintf("rr_%s.xlsx", slug(v)))
    out <- parse_old(p)
  } else {
    p <- get(sprintf("%s-economic-and-fiscal-outlook-detailed-forecast-tables-debt-interest-ready-reckoner", slug(v)),
             sprintf("rr_%s.xlsx", slug(v)))
    out <- parse_new(p)
  }
  cbind(vintage = v, out)
}))
rr <- rr[!is.na(rr$gbp_bn), ]
write.csv(rr, "data-raw/reckoners.csv", row.names = FALSE)

# ---- Debt interest attribution ("changes since the previous forecast") ----

rows <- c(inflation = "^RPI inflation", short = "^Bank Rate", gilt = "^Gilt rate",
          financing = "^Financing and other")
att <- do.call(rbind, lapply(which(!is.na(vintages$attribution)), function(i) {
  v <- vintages$vintage[i]; ch <- sub(":.*", "", vintages$attribution[i])
  sh <- sub(".*:", "", vintages$attribution[i])
  p <- get(sprintf("%s-economic-and-fiscal-outlook-charts-and-tables-chapter-%s", slug(v), ch),
           sprintf("ch%s_%s.xlsx", ch, slug(v)))
  raw <- as.data.frame(suppressMessages(read_excel(p, sh, col_names = FALSE)))
  lab <- trimws(raw[[2]])
  hdr <- which(apply(raw, 1, function(r) sum(grepl("^[0-9]{4}-[0-9]{2}$", r)) >= 3))[1]
  yc <- which(grepl("^[0-9]{4}-[0-9]{2}$", unlist(raw[hdr, ])))
  do.call(rbind, lapply(names(rows), function(s) {
    r <- which(grepl(rows[[s]], lab))[1]
    data.frame(to = v, from = vintages$vintage[i - 1L], component = s,
               year = unlist(raw[hdr, yc]), gbp_bn = as.numeric(unlist(raw[r, yc])))
  }))
}))
att <- att[!is.na(att$gbp_bn), ]
write.csv(att, "data-raw/attribution.csv", row.names = FALSE)
write.csv(vintages, "data-raw/vintages.csv", row.names = FALSE)
message("Wrote ", nrow(rr), " reckoner rows and ", nrow(att), " attribution rows.")
