germanNumberFormat <- function(x, accuracy = 1, scale = 1, prefix = "", suffix = "") {
  s <- number(
    x,
    accuracy = accuracy,
    scale = scale,
    prefix = prefix,
    suffix = suffix,
    decimal.mark = ",",
    big.mark = "."
  )
  s
}

cartoPositronTiles <- function(map) {
  apiKey <- Sys.getenv("CARTO_API_KEY")
  if (apiKey == "") {
    stop("CARTO_API_KEY environment variable is not set")
  }

  addTiles(
    map = map,
    urlTemplate = paste0(
      "https://{s}.basemaps.cartocdn.com/light_all/{z}/{x}/{y}{r}.png",
      "?key=", apiKey
    ),
    attribution = paste(
      "&copy; <a href=\"https://carto.com/attributions\">CARTO</a>",
      "&copy; <a href=\"https://www.openstreetmap.org/copyright\">OpenStreetMap</a> contributors",
      sep = " | "
    )
  )
}
