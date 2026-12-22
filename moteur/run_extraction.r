# =====================================================================
# Moteur d'extraction "dispositif" : point d'entrée unique
#
#   En ligne de commande (appel par l'application) :
#     Rscript moteur/run_extraction.r --config chemin/vers/job.json
#
#   Dans RStudio :
#     source("moteur/run_extraction.r", encoding = "utf-8")
#     res <- run_extraction("moteur/config/tyrx.json")
# =====================================================================

suppressPackageStartupMessages({
  library(dplyr)
  library(tidyr)
  library(purrr)
  library(stringr)
  library(stringi)
  library(tibble)
})

# Dossier du moteur : fichier en cours de source() (le plus interne), sinon script Rscript
dossier_moteur <- local({
  f <- NULL
  for (i in rev(seq_len(sys.nframe()))) {
    f <- tryCatch(sys.frame(i)$ofile, error = function(e) NULL)
    if (!is.null(f)) break
  }
  if (is.null(f)) {
    arg <- grep("^--file=", commandArgs(FALSE), value = TRUE)
    f <- if (length(arg)) sub("^--file=", "", arg[1]) else "moteur/run_extraction.r"
  }
  dirname(normalizePath(f, mustWork = FALSE))
})

for (f in sort(list.files(file.path(dossier_moteur, "R"), pattern = "\\.r$", full.names = TRUE))) {
  source(f, encoding = "utf-8")
}

slug <- function(x) str_replace_all(stri_trans_general(x, "Latin-ASCII"), "[^A-Za-z0-9]+", "_")

