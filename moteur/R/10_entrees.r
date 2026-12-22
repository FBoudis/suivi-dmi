# =====================================================================
# 10_entrees.r : les trois portes d'entrée -> table d'inclusion (IEP, SOURCE)
# =====================================================================

# Porte 1 : liste d'IEP (saisie dans le formulaire et/ou fichier xlsx/csv)
entree_iep <- function(cfg) {
  iep <- cfg$entree$iep
  f <- cfg$entree$fichier_iep
  if (!is.null(f)) {
    df <- if (str_detect(tolower(f), "\\.xlsx?$")) readxl::read_excel(f, col_types = "text")
          else readr::read_delim(f, delim = NULL, col_types = readr::cols(.default = "c"), show_col_types = FALSE)
    col <- names(df)[toupper(names(df)) == "IEP"][1] %||% names(df)[1]
    iep <- c(iep, df[[col]])
  }
  iep <- unique(str_trim(as.character(iep)))
  iep <- iep[!is.na(iep) & nzchar(iep)]
  log_msg("Entrée liste : ", length(iep), " IEP")
  tibble(IEP = iep, SOURCE = rep("LISTE", length(iep)))
}

# Porte 2 : codes LPP consommés sur la période (CORA, TB_LPP)
entree_lpp <- function(con_cora, cfg) {
  codes <- cfg$dispositif$codes_lpp
  if (!isTRUE(cfg$entree$lpp) || length(codes) == 0) return(tibble(IEP = character(0), SOURCE = character(0)))
  sql <- charger_sql("cora_lpp_entree",
                     ":DATE_DEBUT:" = sql_date(cfg$perimetre$date_debut),
                     ":DATE_FIN:"   = sql_date(cfg$perimetre$date_fin))
  res <- requete(con_cora, sql, ":CODE_LPP:", codes)
  iep <- unique(as.character(res$IEP %||% character(0)))
  log_msg("Entrée LPP (", paste(codes, collapse = ", "), ") : ", length(iep), " séjours")
  tibble(IEP = iep, SOURCE = rep("LPP", length(iep)))
}

# Requête Oracle Text : chaque terme entre accolades (échappe le tiret, recherche exacte)
requete_texte <- function(termes, approchee = FALSE) {
  termes <- unique(unlist(lapply(termes[nzchar(termes)], variantes_terme)))
  # fuzzy Oracle Text pour les mots simples (≥ 4 lettres) : retrouve tyrex, tyrxx... ; exact sinon (tyr-x)
  un <- function(t) if (approchee && str_detect(t, "^[A-Za-z0-9]{4,}$")) paste0("fuzzy({", t, "}, 60, 100, weight)") else paste0("{", t, "}")
  paste0("q'[", paste(vapply(termes, un, character(1)), collapse = " OR "), "]'")
}

# Porte 3 : documents opératoires mentionnant un code produit ou un mot-clé (EDS)
entree_cro <- function(con_eds, cfg) {
  # Recherche des CRO : mots-clés seuls (références, lots et marqueurs servent à lire les CRO, pas à les trouver)
  termes <- cfg$dispositif$mots_cles
  vide <- tibble(IEP = character(0), SOURCE = character(0), ID_ENTREPOT = character(0))
  if (!isTRUE(cfg$entree$cro) || length(termes) == 0) return(vide)
  sql <- charger_sql("eds_cro_entree",
                     ":TEXT_QUERY:"     = requete_texte(termes, cfg$dispositif$recherche_approchee),
                     ":TYPE_DOC_REGEX:" = sql_str(cfg$perimetre$type_doc_regex),
                     ":DATE_DEBUT:"     = sql_date(cfg$perimetre$date_debut),
                     ":DATE_FIN:"       = sql_date(cfg$perimetre$date_fin))
  res <- requete(con_eds, sql)
  if (is.null(res) || nrow(res) == 0) { log_msg("Entrée CRO : 0 document"); return(vide) }
  out <- res |>
    transmute(IEP = as.character(IEP), SOURCE = "CRO", ID_ENTREPOT = as.character(ID_ENTREPOT)) |>
    distinct()
  log_msg("Entrée CRO (", paste(termes, collapse = ", "),
          if (cfg$dispositif$recherche_approchee) ", recherche approchee" else "", ") : ",
          n_distinct(out$ID_ENTREPOT), " documents, ", n_distinct(out$IEP), " séjours")
  out
}

# Consolidation : une ligne par IEP avec les portes qui l'ont repéré
consolider_inclusion <- function(...) {
  bind_rows(...) |>
    filter(!is.na(IEP), nzchar(IEP)) |>
    group_by(IEP) |>
    summarise(
      ENTREE_LISTE = any(SOURCE == "LISTE"),
      ENTREE_LPP   = any(SOURCE == "LPP"),
      ENTREE_CRO   = any(SOURCE == "CRO"),
      ENTREE_BLOC  = any(SOURCE == "BLOC"),
      SOURCES_INCLUSION = paste(sort(unique(SOURCE)), collapse = "+"),
      .groups = "drop"
    )
}
