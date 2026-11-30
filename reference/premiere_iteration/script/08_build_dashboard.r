library(dplyr)
library(tidyr)
library(lubridate)
library(scales)
library(echarts4r)
library(htmltools)
library(htmlwidgets)

# ─────────────────────────────────────────────
# 1. CHARGEMENT & PRÉPARATION
# ─────────────────────────────────────────────

df <- omedit_doc_ %>%
  ungroup() %>%
  filter(!is.na(ID_ENTREPOT)) %>%   # exclure lignes full_join sans document (patients OMédit sans doc)
  mutate(
    DATE_ENTREE = as.Date(DATE_ENTREE),
    DATE_SORTIE = as.Date(DATE_SORTIE),
    MOIS_ENTREE = floor_date(DATE_ENTREE, unit = "month"),
    TYPE_DOC    = if_else(is.na(TYPE_DOC) | TYPE_DOC == "", "Non renseigné", as.character(TYPE_DOC)),
    CODE_UF     = if_else(is.na(CODE_UF)  | CODE_UF  == "", "Non renseigné", as.character(CODE_UF)),
    NB_DOCUMENT = suppressWarnings(as.integer(NB_DOCUMENT))
  )

# ─────────────────────────────────────────────
# 2. KPIs
# ─────────────────────────────────────────────
n_docs           <- nrow(df)
n_patients       <- df %>% distinct(IPP) %>% nrow()
n_not_in_doc     <- omedit_not_in_doc     %>% distinct(IPP) %>% nrow()   # OMédit sans doc EDS
n_not_in_data    <- omedit_doc_not_in_data %>% distinct(IPP) %>% nrow()  # Doc EDS hors cohorte OMédit
n_patients_total <- n_patients + n_not_in_doc   # cohorte OMédit complète
n_uf             <- df %>% distinct(CODE_UF) %>% nrow()
n_type_doc       <- df %>% distinct(TYPE_DOC) %>% nrow()
periode_min      <- suppressWarnings(min(df$DATE_ENTREE, na.rm = TRUE))
periode_max      <- suppressWarnings(max(df$DATE_ENTREE, na.rm = TRUE))
if (!is.finite(periode_min)) periode_min <- NA
if (!is.finite(periode_max)) periode_max <- NA
periode_label    <- if (!is.na(periode_min) & !is.na(periode_max))
  paste(format(periode_min, "%m/%Y"), "\u2192", format(periode_max, "%m/%Y")) else "N/D"
pct_with_doc     <- round(n_patients / n_patients_total * 100, 1)

# ─────────────────────────────────────────────
# 3. DONNÉES GRAPHIQUES
# ─────────────────────────────────────────────

type_doc_summary <- df %>%
  count(TYPE_DOC, name = "nb_mentions") %>%
  arrange(nb_mentions)

top_type_doc <- df %>%
  count(TYPE_DOC, sort = TRUE) %>%
  slice_head(n = 12) %>%
  pull(TYPE_DOC)

heatmap_df <- df %>%
  group_by(CODE_UF, TYPE_DOC) %>%
  summarise(nb_mentions = n(), .groups = "drop") %>%
  group_by(CODE_UF) %>%
  mutate(part_intra_uf = nb_mentions / sum(nb_mentions)) %>%
  ungroup() %>%
  filter(TYPE_DOC %in% top_type_doc)

time_summary <- df %>%
  filter(!is.na(MOIS_ENTREE)) %>%
  group_by(MOIS_ENTREE) %>%
  summarise(nb_mentions = n(), .groups = "drop") %>%
  arrange(MOIS_ENTREE) %>%
  mutate(MOIS_LABEL = format(MOIS_ENTREE, "%Y-%m"))

mentions_par_patient <- df %>%
  group_by(IPP) %>%
  summarise(nb_mentions = n(), .groups = "drop") %>%
  count(nb_mentions, name = "nb_patients") %>%
  mutate(nb_mentions = as.character(nb_mentions))

