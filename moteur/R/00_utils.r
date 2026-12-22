# =====================================================================
# 00_utils.r : journal, statut, configuration, helpers SQL
# =====================================================================

.moteur <- new.env()

`%||%` <- function(a, b) if (is.null(a) || length(a) == 0) b else a

# ---------------------------------------------------------------------
# Journal et statut (lus par l'application pour suivre l'exécution)
# ---------------------------------------------------------------------

log_init <- function(dossier_job) {
  .moteur$log_file    <- file.path(dossier_job, "log.txt")
  .moteur$status_file <- file.path(dossier_job, "status.json")
  .moteur$t0          <- Sys.time()
  writeLines(character(0), .moteur$log_file)
}

log_msg <- function(...) {
  msg <- paste0(format(Sys.time(), "%H:%M:%S"), "  ", paste0(...))
  message(msg)
  if (!is.null(.moteur$log_file)) cat(msg, "\n", file = .moteur$log_file, append = TRUE, sep = "")
}

set_status <- function(etape, statut = "en_cours", progression = NULL, message = NULL) {
  if (is.null(.moteur$status_file)) return(invisible())
  jsonlite::write_json(
    list(
      statut      = statut,
      etape       = etape,
      progression = progression,
      message     = message,
      debut       = format(.moteur$t0, "%Y-%m-%d %H:%M:%S"),
      maj         = format(Sys.time(), "%Y-%m-%d %H:%M:%S")
    ),
    .moteur$status_file, auto_unbox = TRUE, pretty = TRUE, null = "null"
  )
}

etape <- function(nom, progression) {
  log_msg("== ", nom)
  .moteur$etape_courante <- nom
  .moteur$progression_courante <- progression
  set_status(nom, progression = progression)
}

# Avancement à l'intérieur d'une étape longue.
# - Console : une barre de progression interactive (cli) qui se met à jour sur place, sans remplir la console.
# - log.txt et status.json : une ligne environ tous les 5 % (et au moins toutes les 30 s), avec temps restant,
#   pour l'application et pour relire après coup.
fmt_duree <- function(s) if (is.na(s)) "?" else if (s < 90) paste0(round(s), " s") else paste0(round(s / 60, 1), " min")

log_fichier <- function(...) {
  if (is.null(.moteur$log_file)) return(invisible())
  cat(format(Sys.time(), "%H:%M:%S"), "  ", paste0(...), "\n", file = .moteur$log_file, append = TRUE, sep = "")
}

progres_debut <- function(n, quoi) {
  barre <- NULL
  if (interactive() && requireNamespace("cli", quietly = TRUE)) {
    barre <- cli::cli_progress_bar(
      name = quoi, total = n, clear = TRUE, .envir = .moteur,
      format = "{cli::pb_name} {cli::pb_bar} {cli::pb_current}/{cli::pb_total} | {cli::pb_percent} | reste ~{cli::pb_eta}")
  }
  .moteur$pg <- list(n = n, quoi = quoi, t0 = Sys.time(), dernier = Sys.time(), barre = barre,
                     pas = max(1L, as.integer(ceiling(n / 20))))
  log_fichier("  ", quoi, " : 0 / ", n)
}

progres <- function(i) {
  pg <- .moteur$pg
  if (is.null(pg)) return(invisible())
  if (!is.null(pg$barre)) cli::cli_progress_update(id = pg$barre, set = i, .envir = .moteur)
  maintenant <- Sys.time()
  fini <- i >= pg$n
  if (!fini && i %% pg$pas != 0 && difftime(maintenant, pg$dernier, units = "secs") < 30) return(invisible())
  ecoule <- as.numeric(difftime(maintenant, pg$t0, units = "secs"))
  reste <- if (i > 0) ecoule / i * (pg$n - i) else NA
  msg <- paste0(pg$quoi, " : ", i, " / ", pg$n, " (", round(100 * i / pg$n), " %), ecoule ", fmt_duree(ecoule),
                if (!fini) paste0(", reste ~", fmt_duree(reste)) else "")
  log_fichier("  ", msg)
  set_status(.moteur$etape_courante %||% "", progression = .moteur$progression_courante, message = msg)
  .moteur$pg$dernier <- maintenant
  if (fini) {
    if (!is.null(pg$barre)) cli::cli_progress_done(id = pg$barre, .envir = .moteur)
    message(format(Sys.time(), "%H:%M:%S"), "    ", pg$quoi, " : ", pg$n, " en ", fmt_duree(ecoule))
    .moteur$pg <- NULL
  }
  invisible()
}