run_extraction <- function(chemin_config) {
  # -------------------------------------------------------------------
  # Configuration, dossier du job, journal
  # -------------------------------------------------------------------
  cfg <- lire_config(chemin_config)
  valider_config(cfg)

  job_id <- cfg$job_id %||% paste0(format(Sys.time(), "%Y%m%d_%H%M%S"), "_", slug(cfg$dispositif$nom))
  dossier_job <- file.path(cfg$technique$dossier_sortie, job_id)
  dir.create(dossier_job, recursive = TRUE, showWarnings = FALSE)
  log_init(dossier_job)
  if (normalizePath(chemin_config) != normalizePath(file.path(dossier_job, "job.json"), mustWork = FALSE))
    file.copy(chemin_config, file.path(dossier_job, "job.json"), overwrite = TRUE)
  .moteur$dir_sql <- file.path(dossier_moteur, "sql")
  .moteur$valeurs_en_erreur <- character(0)

  etape("Initialisation", 0)
  log_msg("Job ", job_id, " : ", cfg$dispositif$nom, " du ", cfg$perimetre$date_debut, " au ", cfg$perimetre$date_fin)
  ecrire_parquet <- choisir_ecriture_parquet()

  # Garde-fou : le faux DBConnect2 des tests ne doit jamais servir à un vrai lancement
  if (exists(".MOTEUR_FAUX_DBCONNECT") && !isTRUE(getOption("moteur.autoriser_faux_dbconnect"))) {
    stop("Le faux DBConnect2 des tests est encore charge dans cette session R. ",
         "Redemarrer R (Ctrl+Maj+F10) puis relancer.", call. = FALSE)
  }
  # DBConnect2 : package installé en priorité, sinon source() du chemin de la configuration
  if (!exists("getOracleConnection", mode = "function")) {
    if (requireNamespace("DBConnect2", quietly = TRUE)) {
      library(DBConnect2)
      log_msg("DBConnect2 charge par library()")
    } else {
      source(cfg$technique$dbconnect_path, encoding = "utf-8")
      log_msg("DBConnect2 charge par source() : ", cfg$technique$dbconnect_path)
    }
  }
  # Les fonctions reçoivent le NOM de la connexion ; requete() la rouvre si elle casse
  .moteur$noms_con <- cfg$technique$connexions
  .moteur$cons <- list()
  on.exit(fermer_connexions(), add = TRUE)
  ouvrir_connexion("cora")
  ouvrir_connexion("eds")
  cora <- "cora"
  eds  <- "eds"

  # -------------------------------------------------------------------
  # Portes d'entrée
  # -------------------------------------------------------------------
  etape("Portes d'entree", 5)
  e_iep <- entree_iep(cfg)
  e_lpp <- entree_lpp(cora, cfg)
  e_cro <- entree_cro(eds, cfg)
  # Bloc (HMBloc), source n° 1 quand elle est activée : interventions où le dispositif a été tracé
  bloc <- NULL; e_bloc <- NULL
  if (isTRUE(cfg$bloc$actif)) {
    bloc <- tryCatch({ ouvrir_connexion("bloc"); extraire_bloc("bloc", cfg) },
                     error = function(e) { log_msg("Bloc (HMBloc) indisponible, source ignoree : ", conditionMessage(e)); NULL })
    if (!is.null(bloc)) {
      fsi_disp <- unique(bloc$articles$FSI_ID[bloc$articles$ROLE == "Dispositif"])
      e_bloc <- bloc$interventions |>
        filter(FSI_ID %in% fsi_disp, FSI_DATEDEBUT >= as.Date(cfg$perimetre$date_debut),
               FSI_DATEDEBUT <= as.Date(cfg$perimetre$date_fin), !is.na(IEP)) |>
        distinct(IEP) |> mutate(SOURCE = "BLOC")
      log_msg("Entree BLOC (tracabilite HMBloc) : ", nrow(e_bloc), " sejours")
    }
  }
  inclusion <- consolider_inclusion(e_iep, e_lpp, select(e_cro, IEP, SOURCE), e_bloc)
  log_msg("Population : ", nrow(inclusion), " sejours (", paste(names(table(inclusion$SOURCES_INCLUSION)),
          table(inclusion$SOURCES_INCLUSION), sep = " = ", collapse = ", "), ")")
  if (nrow(inclusion) == 0) {
    set_status("Termine", statut = "termine", progression = 100, message = "Population vide : aucun sejour repere")
    log_msg("Population vide : fin")
    return(invisible(NULL))
  }

  # -------------------------------------------------------------------
  # Patients et oppositions
  # -------------------------------------------------------------------
  etape("Patients", 15)
  patients <- extraire_patients(eds, inclusion$IEP)
  nb_opposition <- 0
  if (isTRUE(cfg$perimetre$exclure_opposition)) {
    ipp_opp <- extraire_oppositions(eds, patients$IPP)
    iep_opp <- patients$IEP[patients$IPP %in% ipp_opp]
    nb_opposition <- length(iep_opp)
    inclusion <- inclusion |> filter(!IEP %in% iep_opp)
    patients  <- patients |> filter(!IEP %in% iep_opp)
    log_msg("Oppositions : ", nb_opposition, " sejour(s) exclu(s)")
  }
  iep <- inclusion$IEP

  # -------------------------------------------------------------------
  # CORA : séjours, LPP, bloc, actes
  # -------------------------------------------------------------------
  etape("Sejours et RSS (CORA)", 25)
  sejours <- extraire_sejours(cora, iep)
  etape("LPP (CORA)", 35)
  lpp <- extraire_lpp(cora, iep)
  etape("Bloc et actes (CORA)", 45)
  interventions <- extraire_interventions(cora, iep)
  cdam  <- extraire_cdam(cora)
  actes <- extraire_actes(cora, iep, cdam)
  log_msg("CORA : ", n_distinct(sejours$IEP), " sejours, ", nrow(lpp), " lignes LPP, ",
          nrow(interventions), " interventions, ", nrow(actes), " actes CCAM")


  # -------------------------------------------------------------------
  # EDS : CRO
  # -------------------------------------------------------------------
  etape("Documents operatoires (EDS)", 55)
  docs <- extraire_documents(eds, iep, cfg)
  etape("Lecture des CRO", 65)
  cro <- analyser_documents(docs, cfg)
  rm(docs)
  autres <- NULL
  if (cfg$documents$mode != "aucun") {
    etape("Autres documents du sejour (EDS)", 75)
    # une erreur ici ne doit pas faire perdre les poses déjà lues
    autres <- tryCatch({
      a <- extraire_autres_documents(eds, iep, cfg)
      a$documents <- analyser_autres_documents(a$documents, cfg)
      a
    }, error = function(e) { log_msg("Autres documents indisponibles : ", conditionMessage(e)); NULL })
  }

  # -------------------------------------------------------------------
  # Poses, contrôles, export
  # -------------------------------------------------------------------
  etape("Construction des poses", 85)
  res <- construire_poses(inclusion, lpp, cro, interventions, actes, sejours, patients, cfg, bloc)
  log_msg("Poses : ", nrow(res$poses), " (", paste(names(table(res$poses$STATUT_POSE)),
          table(res$poses$STATUT_POSE), sep = " = ", collapse = ", "), ")")

  etape("Controles", 90)
  ctl <- controles(res, cro, actes, inclusion, cfg, nb_opposition)

  compl <- completude(res$poses)
  cles <- c("DATE_POSE", "AGE_POSE", "DP_RSS", "GHM", "ACTE_CLASSANT_PRINCIPAL", "LIBELLE_ACTE_PRINCIPAL",
            "ID_ENTREPOT_CRO", "INDICATION", "TYPE_INTERVENTION_CRO", "LOT_CRO", "AUTRES_DMI_CRO", "ANTIBIOTIQUES_CRO")
  k <- compl |> filter(COLONNE %in% cles)
  if (nrow(k)) log_msg("Completude : ", paste0(k$COLONNE, " ", k$PCT_REMPLI, "%", collapse = ", "))
  if (nrow(res$poses) && "CONFIANCE_LOT" %in% names(res$poses))
    log_msg("Confiance du lot : ", paste(names(table(res$poses$CONFIANCE_LOT)), table(res$poses$CONFIANCE_LOT),
                                         sep = " = ", collapse = ", "))

  etape("Export", 95)
  grille <- if (!is.null(cfg$grille)) GRILLES[[cfg$grille]](res$poses, cfg, if (!is.null(bloc)) bloc$articles)
  if (!is.null(grille)) log_msg("Grille ", cfg$grille, " : ", nrow(grille), " poses preremplies")

  tables <- list(
    grille        = grille,
    completude    = compl,
    poses         = res$poses,
    actes_pose    = res$actes_pose,
    sejours       = res$sejours,
    rss           = res$rss,
    lpp           = lpp,
    interventions = interventions,
    actes         = actes,
    documents     = cro$documents,
    autres_documents = autres$documents,
    types_documents  = autres$types,
    materiel      = cro$materiel,
    rubriques     = cro$rubriques,
    liens_cro     = res$liens_cro,
    controles     = ctl,
    inclusion     = inclusion,
    bloc_interventions = if (!is.null(bloc)) bloc$interventions else NULL,
    bloc_articles      = if (!is.null(bloc)) bloc$articles |>
                           left_join(bloc$interventions |> select(FSI_ID, IEP, FSI_DATEDEBUT, FSI_ACTE), by = "FSI_ID") |>
                           relocate(IEP, FSI_ID, FSI_DATEDEBUT, FSI_ACTE) else NULL
  )
  tables <- Filter(Negate(is.null), tables)
  meta <- exporter(tables, dossier_job, cfg, ecrire_parquet)

  set_status("Termine", statut = "termine", progression = 100,
             message = paste0(nrow(res$poses), " poses, ", nrow(res$sejours), " sejours"))
  log_msg("Termine en ", meta$duree_s, " s")
  invisible(c(tables, list(dossier = dossier_job, meta = meta)))
}

# ---------------------------------------------------------------------
# Appel en ligne de commande
# ---------------------------------------------------------------------
if (sys.nframe() == 0L) {
  args <- commandArgs(trailingOnly = TRUE)
  i <- match("--config", args)
  if (is.na(i) || i == length(args)) {
    message("Usage : Rscript run_extraction.r --config job.json")
    quit(status = 2)
  }
  ok <- tryCatch({ run_extraction(args[i + 1]); TRUE },
                 error = function(e) {
                   # erreur avant création du dossier du job : statut écrit à côté du fichier de config
                   if (is.null(.moteur$status_file)) {
                     .moteur$status_file <- file.path(dirname(args[i + 1]), "status.json")
                     .moteur$t0 <- Sys.time()
                   }
                   log_msg("ERREUR : ", conditionMessage(e))
                   set_status("Erreur", statut = "erreur", message = conditionMessage(e))
                   FALSE
                 })
  quit(status = if (ok) 0 else 1)
}