taux_type_patient <- df %>%
  distinct(IPP, TYPE_DOC) %>%
  mutate(TYPE_DOC = as.character(TYPE_DOC)) %>%
  group_by(TYPE_DOC) %>%
  summarise(nb_patients_avec = n(), .groups = "drop") %>%
  filter(!is.na(TYPE_DOC)) %>%
  mutate(taux_patients = nb_patients_avec / n_patients_total) %>%
  arrange(taux_patients)

# ─────────────────────────────────────────────
# 4. GRAPHIQUES
# ─────────────────────────────────────────────

n_types <- nrow(type_doc_summary)
n_taux  <- nrow(taux_type_patient)

g_type <- type_doc_summary %>%
  e_charts(TYPE_DOC, height = "380px") %>%
  e_bar(nb_mentions, name = "Mentions",
        itemStyle = list(color = "#4f9cf9", borderRadius = c(0, 4, 4, 0))) %>%
  e_flip_coords() %>%
  e_tooltip(trigger = "axis") %>%
  e_x_axis(axisLabel = list(color = "#8b949e"),
           splitLine = list(lineStyle = list(color = "#21262d"))) %>%
  e_y_axis(axisLabel = list(fontSize = 11, color = "#8b949e"),
           axisLine  = list(lineStyle = list(color = "#30363d"))) %>%
  e_legend(show = FALSE) %>%
  e_grid(top = "10px", bottom = "20px", left = "200px", right = "50px") %>%
  e_color(background = "transparent")

g_heatmap <- heatmap_df %>%
  e_charts(TYPE_DOC, height = "380px") %>%
  e_heatmap(CODE_UF, part_intra_uf) %>%
  e_visual_map(
    part_intra_uf, calculable = TRUE, min = 0, max = 1,
    inRange   = list(color = c("#0d1117", "#1e3a5f", "#2563eb", "#60a5fa", "#bae6fd")),
    textStyle = list(color = "#8b949e", fontSize = 10),
    itemWidth = 14, itemHeight = 80, right = 8) %>%
  e_tooltip(formatter = htmlwidgets::JS(
    "function(p){ return 'Type : '+p.value[0]+'<br/>UF : '+p.value[1]+'<br/>Part : '+(p.value[2]*100).toFixed(1)+'%'; }"
  )) %>%
  e_x_axis(axisLabel = list(interval = 0, rotate = 38, fontSize = 9, color = "#8b949e"),
           axisLine  = list(lineStyle = list(color = "#30363d"))) %>%
  e_y_axis(axisLabel = list(fontSize = 9, color = "#8b949e")) %>%
  e_grid(bottom = "80px", top = "10px", left = "100px", right = "110px") %>%
  e_color(background = "transparent")

g_time <- time_summary %>%
  e_charts(MOIS_LABEL, height = "300px") %>%
  e_line(nb_mentions, name = "Mentions", smooth = TRUE,
         areaStyle = list(opacity = 0.12),
         lineStyle = list(color = "#34d399", width = 2),
         itemStyle = list(color = "#34d399")) %>%
  e_tooltip(trigger = "axis") %>%
  e_x_axis(axisLabel = list(rotate = 30, fontSize = 10, color = "#8b949e"),
           axisLine  = list(lineStyle = list(color = "#30363d"))) %>%
  e_y_axis(axisLabel = list(color = "#8b949e"),
           splitLine = list(lineStyle = list(color = "#21262d"))) %>%
  e_legend(show = FALSE) %>%
  e_grid(bottom = "60px", top = "10px", left = "55px", right = "20px") %>%
  e_color(background = "transparent")

