utils <- loadModule("R/utils.R")

mastr <- read_delim(
  file = "data/energie/mastrSpeicher.csv",
  delim = ",",
  col_names = TRUE,
  col_types = cols(
    MaStRId = col_integer(),
    MaStRNummer = col_character(),
    status = col_character(),
    registrierungMaStR = col_date(format = "%Y-%m-%d"),
    inbetriebnahme = col_date(format = "%Y-%m-%d"),
    inbetriebnahmeGeplant = col_date(format = "%Y-%m-%d"),
    stilllegung = col_date(format = "%Y-%m-%d"),
    name = col_character(),
    betreiber = col_character(),
    plz = readr::col_factor(),
    ort = col_character(),
    strasse = col_character(),
    hausnummer = col_character(),
    lat = col_double(),
    long = col_double(),
    netzbetreiberPruefung = col_logical(),
    batterietechnologie = readr::col_factor(c("Blei", "Hochtemperatur", "Lithium", "Nickel-Cadmium/-Metallhydrid", "Redox-Flow", "Sonstige")),
    bruttoleistung_kW = col_double(),
    nettonennleistung_kW = col_double(),
    kapazitaet_kWh = col_double(),
    einspeisung = readr::col_factor()
  )
) %>%
  mutate(
    ort = recode_factor(
      ort,
      "Baldham" = "Baldham",
      "Vaterstetten" = "Vaterstetten",
      "Weißenfeld" = "Weißenfeld",
      "Hergolding" = "Hergolding",
      "Parsdorf" = "Parsdorf",
      "Purfing" = "Purfing",
      "Neufarn" = "Neufarn"
    ),
    speicherGroesse = cut(
      kapazitaet_kWh,
      breaks = c(0, 10, 20, 50, Inf),
      labels = c("<10 kWh", "10–20 kWh", "20–50 kWh", "≥50 kWh"),
      include.lowest = TRUE
    ),
    speicherGroesseGranular = cut(
      kapazitaet_kWh,
      breaks = c(0, 5, 10, 15, 20, 25, 50, 100, Inf),
      labels = c(
        "<5 kWh",
        "5–10 kWh",
        "10–15 kWh",
        "15–20 kWh",
        "20–25 kWh",
        "25–50 kWh",
        "50–100 kWh",
        "≥100 kWh"
      ),
      include.lowest = TRUE
    )
  ) %>%
  identity()

inBetrieb <- mastr %>%
  filter(status == "In Betrieb")

inBetriebStats <- inBetrieb %>%
  summarise(
    bruttoleistung_kW = sum(bruttoleistung_kW),
    nettonennleistung_kW = sum(nettonennleistung_kW),
    kapazitaet_kWh = sum(kapazitaet_kWh),
    anlagen = n()
  ) %>%
  identity()

speicherKapazitaetNachJahr <- inBetrieb %>%
  filter(!is.na(inbetriebnahme), !is.na(kapazitaet_kWh)) %>%
  group_by(year = year(inbetriebnahme)) %>%
  summarise(
    kapazitaetP25 = quantile(kapazitaet_kWh, 0.25),
    kapazitaetMedian = median(kapazitaet_kWh),
    kapazitaetP75 = quantile(kapazitaet_kWh, 0.75),
    .groups = "drop"
  ) %>%
  identity()

speicherEntladeleistungNachJahr <- inBetrieb %>%
  filter(!is.na(inbetriebnahme), !is.na(bruttoleistung_kW)) %>%
  group_by(year = year(inbetriebnahme)) %>%
  summarise(
    entladeleistungP25 = quantile(bruttoleistung_kW, 0.25),
    entladeleistungMedian = median(bruttoleistung_kW),
    entladeleistungP75 = quantile(bruttoleistung_kW, 0.75),
    .groups = "drop"
  ) %>%
  identity()