# ---------------------------------------------------------------------
# Configuration : valeurs par défaut, lecture, validation
# Le fichier JSON est écrit par le formulaire de l'application.
# ---------------------------------------------------------------------

config_defaut <- function() {
  list(
    job_id = NULL,
    dispositif = list(
      nom                = "Dispositif",
      codes_lpp          = character(0),
      codes_produit      = character(0),
      mots_cles          = character(0),
      marqueurs_ligne    = character(0),
      lots_suivis        = character(0),
      tolerance_orthographe = 1L,      # lecture des CRO : mots-clés reconnus à 1 faute près (0 = exact)
      recherche_approchee   = FALSE,   # recherche des CRO : fuzzy Oracle Text sur les mots-clés d'un seul mot
      regex_lot          = "",
      regex_code_produit = "\\b[A-Z]{2,6}\\d[A-Z0-9]{2,}\\b"
    ),
    entree = list(
      iep         = character(0),
      fichier_iep = NULL,
      lpp         = TRUE,
      cro         = TRUE
    ),
    perimetre = list(
      date_debut         = NULL,
      date_fin           = NULL,
      type_doc_regex     = "^CRO",
      exclure_opposition = FALSE
    ),
    regles = list(
      tolerance_jours  = 3,
      dedoublonner_lpp = TRUE
    ),
    motifs = data.frame(categorie = character(0), regex = character(0)),
    types_intervention = data.frame(categorie = character(0), regex = character(0)),
    types_dispositif   = data.frame(categorie = character(0), regex = character(0)),
    # Bloc (HMBloc) : source optionnelle, connexion technique.connexions$bloc
    # articles_associes : autres articles de la même intervention, rangés par catégorie (groupe facultatif)
    bloc = list(actif = FALSE, secteurs = character(0), regex_article = "",
                articles_associes = data.frame(categorie = character(0), regex = character(0), groupe = character(0)),
                references = data.frame(categorie = character(0), regex = character(0))),
    # Autres documents du séjour (hors CRO). mode : "aucun", "comptage" (types et nombres, sans texte), "complet"
    documents = list(mode = "aucun", type_doc_regex = ".",
                     categories = data.frame(categorie = character(0), regex = character(0))),
    grille = NULL,                     # grille d'audit facultative : "resomedit_tyrx"
    antibiotiques = character(0),
    rubriques_cro = NULL,
    technique = list(
      dbconnect_path = "D:/PackagesR/DBConnect2/main.r",
      dossier_sortie = "../03_LIVRABLES/moteur",
      connexions     = list(eds = "eds", cora = "cora"),
      chunk_documents = 50,
      workers         = 1
    )
  )
}