g_patient_n <- mentions_par_patient %>%
  e_charts(nb_mentions, height = "300px") %>%
  e_bar(nb_patients, name = "Patients",
        itemStyle = list(color = "#fb923c", borderRadius = c(4, 4, 0, 0))) %>%
  e_tooltip(trigger = "axis") %>%
  e_x_axis(name = "Documents TYRX / patient",
            axisLabel = list(color = "#8b949e", fontSize = 10),
            nameTextStyle = list(color = "#8b949e", fontSize = 10),
            axisLine  = list(lineStyle = list(color = "#30363d"))) %>%
  e_y_axis(name = "Patients",
            axisLabel = list(color = "#8b949e"),
            nameTextStyle = list(color = "#8b949e", fontSize = 10),
            splitLine = list(lineStyle = list(color = "#21262d"))) %>%
  e_legend(show = FALSE) %>%
  e_grid(bottom = "45px", top = "20px", left = "60px", right = "20px") %>%
  e_color(background = "transparent")

g_taux_type <- taux_type_patient %>%
  e_charts(TYPE_DOC, height = "360px") %>%
  e_bar(taux_patients, name = "Taux patients",
        itemStyle = list(color = "#a78bfa", borderRadius = c(0, 4, 4, 0))) %>%
  e_flip_coords() %>%
  e_tooltip(trigger = "axis",
            formatter = htmlwidgets::JS(
              "function(p){ var v=Array.isArray(p[0].value)?p[0].value[0]:p[0].value; return p[0].name+'<br/><b>'+(v*100).toFixed(1)+'%</b> des patients de la cohorte ont ce type de document'; }"
            )) %>%
  e_x_axis(max = 1,
            axisLabel = list(color = "#8b949e",
              formatter = htmlwidgets::JS("function(v){ return (v*100).toFixed(0)+'%'; }")),
            splitLine = list(lineStyle = list(color = "#21262d"))) %>%
  e_y_axis(axisLabel = list(fontSize = 11, color = "#8b949e"),
           axisLine  = list(lineStyle = list(color = "#30363d"))) %>%
  e_legend(show = FALSE) %>%
  e_grid(top = "10px", bottom = "20px", left = "200px", right = "50px") %>%
  e_color(background = "transparent")

# ─────────────────────────────────────────────
# 5. HELPERS UI
# ─────────────────────────────────────────────

kpi_card <- function(icon, label, value, color, note = NULL) {
  tags$div(
    class = "kpi-card",
    tags$div(class = "kpi-icon",
             style = paste0("color:", color, ";background:", color, "1a;"),
             HTML(icon)),
    tags$div(
      class = "kpi-body",
      tags$div(class = "kpi-value", style = paste0("color:", color), value),
      tags$div(class = "kpi-label", label),
      if (!is.null(note)) tags$div(class = "kpi-note", note)
    )
  )
}

chart_card <- function(title, subtitle = NULL, widget, span2 = FALSE) {
  tags$div(
    class = "chart-card",
    style = if (span2) "grid-column: span 2;" else "",
    tags$div(
      class = "chart-header",
      tags$div(class = "chart-title", title),
      if (!is.null(subtitle)) tags$div(class = "chart-subtitle", subtitle)
    ),
    tags$div(class = "chart-body", widget)
  )
}

# ─────────────────────────────────────────────
# 6. CONTENU MÉTHODE
# ─────────────────────────────────────────────