gruppenChoices <- list(
  "Gruppiert nach Batterietechnologie" = "batterietechnologie",
  "Gruppiert nach Ort" = "ort",
  "Gruppiert nach Speichergröße" = "speicherGroesse"
)

installationenNachJahrGrouped <- memoise(function(groupVar) {
  mastr %>%
    filter(
      status != "In Planung",
      !is.na(inbetriebnahme)
    ) %>%
    group_by(year = year(inbetriebnahme), across(all_of(groupVar))) %>%
    summarise(
      bruttoleistung_kW = sum(bruttoleistung_kW),
      kapazitaet_kWh = sum(kapazitaet_kWh),
      anlagen = n(),
      .groups = "drop"
    ) %>%
    identity()
})

anlagenKumulativ <- merge(
  mastr %>%
    filter(!is.na(inbetriebnahme)) %>%
    filter(status != "In Planung") %>%
    group_by(inbetriebnahme) %>%
    summarise(
      kapazitaet_kWh = sum(kapazitaet_kWh),
      bruttoleistung_kW = sum(bruttoleistung_kW),
      anlagen = n(),
      .groups = "drop"
    ) %>%
    transmute(
      datum = inbetriebnahme,
      kapazitaetInbetriebgenommen = cumsum(kapazitaet_kWh),
      leistungInbetriebgenommen = cumsum(bruttoleistung_kW),
      anlagenInbetriebgenommen = cumsum(anlagen)
    ),
  mastr %>%
    filter(!is.na(stilllegung)) %>%
    group_by(stilllegung) %>%
    summarise(
      kapazitaet_kWh = sum(kapazitaet_kWh),
      bruttoleistung_kW = sum(bruttoleistung_kW),
      anlagen = n(),
      .groups = "drop"
    ) %>%
    transmute(
      datum = stilllegung,
      kapazitaetStillgelegt = cumsum(kapazitaet_kWh),
      leistungStillgelegt = cumsum(bruttoleistung_kW),
      anlagenStillgelegt = cumsum(anlagen)
    ),
  by = "datum",
  all = TRUE
) %>%
  add_row(
    datum = parse_date("2014-01-01"),
    kapazitaetInbetriebgenommen = 0,
    leistungInbetriebgenommen = 0,
    anlagenInbetriebgenommen = 0,
    kapazitaetStillgelegt = 0,
    leistungStillgelegt = 0,
    anlagenStillgelegt = 0,
    .before = 0
  ) %>%
  fill(
    kapazitaetInbetriebgenommen,
    leistungInbetriebgenommen,
    anlagenInbetriebgenommen,
    kapazitaetStillgelegt,
    leistungStillgelegt,
    anlagenStillgelegt,
    .direction = "down"
  ) %>%
  transmute(
    datum,
    kapazitaetInBetrieb = kapazitaetInbetriebgenommen - kapazitaetStillgelegt,
    leistungInBetrieb = leistungInbetriebgenommen - leistungStillgelegt,
    anlagenInBetrieb = anlagenInbetriebgenommen - anlagenStillgelegt,
    kapazitaetStillgelegt,
    leistungStillgelegt,
    anlagenStillgelegt
  ) %>%
  identity()

speicherNachTechnologie <- inBetrieb %>%
  group_by(batterietechnologie) %>%
  summarise(
    bruttoleistung_kW = sum(bruttoleistung_kW),
    nettonennleistung_kW = sum(nettonennleistung_kW),
    kapazitaet_kWh = sum(kapazitaet_kWh),
    anlagen = n(),
    .groups = "drop"
  ) %>%
  complete(
    batterietechnologie,
    fill = list(bruttoleistung_kW = 0, nettonennleistung_kW = 0, kapazitaet_kWh = 0, anlagen = 0)
  ) %>%
  identity()