lire_config <- function(chemin) {
  if (!file.exists(chemin)) stop("Fichier de configuration introuvable : ", chemin)
  brut <- jsonlite::fromJSON(chemin, simplifyVector = TRUE)
  # tableaux (data.frame) repris tels quels : modifyList les fusionnerait colonne par colonne
  motifs <- brut$motifs; rubriques <- brut$rubriques_cro; types <- brut$types_intervention
  types_dispo <- brut$types_dispositif
  brut$motifs <- NULL; brut$rubriques_cro <- NULL; brut$types_intervention <- NULL; brut$types_dispositif <- NULL
  bloc_ass <- brut$bloc$articles_associes; bloc_ref <- brut$bloc$references
  if (!is.null(brut$bloc)) { brut$bloc$articles_associes <- NULL; brut$bloc$references <- NULL }
  doc_cat <- brut$documents$categories
  if (!is.null(brut$documents)) brut$documents$categories <- NULL
  if (length(brut$bloc$dm_associe) || length(brut$bloc$regex_sonde))
    stop("bloc.dm_associe et bloc.regex_sonde sont remplaces par bloc.articles_associes ",
         "(categorie, regex, groupe) : voir moteur/README.md.", call. = FALSE)
  cfg  <- utils::modifyList(config_defaut(), brut)
  cfg$motifs <- motifs
  cfg$types_intervention <- if (length(types)) as.data.frame(types) else config_defaut()$types_intervention
  cfg$types_dispositif <- if (length(types_dispo)) as.data.frame(types_dispo) else config_defaut()$types_dispositif
  cfg$bloc$actif    <- isTRUE(cfg$bloc$actif)
  cfg$bloc$secteurs <- str_trim(as.character(unlist(cfg$bloc$secteurs)))
  tab <- function(x) if (is.data.frame(x)) x else if (length(x)) as.data.frame(do.call(rbind, lapply(x, as.data.frame))) else
    data.frame(categorie = character(0), regex = character(0))
  cfg$bloc$articles_associes <- tab(bloc_ass)
  if (is.null(cfg$bloc$articles_associes$groupe)) cfg$bloc$articles_associes$groupe <- rep(NA_character_, nrow(cfg$bloc$articles_associes))
  cfg$bloc$references <- tab(bloc_ref)
  cfg$documents$categories <- tab(doc_cat)
  if (cfg$bloc$actif && is.null(cfg$technique$connexions$bloc))
    stop("bloc.actif = true demande technique.connexions.bloc.", call. = FALSE)
  cfg$antibiotiques <- str_trim(as.character(unlist(cfg$antibiotiques)))
  cfg$rubriques_cro <- rubriques

  # Normalisation des types
  cfg$dispositif$codes_lpp     <- str_trim(as.character(unlist(cfg$dispositif$codes_lpp)))
  cfg$dispositif$codes_produit <- str_trim(as.character(unlist(cfg$dispositif$codes_produit)))
  cfg$dispositif$mots_cles     <- str_trim(as.character(unlist(cfg$dispositif$mots_cles)))
  cfg$dispositif$marqueurs_ligne <- str_trim(as.character(unlist(cfg$dispositif$marqueurs_ligne)))
  cfg$dispositif$lots_suivis   <- toupper(str_trim(as.character(unlist(cfg$dispositif$lots_suivis))))
  cfg$dispositif$regex_lot     <- as.character(cfg$dispositif$regex_lot %||% "")
  cfg$dispositif$tolerance_orthographe <- as.integer(cfg$dispositif$tolerance_orthographe %||% 1L)
  cfg$dispositif$recherche_approchee   <- isTRUE(cfg$dispositif$recherche_approchee)
  # Bloc : par défaut, les articles du dispositif sont ceux dont le libellé contient une référence ou un mot-clé
  cfg$bloc$regex_article <- as.character(cfg$bloc$regex_article %||% "")
  if (!nzchar(cfg$bloc$regex_article)) {
    termes <- unique(unlist(lapply(c(cfg$dispositif$codes_produit, cfg$dispositif$mots_cles), variantes_terme)))
    cfg$bloc$regex_article <- toupper(paste(termes, collapse = "|"))
  }
  if (cfg$bloc$actif && !nzchar(cfg$bloc$regex_article))
    stop("bloc.actif = true demande bloc.regex_article, ou des references / mots-cles du dispositif.", call. = FALSE)
  # Références : par défaut, une catégorie par code produit
  if (!nrow(cfg$bloc$references) && length(cfg$dispositif$codes_produit))
    cfg$bloc$references <- data.frame(categorie = cfg$dispositif$codes_produit,
                                      regex = paste0("\\b", norm_cle(cfg$dispositif$codes_produit)))
  cfg$entree$iep               <- str_trim(as.character(unlist(cfg$entree$iep)))
  cfg$perimetre$date_debut     <- as.Date(cfg$perimetre$date_debut %||% NA)
  cfg$perimetre$date_fin       <- as.Date(cfg$perimetre$date_fin %||% NA)
  cfg$regles$tolerance_jours   <- as.integer(cfg$regles$tolerance_jours)
  cfg$motifs                   <- if (length(cfg$motifs)) as.data.frame(cfg$motifs) else config_defaut()$motifs
  if (is.null(cfg$rubriques_cro)) cfg$rubriques_cro <- dico_rubriques_defaut()
  cfg$rubriques_cro            <- as.data.frame(cfg$rubriques_cro)
  cfg
}