method_panel <- tags$div(
  class = "method-panel",

  tags$div(class = "method-header",
    tags$h2("Note m\u00e9thodologique"),
    tags$p(class = "method-intro",
      "Cette page d\u00e9crit comment ont \u00e9t\u00e9 identifi\u00e9s et analys\u00e9s les documents cliniques ",
      "relatifs aux patients de la cohorte TYRX audit\u00e9e par l'OM\u00e9dit Hauts-de-France."
    )
  ),

  tags$div(class = "method-section",
    tags$div(class = "method-section-icon", "\U0001F3AF"),
    tags$div(
      tags$h3("Contexte"),
      tags$p(
        "Le TYRX (enveloppe antibact\u00e9rienne r\u00e9sorbable) est un dispositif m\u00e9dical implantable utilis\u00e9 ",
        "lors de la pose ou du remplacement de dispositifs cardiaques implantables. ",
        "L'OM\u00e9dit Hauts-de-France a conduit un audit de pertinence des prescriptions, ",
        "constitu\u00e9 d'une cohorte de ",
        tags$strong(paste0(n_patients_total, " patients")),
        " dont les s\u00e9jours sont consign\u00e9s dans une grille de recueil structur\u00e9e. ",
        "Ce dashboard analyse la tra\u00e7abilit\u00e9 de ce dispositif dans les documents cliniques produits lors de ces s\u00e9jours, ",
        "et identifie \u00e9galement les mentions TYRX retrouv\u00e9es dans des s\u00e9jours hors cohorte."
      )
    )
  ),

  tags$div(class = "method-section",
    tags$div(class = "method-section-icon", "\U0001F5C4\uFE0F"),
    tags$div(
      tags$h3("Sources de donn\u00e9es mobilis\u00e9es"),
      tags$div(class = "method-sources",
        tags$div(class = "method-source-card",
          tags$div(class = "source-tag", "OM\u00e9dit"),
          tags$div(class = "source-title", "Grille d'audit TYRX"),
          tags$div(class = "source-desc",
            "Fichier Excel de recueil structur\u00e9 contenant la liste des s\u00e9jours audit\u00e9s (IEP). ",
            "Population de r\u00e9f\u00e9rence de l'analyse et point d'entr\u00e9e de la jointure documentaire."
          )
        ),
        tags$div(class = "method-source-card",
          tags$div(class = "source-tag", "EDS / EHOP"),
          tags$div(class = "source-title", "Entrep\u00f4t de Documents de Sant\u00e9"),
          tags$div(class = "source-desc",
            "Base centralisant l'ensemble des documents cliniques de l'\u00e9tablissement, ",
            "index\u00e9e par Oracle Text pour la recherche en plein texte."
          )
        ),
        tags$div(class = "method-source-card",
          tags$div(class = "source-tag", "CORA"),
          tags$div(class = "source-title", "Syst\u00e8me de production"),
          tags$div(class = "source-desc",
            "R\u00e9cup\u00e9ration des identifiants patients (IPP) et des informations de s\u00e9jour ",
            "\u00e0 partir des num\u00e9ros de s\u00e9jour OM\u00e9dit."
          )
        ),
        tags$div(class = "method-source-card",
          tags$div(class = "source-tag", "H\u00e9risson"),
          tags$div(class = "source-title", "R\u00e9f\u00e9rentiel de structure"),
          tags$div(class = "source-desc",
            "Correspondance entre les codes UF et leurs libell\u00e9s, ",
            "avec rattachement au service et au p\u00f4le hospitalier."
          )
        )
      )
    )
  ),

  tags$div(class = "method-section",
    tags$div(class = "method-section-icon", "\u2699\uFE0F"),
    tags$div(
      tags$h3("\u00c9tapes de la m\u00e9thode"),
      tags$div(class = "method-steps",

        tags$div(class = "method-step",
          tags$div(class = "step-num", "1"),
          tags$div(
            tags$div(class = "step-title", "Recherche plein texte dans l'EDS"),
            tags$p(
              "L'Entrep\u00f4t de Documents de Sant\u00e9 est interrog\u00e9 via une recherche en plein texte ",
              "(fonction Oracle Text ", tags$code("CONTAINS"), ") sur deux termes : ",
              tags$strong("\"TYRX\""), " et ", tags$strong("\"TYR-X\""), ". ",
              "La recherche porte sur le texte certifi\u00e9 principal de chaque document ",
              "(contexte\u00a0=\u00a0texte, certitude\u00a0=\u00a01, rang\u00a0=\u00a01), sans restriction de p\u00e9riode ni d'unit\u00e9. ",
              "Elle retourne les identifiants de tous les documents de l'\u00e9tablissement contenant au moins l'une de ces deux graphies."
            )
          )
        ),

        tags$div(class = "method-step",
          tags$div(class = "step-num", "2"),
          tags$div(
            tags$div(class = "step-title", "R\u00e9cup\u00e9ration du contenu documentaire"),
            tags$p(
              "Pour chaque document identifi\u00e9, le contenu textuel complet est extrait avec un filtrage ",
              "sur la p\u00e9riode d'int\u00e9r\u00eat (",
              tags$strong("01/01/2024 \u2013 01/06/2024"), "). ",
              "Les documents de nature purement administrative ou PMSI sont exclus : ",
              tags$strong("RSS, RUM, lettres de navette (LN:11502-2), SSS, dossier infirmier (DI) et historiques"), ". ",
              "Seul le texte certifi\u00e9 principal est conserv\u00e9 (rang de contexte\u00a0=\u00a01)."
            )
          )
        ),

        tags$div(class = "method-step",
          tags$div(class = "step-num", "3"),
          tags$div(
            tags$div(class = "step-title", "Nettoyage et extraction des extraits contextuels"),
            tags$p(
              "Le texte de chaque document est nettoy\u00e9 : suppression des balises HTML, ",
              "normalisation des caract\u00e8res Unicode (tirets, espaces ins\u00e9cables, accents), ",
              "recollement des mots coup\u00e9s en fin de ligne. ",
              "Un extrait contextuel de ", tags$strong("\u00b125 mots"),
              " autour de chaque occurrence de TYRX / TYR-X est isol\u00e9, ",
              "permettant une lecture rapide du contexte de la mention."
            )
          )
        ),

        tags$div(class = "method-step",
          tags$div(class = "step-num", "4"),
          tags$div(
            tags$div(class = "step-title", "Croisement avec la cohorte OM\u00e9dit (full join)"),
            tags$p(
              "Les documents retrouv\u00e9s sont crois\u00e9s avec les s\u00e9jours de la grille d'audit via le ",
              tags$strong("num\u00e9ro de s\u00e9jour (IEP)"),
              " apr\u00e8s r\u00e9cup\u00e9ration de l'IPP dans CORA. ",
              "Une jointure compl\u00e8te (", tags$code("full join"), ") est r\u00e9alis\u00e9e afin de pr\u00e9server ",
              "d'une part les s\u00e9jours audit\u00e9s sans document retrouv\u00e9, ",
              "d'autre part les documents TYRX appartenant \u00e0 des s\u00e9jours hors audit."
            )
          )
        ),

        tags$div(class = "method-step",
          tags$div(class = "step-num", "5"),
          tags$div(
            tags$div(class = "step-title", "Trois populations en r\u00e9sultat"),
            tags$div(class = "method-pop-grid",
              tags$div(class = "pop-box pop-with",
                tags$div(class = "pop-val", style = "color:#a78bfa;", n_patients),
                tags$div(class = "pop-lbl",
                  tags$strong("Patients OM\u00e9dit avec document"), tags$br(),
                  paste0(pct_with_doc, "% de la cohorte audit\u00e9e")
                )
              ),
              tags$div(class = "pop-plus", "+"),
              tags$div(class = "pop-box pop-without",
                tags$div(class = "pop-val", style = "color:#f87171;", n_not_in_doc),
                tags$div(class = "pop-lbl",
                  tags$strong("Patients OM\u00e9dit sans document"), tags$br(),
                  paste0(round(100 - pct_with_doc, 1), "% de la cohorte \u2014 aucune mention TYRX/TYR-X retrouv\u00e9e dans l'EDS")
                )
              ),
              tags$div(class = "pop-plus", "+"),
              tags$div(class = "pop-box",
                style = "border-color:#34d39955;",
                tags$div(class = "pop-val", style = "color:#34d399;", n_not_in_data),
                tags$div(class = "pop-lbl",
                  tags$strong("Patients hors cohorte avec mention TYRX"), tags$br(),
                  "Documents TYRX retrouv\u00e9s dans l'EDS pour des s\u00e9jours non inclus dans l'audit OM\u00e9dit"
                )
              )
            )
          )
        )
      )
    )
  )
)