speicherNachOrt <- inBetrieb %>%
  group_by(ort) %>%
  summarise(
    bruttoleistung_kW = sum(bruttoleistung_kW),
    nettonennleistung_kW = sum(nettonennleistung_kW),
    kapazitaet_kWh = sum(kapazitaet_kWh),
    anlagen = n(),
    .groups = "drop"
  ) %>%
  complete(
    ort,
    fill = list(bruttoleistung_kW = 0, nettonennleistung_kW = 0, kapazitaet_kWh = 0, anlagen = 0)
  ) %>%
  identity()

speicherNachGroesse <- inBetrieb %>%
  group_by(speicherGroesseGranular) %>%
  summarise(
    bruttoleistung_kW = sum(bruttoleistung_kW),
    nettonennleistung_kW = sum(nettonennleistung_kW),
    kapazitaet_kWh = sum(kapazitaet_kWh),
    anlagen = n(),
    .groups = "drop"
  ) %>%
  complete(
    speicherGroesseGranular,
    fill = list(bruttoleistung_kW = 0, nettonennleistung_kW = 0, kapazitaet_kWh = 0, anlagen = 0)
  ) %>%
  identity()

plotly_default_config <- function(p, hovermode = "x") {
  p %>%
    config(displayModeBar = FALSE) %>%
    config(locale = "de") %>%
    layout(xaxis = list(fixedrange = TRUE, rangemode = "tozero")) %>%
    layout(yaxis = list(fixedrange = TRUE)) %>%
    layout(hovermode = hovermode) %>%
    layout(dragmode = FALSE) %>%
    layout(legend = list(bgcolor = "#ffffffaa", orientation = "h")) %>%
    identity()
}

plotly_hide_axis_titles <- function(p) {
  p %>%
    layout(xaxis = list(title = list(standoff = 0, font = list(size = 1)))) %>%
    layout(yaxis = list(title = list(standoff = 0, font = list(size = 1)))) %>%
    layout(margin = list(l = 0, pad = 0, b = 30)) %>%
    identity()
}

plotly_axis_spacing <- function(p, col, left = 0, right = 0.02) {
  width <- max(col) - min(col)
  p %>%
    layout(xaxis = list(range = c(min(col) - left * width, max(col) + right * width)))
}

plotlySpeicherNachJahr <- function(data, groupVar, valueVar, suffix, scale = 1000) {
  plot_ly(
    data,
    x = ~year,
    yhoverformat = if (valueVar == "anlagen") ",d" else ",.2f"
  ) %>%
    add_trace(
      y = as.formula(paste0("~", valueVar, " / ", scale)),
      type = "bar",
      color = as.formula(paste0("~", groupVar))
    ) %>%
    layout(
      barmode = "stack",
      yaxis = list(
        exponentformat = "none",
        tickformat = if (valueVar == "anlagen") ",d" else NULL,
        ticksuffix = suffix
      )
    ) %>%
    plotly_axis_spacing(data$year, left = 0.05, right = 0.05) %>%
    plotly_default_config() %>%
    plotly_hide_axis_titles() %>%
    plotly_build() %>%
    identity()
}

renderSpeicherNachVar <- function(data, groupVar, valueVar, barColor = NULL) {
  metric <- switch(
    valueVar,
    anlagen = list(label = "Speicher", scale = 1, accuracy = 1, tickformat = ",d"),
    kapazitaet_kWh = list(label = "kWh", scale = 1, accuracy = 0.1, tickformat = ",.1f"),
    bruttoleistung_kW = list(label = "kW", scale = 1, accuracy = 0.1, tickformat = ",.1f"),
    nettonennleistung_kW = list(label = "kW", scale = 1, accuracy = 0.1, tickformat = ",.1f")
  )
  data <- data %>%
    mutate(
      wert = .data[[valueVar]] / metric$scale,
      beschriftung = if (valueVar == "anlagen") {
        paste0(utils$germanNumberFormat(wert, accuracy = metric$accuracy), " Speicher")
      } else {
        paste0(
          utils$germanNumberFormat(wert, accuracy = metric$accuracy, suffix = paste0(" ", metric$label)),
          "<br>",
          utils$germanNumberFormat(anlagen),
          " Speicher"
        )
      }
    )

  plot_ly(data, y = as.formula(paste0("~", groupVar))) %>%
    add_trace(
      x = ~wert,
      type = "bar",
      color = if (is.null(barColor)) as.formula(paste0("~", groupVar)) else I(barColor),
      text = ~beschriftung,
      textposition = "auto",
      insidetextfont = list(color = "#ffffff"),
      outsidetextfont = list(color = "#333333"),
      hoverinfo = "text"
    ) %>%
    plotly_default_config(hovermode = "closest") %>%
    plotly_hide_axis_titles() %>%
    layout(
      showlegend = FALSE,
      xaxis = list(
        tickformat = metric$tickformat,
        exponentformat = "none",
        ticksuffix = if (valueVar == "anlagen") "" else paste0(" ", metric$label)
      ),
      yaxis = list(autorange = "reversed")
    ) %>%
    plotly_build() %>%
    identity()
}