# Un terme accentué est aussi cherché sans accent (« prothèse », « prothese »)
variantes_terme <- function(t) unique(c(t, stri_trans_general(t, "Latin-ASCII")))

regex_valide <- function(x) {
  !inherits(try(grepl(x, "test", perl = TRUE), silent = TRUE), "try-error")
}

valider_config <- function(cfg) {
  err <- character(0)
  d <- cfg$dispositif; e <- cfg$entree; p <- cfg$perimetre

  if (is.na(p$date_debut) || is.na(p$date_fin)) err <- c(err, "Période : date_debut et date_fin obligatoires (AAAA-MM-JJ).")
  else if (p$date_debut > p$date_fin) err <- c(err, "Période : date_debut postérieure à date_fin.")

  bad_lpp <- d$codes_lpp[!str_detect(d$codes_lpp, "^\\d{7}$")]
  if (length(bad_lpp)) err <- c(err, paste0("Codes LPP invalides (7 chiffres attendus) : ", paste(bad_lpp, collapse = ", ")))

  termes <- c(d$codes_produit, d$mots_cles, d$lots_suivis)
  bad_t <- termes[!str_detect(termes, "^[\\p{L}0-9][\\p{L}0-9 '_-]*$")]
  if (length(bad_t)) err <- c(err, paste0("Codes produit / mots-clés / lots : caractères non autorisés dans ", paste(bad_t, collapse = ", ")))

  a_iep <- length(e$iep) > 0 || !is.null(e$fichier_iep)
  a_lpp <- isTRUE(e$lpp) && length(d$codes_lpp) > 0
  a_cro <- isTRUE(e$cro) && length(d$mots_cles) > 0
  if (isTRUE(e$cro) && !length(d$mots_cles)) err <- c(err, "Porte CRO activée sans mot-clé : renseigner dispositif.mots_cles.")
  a_bloc <- isTRUE(cfg$bloc$actif)
  if (!a_iep && !a_lpp && !a_cro && !a_bloc) err <- c(err, "Aucune porte d'entrée exploitable : fournir des IEP, des codes LPP, des termes à chercher dans les CRO ou activer le bloc.")
  if (isTRUE(e$lpp) && length(d$codes_lpp) == 0 && !a_iep && !a_cro && !a_bloc) err <- c(err, "Entrée LPP cochée sans code LPP.")
  if (!is.null(e$fichier_iep) && !file.exists(e$fichier_iep)) err <- c(err, paste0("Fichier d'IEP introuvable : ", e$fichier_iep))

  if (!regex_valide(p$type_doc_regex))       err <- c(err, "Expression des types de documents invalide.")
  if (!regex_valide(d$regex_code_produit))   err <- c(err, "Expression du format de code produit invalide.")
  if (nzchar(d$regex_lot) && !regex_valide(d$regex_lot)) err <- c(err, "Expression du format de lot invalide.")
  for (m in d$marqueurs_ligne) if (!regex_valide(m)) err <- c(err, paste0("Marqueur de ligne invalide : ", m))
  if (is.na(cfg$regles$tolerance_jours) || cfg$regles$tolerance_jours < 0 || cfg$regles$tolerance_jours > 30)
    err <- c(err, "Tolérance pose / intervention : entier entre 0 et 30 attendu.")

  if (nrow(cfg$motifs) > 0) {
    if (!all(c("categorie", "regex") %in% names(cfg$motifs))) err <- c(err, "Motifs : colonnes categorie et regex attendues.")
    else {
      bad_m <- cfg$motifs$categorie[!vapply(cfg$motifs$regex, regex_valide, logical(1))]
      if (length(bad_m)) err <- c(err, paste0("Motifs : expression invalide pour ", paste(bad_m, collapse = ", ")))
    }
  }

  if (!cfg$documents$mode %in% c("aucun", "comptage", "complet"))
    err <- c(err, "documents.mode : aucun, comptage ou complet attendu.")
  if (!regex_valide(cfg$documents$type_doc_regex)) err <- c(err, "documents.type_doc_regex invalide.")
  if (!is.null(cfg$grille) && !cfg$grille %in% names(GRILLES))
    err <- c(err, paste0("Grille inconnue : ", cfg$grille, " (disponibles : ", paste(names(GRILLES), collapse = ", "), ")."))
  for (nom in c("articles_associes", "references")) {
    t <- cfg$bloc[[nom]]
    if (nrow(t) && !all(c("categorie", "regex") %in% names(t))) err <- c(err, paste0("bloc.", nom, " : colonnes categorie et regex attendues."))
    else for (x in t$regex) if (!regex_valide(x)) err <- c(err, paste0("bloc.", nom, " : expression invalide : ", x))
  }

  if (length(err)) stop("Configuration invalide :\n- ", paste(err, collapse = "\n- "), call. = FALSE)
  invisible(TRUE)
}