# ─────────────────────────────────────────────
# 7. CONTENU DASHBOARD
# ─────────────────────────────────────────────

dashboard_panel <- tags$div(
  class = "dashboard-panel",

  tags$div(
    class = "kpi-row",
    kpi_card("📄", "Documents mentionn\u00e9s",         format(n_docs,        big.mark = "\u202f"), "var(--c1)"),
    kpi_card("👤", "Patients OM\u00e9dit avec doc",    format(n_patients,    big.mark = "\u202f"), "var(--c2)",
             note = paste0(pct_with_doc, "% de la cohorte")),
    kpi_card("\U0001F50D", "Sans document retrouv\u00e9", format(n_not_in_doc,  big.mark = "\u202f"), "#f87171",
             note = paste0(round(100 - pct_with_doc, 1), "% de la cohorte")),
    kpi_card("\U0001F4CC", "Hors cohorte OM\u00e9dit",  format(n_not_in_data, big.mark = "\u202f"), "var(--c3)",
             note = "Patients avec mention TYRX non audit\u00e9s"),
    kpi_card("\U0001F3E5", "UF impliqu\u00e9es",        n_uf,                 "var(--c4)"),
    kpi_card("📅", "P\u00e9riode couverte",             periode_label,        "var(--c5)")
  ),

  tags$div(
    class = "charts-grid",
    chart_card("Mentions TYRX par type de document",
               paste0(n_type_doc, " types \u2014 curseur vertical pour naviguer"),
               g_type),
    chart_card("Heatmap TYPE_DOC \u00d7 UF",
               "Part intra-UF \u2014 top 12 types, toutes les UF",
               g_heatmap),
    chart_card("Volume mensuel des mentions",
               "\u00c9volution dans le temps",
               g_time),
    chart_card("Documents TYRX par patient",
               "Distribution du nombre de documents TYRX par IPP (patients avec document uniquement)",
               g_patient_n),
    chart_card(
      "Couverture des types de documents par patient",
      paste0("% des ", format(n_patients_total, big.mark = "\u202f"),
             " patients de la cohorte ayant au moins 1 document de ce type"),
      g_taux_type, span2 = TRUE
    )
  )
)

