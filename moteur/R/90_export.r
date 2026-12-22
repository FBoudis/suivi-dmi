# =====================================================================
# 90_export.r : sorties parquet (lues par l'application) + classeur de relecture
# =====================================================================

choisir_ecriture_parquet <- function() {
  f <- getOption("moteur.ecrire_parquet")
  if (is.function(f)) return(f)
  if (requireNamespace("arrow", quietly = TRUE)) return(function(df, chemin) arrow::write_parquet(df, chemin))
  if (requireNamespace("nanoparquet", quietly = TRUE)) return(function(df, chemin) nanoparquet::write_parquet(df, chemin))
  stop("Ni arrow ni nanoparquet n'est installe : install.packages(\"nanoparquet\") (leger) ou install.packages(\"arrow\").",
       call. = FALSE)
}

preparer_export <- function(df) {
  if (is.null(df)) return(tibble())
  df |> ungroup() |> mutate(across(where(is.factor), as.character))
}

tronquer_excel <- function(df) {
  df |> mutate(across(where(is.character), \(x) if_else(nchar(x) > 32000, paste0(str_sub(x, 1, 32000), " [...]"), x)))
}

exporter <- function(tables, dossier_job, cfg, ecrire_parquet) {
  for (nm in names(tables)) {
    ecrire_parquet(preparer_export(tables[[nm]]), file.path(dossier_job, paste0(nm, ".parquet")))
  }

  # Classeur de relecture (sans HTML)
  sans_html <- function(df) df |> select(-any_of(c("HTML_ANNOTE", "TEXTE_LIGNES")))
  feuilles <- list(
    Grille     = tables$grille,
    Poses      = sans_html(tables$poses),
    Controles  = tables$controles,
    Completude = tables$completude,
    Articles_bloc = tables$bloc_articles,
    Materiel_CRO  = tables$materiel,
    Actes_pose = tables$actes_pose,
    Documents  = sans_html(tables$documents),
    Types_documents = tables$types_documents,
    Sejours    = tables$sejours,
    LPP        = tables$lpp
  )
  feuilles <- Filter(Negate(is.null), feuilles)
  feuilles <- lapply(feuilles, \(df) tronquer_excel(preparer_export(df)))
  nom_xlsx <- paste0(cfg$dispositif$nom, " - extraction ", format(Sys.Date(), "%Y%m%d"), ".xlsx")
  writexl::write_xlsx(feuilles, file.path(dossier_job, nom_xlsx))

  meta <- list(
    job_id      = basename(dossier_job),
    dispositif  = cfg$dispositif$nom,
    periode     = list(debut = format(cfg$perimetre$date_debut), fin = format(cfg$perimetre$date_fin)),
    genere_le   = format(Sys.time(), "%Y-%m-%d %H:%M:%S"),
    duree_s     = round(as.numeric(difftime(Sys.time(), .moteur$t0, units = "secs"))),
    tables      = lapply(tables, \(df) if (is.null(df)) 0L else nrow(df)),
    classeur    = nom_xlsx,
    r_version   = R.version.string
  )
  jsonlite::write_json(meta, file.path(dossier_job, "meta.json"), auto_unbox = TRUE, pretty = TRUE)
  log_msg("Sorties ecrites dans ", dossier_job)
  invisible(meta)
}