# ---------------------------------------------------------------------
# Helpers SQL (s'appuient sur DBConnect2 : loadSql, extractData)
# ---------------------------------------------------------------------

sql_date <- function(d) sprintf("to_date('%s', 'YYYY-MM-DD')", format(as.Date(d), "%Y-%m-%d"))
sql_str  <- function(x) paste0("'", str_replace_all(x, "'", "''"), "'")

# Charge un .sql du dossier sql/ du moteur et remplace les paramètres scalaires
# (dates, expressions). Les listes (:IEP:, :CODE_LPP:...) restent gérées par extractData.
charger_sql <- function(nom, ...) {
  sql <- loadSql(file.path(.moteur$dir_sql, paste0(nom, ".sql")))
  params <- list(...)
  for (p in names(params)) sql <- str_replace_all(sql, fixed(p), params[[p]])
  sql
}

normaliser_resultat <- function(df) {
  df <- tibble::as_tibble(df)
  names(df) <- toupper(names(df))
  df
}

# Requête avec liste de valeurs. Le moteur découpe lui-même la liste en paquets
# de TAILLE_LISTE_SQL valeurs (limite Oracle ORA-01795 : 1000 expressions par IN),
# sans dépendre du découpage interne de la version de DBConnect2 chargée.
TAILLE_LISTE_SQL <- 900

# Connexions : le moteur les désigne par leur nom ("eds", "cora") et les garde dans .moteur$cons,
# pour pouvoir rouvrir une connexion cassée (après une « Violation de protocole », la connexion JDBC
# ne répond plus et toutes les requêtes suivantes échouent).
# Une connexion est soit un nom pour getOracleConnection() (« cora », « eds »), soit une fonction et ses arguments :
#   {"fonction": "getOracleConnectionCustom", "arguments": ["eds", "env:HMBLOC_USER", "env:HMBLOC_MDP"]}
# Un argument « env:NOM » est lu dans la variable d'environnement NOM (.Renviron) : aucun identifiant ni mot de
# passe dans la configuration ou dans le dépôt.
ouvrir_connexion <- function(cle) {
  def <- .moteur$noms_con[[cle]]
  .moteur$cons[[cle]] <- if (is.list(def)) {
    args <- lapply(unlist(def$arguments), \(a) {
      if (!startsWith(a, "env:")) return(a)
      v <- Sys.getenv(sub("^env:", "", a))
      if (!nzchar(v)) stop("Variable d'environnement ", sub("^env:", "", a), " absente (a definir dans .Renviron)", call. = FALSE)
      v
    })
    do.call(get(def$fonction, mode = "function"), args)
  } else getOracleConnection(def)
  invisible(.moteur$cons[[cle]])
}
# Après une erreur JDBC, rJava garde l'exception Java en attente : le prochain appel Java (même le
# déchiffrement du mot de passe dans getOracleConnection) la relève. On la purge avant de rouvrir.
purger_java <- function() {
  if (requireNamespace("rJava", quietly = TRUE)) {
    try(rJava::.jcheck(silent = TRUE), silent = TRUE)
    try(rJava::.jclear(), silent = TRUE)
  }
}