# ─────────────────────────────────────────────
# 8. PAGE COMPLÈTE
# ─────────────────────────────────────────────

page <- tagList(
  tags$head(
    tags$meta(charset = "utf-8"),
    tags$meta(name = "viewport", content = "width=device-width, initial-scale=1"),
    tags$title("Dashboard TYRX"),
    tags$link(rel = "preconnect", href = "https://fonts.googleapis.com"),
    tags$link(rel = "preconnect", href = "https://fonts.gstatic.com", crossorigin = NA),
    tags$link(rel = "stylesheet",
      href = "https://fonts.googleapis.com/css2?family=DM+Sans:opsz,wght@9..40,300;9..40,400;9..40,500;9..40,600;9..40,700&family=DM+Mono:wght@400;500&display=swap"
    ),
    tags$style(HTML("
      *, *::before, *::after { box-sizing: border-box; margin: 0; padding: 0; }
      :root {
        --bg:     #0d1117; --card:   #161b22; --hover:  #1c2129;
        --border: #30363d; --text:   #e6edf3; --muted:  #8b949e;
        --c1: #4f9cf9; --c2: #a78bfa; --c3: #34d399; --c4: #fb923c; --c5: #f472b6;
        --font: 'DM Sans', sans-serif; --mono: 'DM Mono', monospace; --r: 14px;
      }
      html, body { background: var(--bg); color: var(--text); font-family: var(--font); font-size: 14px; line-height: 1.5; }
      .app { max-width: 1560px; margin: 0 auto; padding: 0 24px 48px; }

      /* TOPBAR */
      .topbar { display: flex; align-items: center; justify-content: space-between; padding: 18px 0 0; gap: 24px; }
      .app-title { font-size: 20px; font-weight: 700; letter-spacing: -.4px; }
      .app-title .accent { color: var(--c1); }
      .app-badge { font-size: 11px; font-family: var(--mono); background: var(--c1)1a; color: var(--c1); border: 1px solid var(--c1)33; border-radius: 8px; padding: 4px 11px; white-space: nowrap; }

      /* TABS */
      .tab-bar { display: flex; gap: 4px; border-bottom: 1px solid var(--border); margin: 16px 0 20px; }
      .tab-btn { background: none; border: none; cursor: pointer; padding: 10px 18px; font-size: 13px; font-family: var(--font); color: var(--muted); border-radius: 6px 6px 0 0; border-bottom: 2px solid transparent; transition: color .15s, border-color .15s; margin-bottom: -1px; }
      .tab-btn:hover { color: var(--text); }
      .tab-btn.active { color: var(--c1); border-bottom-color: var(--c1); font-weight: 600; }
      .tab-content { display: none; }
      .tab-content.active { display: block; }

      /* KPI */
      .kpi-row { display: grid; grid-template-columns: repeat(6, 1fr); gap: 12px; margin-bottom: 16px; }
      .kpi-card { background: var(--card); border: 1px solid var(--border); border-radius: var(--r); padding: 13px 15px; display: flex; align-items: center; gap: 11px; transition: border-color .15s, background .15s, transform .1s; cursor: default; }
      .kpi-card:hover { background: var(--hover); border-color: #444c56; transform: translateY(-1px); }
      .kpi-icon { width: 36px; height: 36px; border-radius: 9px; display: flex; align-items: center; justify-content: center; font-size: 16px; flex-shrink: 0; }
      .kpi-value { font-size: 20px; font-weight: 700; letter-spacing: -.5px; line-height: 1; margin-bottom: 2px; }
      .kpi-label { font-size: 10px; color: var(--muted); text-transform: uppercase; letter-spacing: .5px; font-weight: 500; }
      .kpi-note  { font-size: 10px; color: var(--muted); margin-top: 1px; }

      /* CHARTS */
      .charts-grid { display: grid; grid-template-columns: 1fr 1fr; gap: 14px; }
      .chart-card { background: var(--card); border: 1px solid var(--border); border-radius: var(--r); display: flex; flex-direction: column; overflow: hidden; }
      .chart-header { padding: 13px 16px 10px; border-bottom: 1px solid var(--border); }
      .chart-title { font-size: 13px; font-weight: 600; color: var(--text); letter-spacing: -.1px; }
      .chart-subtitle { font-size: 11px; color: var(--muted); margin-top: 1px; }
      .chart-body { padding: 8px 8px 4px; }
      .chart-body > * { width: 100% !important; }

      /* METHOD */
      .method-panel { max-width: 980px; }
      .method-header { margin-bottom: 28px; }
      .method-header h2 { font-size: 18px; font-weight: 700; margin-bottom: 6px; }
      .method-intro { color: var(--muted); font-size: 13.5px; line-height: 1.6; }
      .method-section { display: flex; gap: 18px; align-items: flex-start; background: var(--card); border: 1px solid var(--border); border-radius: var(--r); padding: 20px 22px; margin-bottom: 14px; }
      .method-section-icon { font-size: 22px; flex-shrink: 0; margin-top: 2px; }
      .method-section h3 { font-size: 14px; font-weight: 600; margin-bottom: 10px; color: var(--text); }
      .method-section p { font-size: 13px; color: #c9d1d9; line-height: 1.7; margin-bottom: 6px; }
      .method-section code { font-family: var(--mono); font-size: 11.5px; background: #0d1117; color: var(--c1); border: 1px solid var(--border); border-radius: 4px; padding: 1px 5px; }
      .method-sources { display: grid; grid-template-columns: repeat(2, 1fr); gap: 10px; margin-top: 4px; }
      .method-source-card { background: #0d1117; border: 1px solid var(--border); border-radius: 10px; padding: 14px 16px; }
      .source-tag { display: inline-block; font-size: 10px; font-family: var(--mono); font-weight: 600; color: var(--c3); background: var(--c3)15; border: 1px solid var(--c3)33; border-radius: 5px; padding: 2px 7px; margin-bottom: 6px; }
      .source-title { font-size: 13px; font-weight: 600; margin-bottom: 4px; }
      .source-desc { font-size: 12px; color: var(--muted); line-height: 1.6; }
      .method-steps { display: flex; flex-direction: column; gap: 12px; }
      .method-step { display: flex; gap: 14px; align-items: flex-start; }
      .step-num { width: 26px; height: 26px; border-radius: 50%; flex-shrink: 0; background: var(--c1)20; color: var(--c1); border: 1px solid var(--c1)44; display: flex; align-items: center; justify-content: center; font-size: 12px; font-weight: 700; font-family: var(--mono); margin-top: 1px; }
      .step-title { font-size: 13px; font-weight: 600; color: var(--text); margin-bottom: 4px; }
      .method-pop-grid { display: flex; align-items: center; gap: 12px; flex-wrap: wrap; margin-top: 10px; }
      .pop-box { background: #0d1117; border: 1px solid var(--border); border-radius: 10px; padding: 14px 18px; }
      .pop-val { font-size: 24px; font-weight: 700; letter-spacing: -.5px; margin-bottom: 6px; }
      .pop-lbl { font-size: 11.5px; color: var(--muted); line-height: 1.5; }
      .pop-plus { font-size: 20px; color: var(--muted); font-weight: 300; }

      /* RESPONSIVE */
      @media (max-width: 1200px) { .kpi-row { grid-template-columns: repeat(3, 1fr); } }
      @media (max-width: 820px) {
        .charts-grid { grid-template-columns: 1fr; }
        .chart-card { grid-column: span 1 !important; }
        .kpi-row { grid-template-columns: repeat(2, 1fr); }
        .method-sources { grid-template-columns: 1fr; }
        .method-pop-grid { flex-direction: column; align-items: flex-start; }
      }
    "))
  ),

  tags$div(
    class = "app",
    tags$div(class = "topbar",
      tags$h1(class = "app-title",
        "Dashboard ", tags$span(class = "accent", "TYRX"),
        " \u2014 Tra\u00e7abilit\u00e9 documentaire"
      ),
      tags$div(class = "app-badge", periode_label)
    ),
    tags$div(class = "tab-bar",
      tags$button(class = "tab-btn",        onclick = "showTab('methode')",   id = "btn-methode",   "\U0001F4CB M\u00e9thode"),
      tags$button(class = "tab-btn active", onclick = "showTab('dashboard')", id = "btn-dashboard", "\U0001F4CA Dashboard")
    ),
    tags$div(id = "tab-methode",   class = "tab-content",        method_panel),
    tags$div(id = "tab-dashboard", class = "tab-content active", dashboard_panel)
  ),

  tags$script(HTML("
    function showTab(name) {
      document.querySelectorAll('.tab-content').forEach(function(el){ el.classList.remove('active'); });
      document.querySelectorAll('.tab-btn').forEach(function(el){ el.classList.remove('active'); });
      document.getElementById('tab-' + name).classList.add('active');
      document.getElementById('btn-' + name).classList.add('active');
      setTimeout(function(){
        if (window.echarts) {
          document.querySelectorAll('[_echarts_instance_]').forEach(function(el){
            var c = echarts.getInstanceByDom(el);
            if (c) c.resize();
          });
        }
      }, 50);
    }
  "))
)

htmltools::save_html(page, file = "03_LIVRABLES/dashboard_tyrx.html", background = "#0d1117")
cat("\u2713 dashboard_tyrx.html g\u00e9n\u00e9r\u00e9\n")