ui <- memoise(omit_args = "request", function(request, id) {
  request <- NULL

  ns <- NS(id)
  tagList(
    h2("Stromspeicher in der Gemeinde Vaterstetten"),

    fluidRow(
      valueBox(
        utils$germanNumberFormat(inBetriebStats$kapazitaet_kWh, suffix = " MWh", scale = 1/1000, accuracy = 0.1),
        "Installierte Speicherkapazität",
        color = "yellow",
        icon = icon("battery-full"),
        width = 3
      ),
      valueBox(
        utils$germanNumberFormat(inBetriebStats$bruttoleistung_kW, suffix = " MW", scale = 1/1000, accuracy = 0.1),
        "Maximale Entladeleistung",
        color = "yellow",
        icon = icon("bolt"),
        width = 3
      ),
      valueBox(
        utils$germanNumberFormat(inBetriebStats$nettonennleistung_kW, suffix = " MW", scale = 1/1000, accuracy = 0.1),
        "Nettonennleistung",
        color = "yellow",
        icon = icon("bolt"),
        width = 3
      ),
      valueBox(
        utils$germanNumberFormat(inBetriebStats$anlagen),
        "Stromspeicher in Betrieb",
        color = "yellow",
        icon = icon("battery-half"),
        width = 3
      )
    ),

    p(
      class = "text-muted",
      "Die Entladeleistung beschreibt, wie viel Leistung der Speicher im Dauerbetrieb abgeben kann. Die Nettonennleistung berücksichtigt zusätzlich die Wechselrichterleistung und entspricht dem kleineren Wert aus Wechselrichter- und Entladeleistung. Für die maximale Leistung der gesamten Anlage ist sie deshalb meist aussagekräftiger. Beide Angaben sind Nennwerte und beschreiben nicht die tatsächliche Abgabe zu einem bestimmten Zeitpunkt."
    ),

    fluidRow(
      box(
        title = "Datenhinweis",
        status = "warning",
        solidHeader = TRUE,
        width = 12,
        p(HTML("Diese Zahlen stammen aus dem <a href=\"https://www.marktstammdatenregister.de\">Marktstammdatenregister</a> (MaStR). Die MaStR-Angaben können verspätet oder fehlerhaft sein. Offensichtlich falsche Werte wurden bereits herausgefiltert.")),
      )
    ),

    fluidRow(
      box(
        title = "Installierte Speicherkapazität",
        width = 4,
        plot_ly(
          anlagenKumulativ,
          x = ~datum,
          line = list(shape = "hv"),
          yhoverformat = ",.2f",
          height = 350
        ) %>%
          add_trace(y = ~kapazitaetStillgelegt / 1000, type = "scatter", mode = "lines", fill = "tozeroy", color = I("#ff0000"), name = "Stillgelegt") %>%
          add_trace(y = ~kapazitaetInBetrieb / 1000, type = "scatter", mode = "lines", fill = "tonexty", color = I("#0570b0"), name = "In Betrieb") %>%
          layout(yaxis = list(exponentformat = "none", ticksuffix = " MWh")) %>%
          plotly_axis_spacing(anlagenKumulativ$datum) %>%
          plotly_default_config() %>%
          plotly_hide_axis_titles() %>%
          plotly_build() %>%
          identity(),
        p(HTML(paste0(
          "Zum Vergleich: Ein übliches E-Auto hat einen Akku mit 70 kWh Kapazität. Mit ",
          utils$germanNumberFormat(round(inBetriebStats$kapazitaet_kWh / 1000), suffix = " MWh"),
          " Speicherkapazität könnte man also etwa ",
          utils$germanNumberFormat(round(inBetriebStats$kapazitaet_kWh / 1000) * 1000 / 70),
          " solcher E-Autos voll aufladen."
        ))),
        p(HTML(paste0(
          "Ein übliches Einfamilienhaus hat einen Stromverbrauch von etwa 10 kWh pro Tag. Mit ",
          utils$germanNumberFormat(round(inBetriebStats$kapazitaet_kWh / 1000), suffix = " MWh"),
          " Speicherkapazität könnte man also etwa ",
          utils$germanNumberFormat(round(inBetriebStats$kapazitaet_kWh / 1000) * 1000 / 10),
          " Einfamilienhäuser einen Tag lang mit Strom versorgen."
        )))
      ),
      box(
        title = "Installierte Entladeleistung",
        width = 4,
        plot_ly(
          anlagenKumulativ,
          x = ~datum,
          line = list(shape = "hv"),
          yhoverformat = ",.2f",
          height = 350
        ) %>%
          add_trace(y = ~leistungStillgelegt / 1000, type = "scatter", mode = "lines", fill = "tozeroy", color = I("#ff0000"), name = "Stillgelegt") %>%
          add_trace(y = ~leistungInBetrieb / 1000, type = "scatter", mode = "lines", fill = "tonexty", color = I("#0570b0"), name = "In Betrieb") %>%
          layout(yaxis = list(exponentformat = "none", ticksuffix = " MW")) %>%
          plotly_axis_spacing(anlagenKumulativ$datum) %>%
          plotly_default_config() %>%
          plotly_hide_axis_titles() %>%
          plotly_build() %>%
          identity()
      ),
      box(
        title = "Installierte Batteriespeicher (Anzahl)",
        width = 4,
        plot_ly(
          anlagenKumulativ,
          x = ~datum,
          line = list(shape = "hv"),
          height = 350
        ) %>%
          add_trace(y = ~anlagenStillgelegt, type = "scatter", mode = "lines", fill = "tozeroy", color = I("#ff0000"), name = "Stillgelegt") %>%
          add_trace(y = ~anlagenInBetrieb, type = "scatter", mode = "lines", fill = "tonexty", color = I("#0570b0"), name = "In Betrieb") %>%
          layout(yaxis = list(tickformat = ",d")) %>%
          plotly_axis_spacing(anlagenKumulativ$datum) %>%
          plotly_default_config() %>%
          plotly_hide_axis_titles() %>%
          plotly_build() %>%
          identity()
      )
    ),

    fluidRow(
      box(
        title = "Jährlich in Betrieb genommene Speicherkapazität",
        width = 4,
        selectInput(
          ns("speicherKapazitaetGroupVar"),
          label = NULL,
          choices = gruppenChoices
        ),
        plotlyOutput(ns("speicherKapazitaetNachJahrPlotly"), height = 350)
      ),
      box(
        title = "Jährlich in Betrieb genommene Entladeleistung",
        width = 4,
        selectInput(
          ns("speicherLeistungGroupVar"),
          label = NULL,
          choices = gruppenChoices
        ),
        plotlyOutput(ns("speicherLeistungNachJahrPlotly"), height = 350)
      ),
      box(
        title = "Jährlich in Betrieb genommene Batteriespeicher (Anzahl)",
        width = 4,
        selectInput(
          ns("speicherAnzahlGroupVar"),
          label = NULL,
          choices = gruppenChoices
        ),
        plotlyOutput(ns("speicherAnzahlNachJahrPlotly"), height = 350)
      )
    ),

    fluidRow(
      box(
        title = "Speicher nach Batterietechnologie",
        width = 4,
        selectInput(
          ns("speicherNachTechnologieVar"),
          label = NULL,
          choices = list(
            "Anzahl Speicher" = "anlagen",
            "Speicherkapazität" = "kapazitaet_kWh",
            "Entladeleistung" = "bruttoleistung_kW",
            "Nettonennleistung" = "nettonennleistung_kW"
          ),
          selected = "kapazitaet_kWh"
        ),
        plotlyOutput(ns("speicherNachTechnologiePlotly"), height = 350)
      ),
      box(
        title = "Speicher nach Ort",
        width = 4,
        selectInput(
          ns("speicherNachOrtVar"),
          label = NULL,
          choices = list(
            "Anzahl Speicher" = "anlagen",
            "Speicherkapazität" = "kapazitaet_kWh",
            "Entladeleistung" = "bruttoleistung_kW",
            "Nettonennleistung" = "nettonennleistung_kW"
          ),
          selected = "kapazitaet_kWh"
        ),
        plotlyOutput(ns("speicherNachOrtPlotly"), height = 350)
      ),
      box(
        title = "Speicher nach Größe",
        width = 4,
        selectInput(
          ns("speicherNachGroesseVar"),
          label = NULL,
          choices = list(
            "Anzahl Speicher" = "anlagen",
            "Speicherkapazität" = "kapazitaet_kWh",
            "Entladeleistung" = "bruttoleistung_kW",
            "Nettonennleistung" = "nettonennleistung_kW"
          ),
          selected = "kapazitaet_kWh"
        ),
        plotlyOutput(ns("speicherNachGroessePlotly"), height = 350)
      )
    ),

    fluidRow(
      box(
        title = "Median der Speicherkapazität nach Inbetriebnahmejahr",
        width = 6,
        plot_ly(
          speicherKapazitaetNachJahr,
          x = ~year,
          yhoverformat = ",.1f",
          height = 350
        ) %>%
          add_trace(y = ~kapazitaetP75, type = "scatter", mode = "lines", color = I("transparent"), name = "75%-Perzentil") %>%
          add_trace(y = ~kapazitaetP25, type = "scatter", mode = "lines", color = I("transparent"), name = "25%-Perzentil", fill = "tonexty", fillcolor = "rgba(5, 112, 176, 0.3)") %>%
          add_trace(y = ~kapazitaetMedian, type = "scatter", mode = "lines", color = I("#0570b0"), name = "Median") %>%
          layout(yaxis = list(exponentformat = "none", ticksuffix = " kWh", rangemode = "tozero")) %>%
          layout(showlegend = FALSE) %>%
          plotly_axis_spacing(speicherKapazitaetNachJahr$year, left = 0, right = 0.02) %>%
          plotly_default_config() %>%
          plotly_hide_axis_titles() %>%
          plotly_build() %>%
          identity(),
        p(HTML("Dieser Graph veranschaulicht, wie sich die typische Speicherkapazität im Laufe der Jahre verändert. Die Linie zeigt für jedes Inbetriebnahmejahr die mittlere Speicherkapazität (Median). Sortiert man alle Speicher nach ihrer Kapazität, dann ist der Median genau der Wert in der Mitte. Der farbige Bereich umfasst zusätzlich die 25% der Speicher darüber und die 25% der Speicher darunter (25- und 75-Perzentil), also die mittleren 50% aller Speicher.")),

      ),
      box(
        title = "Median der Entladeleistung nach Inbetriebnahmejahr",
        width = 6,
        plot_ly(
          speicherEntladeleistungNachJahr,
          x = ~year,
          yhoverformat = ",.1f",
          height = 350
        ) %>%
          add_trace(y = ~entladeleistungP75, type = "scatter", mode = "lines", color = I("transparent"), name = "75%-Perzentil") %>%
          add_trace(y = ~entladeleistungP25, type = "scatter", mode = "lines", color = I("transparent"), name = "25%-Perzentil", fill = "tonexty", fillcolor = "rgba(5, 112, 176, 0.3)") %>%
          add_trace(y = ~entladeleistungMedian, type = "scatter", mode = "lines", color = I("#0570b0"), name = "Median") %>%
          layout(yaxis = list(exponentformat = "none", ticksuffix = " kW", rangemode = "tozero")) %>%
          layout(showlegend = FALSE) %>%
          plotly_axis_spacing(speicherEntladeleistungNachJahr$year, left = 0, right = 0.02) %>%
          plotly_default_config() %>%
          plotly_hide_axis_titles() %>%
          plotly_build() %>%
          identity(),
        p(HTML("Dieser Graph veranschaulicht, wie sich die typische Entladeleistung im Laufe der Jahre verändert. Die Linie zeigt für jedes Inbetriebnahmejahr die mittlere Entladeleistung der in diesem Jahr in Betrieb genommenen Speicher. Sortiert man die Werte, liegt sie genau in der Mitte. Der farbige Bereich umfasst die mittleren 50 % der Werte (25. bis 75. Perzentil)."))
      )
    ),

    fluidRow(
      box(
        title = "Datengrundlage",
        status = "primary",
        solidHeader = TRUE,
        width = 12,
        p(HTML('Datengrundlage ist das <a href="https://www.marktstammdatenregister.de">Marktstammdatenregister</a> (MaStR) der Bundesnetzagentur. Die öffentlich zugänglichen Daten stehen unter der <a href="https://www.govdata.de/dl-de/by-2-0">Datenlizenz Deutschland – Namensnennung – Version 2.0</a>.')),
        p(tags$a(class = "btn btn-default", href = "https://github.com/fxedel/vaterstetten-in-zahlen/tree/master/data/energie", "Zum Daten-Download mit Dokumentation"))
      )
    )
  ) %>% renderTags()
})