reconnecter <- function(cle, essais = 3) {
  log_msg("Reconnexion a la base ", cle)
  purger_java()
  suppressMessages(utils::capture.output(try(currentDbDisconnect(.moteur$cons[[cle]]), silent = TRUE)))
  for (k in seq_len(essais)) {
    purger_java()
    ok <- tryCatch({ suppressMessages(utils::capture.output(ouvrir_connexion(cle))); TRUE },
                   error = function(e) { log_fichier("  reconnexion ", k, "/", essais, " : ", conditionMessage(e)); FALSE })
    if (ok) return(invisible(.moteur$cons[[cle]]))
    Sys.sleep(2 * k)
  }
  stop("Impossible de rouvrir la connexion ", cle, " apres ", essais, " essais (voir log.txt)", call. = FALSE)
}
fermer_connexions <- function() {
  purger_java()
  for (cle in names(.moteur$cons))
    suppressMessages(utils::capture.output(try(currentDbDisconnect(.moteur$cons[[cle]]), silent = TRUE)))
  .moteur$cons <- list()
}
connexion <- function(con) if (is.character(con) && !is.null(.moteur$cons[[con]])) .moteur$cons[[con]] else con

requete <- function(con, sql, param = NULL, valeurs = NULL, chunk = NULL) {
  cle <- if (is.character(con) && !is.null(.moteur$cons[[con]])) con else NULL
  # Exécute une fois ; en cas d'erreur, rouvre la connexion (si connue) et réessaie une fois
  tenter <- function(f) {
    r <- tryCatch(f(connexion(con)), error = function(e) e)
    if (inherits(r, "error")) purger_java()
    if (inherits(r, "error") && !is.null(cle)) {
      log_msg("Erreur SQL (", str_squish(str_sub(conditionMessage(r), 1, 120)), ")")
      reconnecter(cle)
      r <- tryCatch(f(connexion(con)), error = function(e) e)
    }
    r
  }
  if (is.null(param)) {
    r <- tenter(function(cx) extractData(cx, sql))
    if (inherits(r, "error")) stop(r)
    return(normaliser_resultat(r))
  }
  valeurs <- unique(as.character(valeurs[!is.na(valeurs)]))
  if (length(valeurs) == 0) return(NULL)
  taille <- if (is.null(chunk)) TAILLE_LISTE_SQL else min(chunk, TAILLE_LISTE_SQL)
  paquets <- split(valeurs, ceiling(seq_along(valeurs) / taille))
  # Un paquet encore en erreur après reconnexion est recoupé en deux, jusqu'à une valeur ;
  # une valeur seule en erreur est journalisée, ignorée et remontée dans les contrôles.
  executer <- function(v) {
    r <- tenter(function(cx) extractData(cx, sql, param, list(v)))
    if (inherits(r, "error")) {
      if (length(v) == 1) {
        log_msg("ERREUR requete ignoree pour la valeur ", v, " : ", str_squish(str_sub(conditionMessage(r), 1, 120)))
        log_fichier("  detail : ", conditionMessage(r))
        .moteur$valeurs_en_erreur <- c(.moteur$valeurs_en_erreur, v)
        return(list(NULL))
      }
      log_fichier("Paquet de ", length(v), " valeurs toujours en erreur, recoupe en deux")
      moitie <- ceiling(length(v) / 2)
      return(c(executer(v[seq_len(moitie)]), executer(v[-seq_len(moitie)])))
    }
    if (is.null(r) || nrow(r) == 0) return(list(NULL))
    list(normaliser_resultat(r))
  }
  n <- length(paquets)
  if (n > 1) progres_debut(n, paste0("Paquets ", param))
  res <- unlist(lapply(seq_len(n), function(i) {
    r <- executer(paquets[[i]])
    if (n > 1) progres(i)
    r
  }), recursive = FALSE)
  res <- Filter(Negate(is.null), res)
  if (length(res) == 0) return(NULL)
  dplyr::bind_rows(res)
}

# Conversion de dates Oracle (POSIXct / Date / texte) en Date
en_date <- function(x) {
  if (inherits(x, "Date")) return(x)
  if (inherits(x, "POSIXt")) {
    # Jour lu à l'heure de la machine. Si la valeur est minuit dans son propre fuseau mais pas à l'heure de la machine
    # (serveur en UTC, dates de Paris), c'est le jour de son fuseau qui est le bon.
    out <- as.Date(x, tz = "")
    fuseau <- attr(x, "tzone")[1]
    if (length(fuseau) && !is.na(fuseau) && nzchar(fuseau)) {
      minuit <- function(tz) format(x, "%H%M%S", tz = tz) %in% "000000"
      k <- minuit(fuseau) & !minuit("")
      out[k] <- as.Date(x, tz = fuseau)[k]
    }
    return(out)
  }
  x <- as.character(x)
  out <- suppressWarnings(as.Date(x, tryFormats = c("%Y-%m-%d", "%d/%m/%Y"), optional = TRUE))
  out
}

# Date + heure (horaires réels du bloc), fuseau Europe/Paris
en_datetime <- function(x) {
  if (inherits(x, "POSIXt")) return(as.POSIXct(x, tz = "Europe/Paris"))
  if (inherits(x, "Date")) return(as.POSIXct(x, tz = "Europe/Paris"))
  suppressWarnings(as.POSIXct(as.character(x), tz = "Europe/Paris",
                              tryFormats = c("%Y-%m-%d %H:%M:%OS", "%Y-%m-%d %H:%M", "%Y-%m-%d"), optional = TRUE))
}

# Garantit la présence de colonnes (tables vides ou requêtes sans résultat)
assurer_colonnes <- function(df, colonnes) {
  if (is.null(df)) df <- tibble::tibble()
  for (c in names(colonnes)) if (!c %in% names(df)) df[[c]] <- rep(colonnes[[c]], nrow(df))
  df
}

# Rapprochement par IEP et proximité de dates : pour chaque ligne de x,
# la ligne de y la plus proche (|écart| <= tolérance). Renvoie x enrichi.
rapprocher_dates <- function(x, y, date_x, date_y, tol, suffixe_ecart = "ECART_JOURS") {
  if (is.null(y) || nrow(y) == 0 || nrow(x) == 0) {
    # rien à rapprocher : x garde les colonnes de y (vides), attendues par la suite du traitement
    for (col in setdiff(names(y), names(x))) x[[col]] <- rep(y[[col]][NA_integer_], nrow(x))
    return(x |> mutate(!!suffixe_ecart := rep(NA_real_, nrow(x))))
  }
  x <- x |> mutate(.idx = row_number())
  m <- x |>
    select(.idx, IEP, .dx = all_of(date_x)) |>
    filter(!is.na(.dx)) |>
    inner_join(y |> mutate(.dy = .data[[date_y]]) |> filter(!is.na(.dy)),
               by = "IEP", relationship = "many-to-many") |>
    mutate(!!suffixe_ecart := as.numeric(.dy - .dx)) |>
    filter(abs(.data[[suffixe_ecart]]) <= tol) |>
    group_by(.idx) |>
    arrange(abs(.data[[suffixe_ecart]]), .by_group = TRUE) |>
    slice(1) |>
    ungroup() |>
    select(-IEP, -.dx, -.dy)
  x |> left_join(m, by = ".idx") |> select(-.idx)
}