server <- function(id) {
  moduleServer(
    id,
    function(input, output, session) {
      renderJaehrlicheSpeicher <- function(groupVar, valueVar, suffix, scale = 1000) {
        data <- installationenNachJahrGrouped(groupVar)
        plotlySpeicherNachJahr(data, groupVar, valueVar, suffix, scale)
      }

      output$speicherKapazitaetNachJahrPlotly <- renderPlotly({
        renderJaehrlicheSpeicher(input$speicherKapazitaetGroupVar, "kapazitaet_kWh", " kWh", scale = 1)
      })

      output$speicherLeistungNachJahrPlotly <- renderPlotly({
        renderJaehrlicheSpeicher(input$speicherLeistungGroupVar, "bruttoleistung_kW", " kW", scale = 1)
      })

      output$speicherAnzahlNachJahrPlotly <- renderPlotly({
        renderJaehrlicheSpeicher(input$speicherAnzahlGroupVar, "anlagen", " Speicher", scale = 1)
      })

      output$speicherNachTechnologiePlotly <- renderPlotly({
        renderSpeicherNachVar(speicherNachTechnologie, "batterietechnologie", input$speicherNachTechnologieVar)
      })

      output$speicherNachOrtPlotly <- renderPlotly({
        renderSpeicherNachVar(speicherNachOrt, "ort", input$speicherNachOrtVar)
      })

      output$speicherNachGroessePlotly <- renderPlotly({
        renderSpeicherNachVar(
          speicherNachGroesse,
          "speicherGroesseGranular",
          input$speicherNachGroesseVar,
          barColor = "#0570b0"
        )
      })
    }
  )
}
