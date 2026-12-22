# =====================================================================
# 20_extraction.r : récupération des données pour la population (liste d'IEP)
# =====================================================================

extraire_sejours <- function(con_cora, iep) {
  res <- requete(con_cora, charger_sql("cora_sejour_rss"), ":IEP:", iep)
  res <- assurer_colonnes(res, list(
    IPP = NA_character_, IEP = NA_character_, DATE_ENTREE = as.POSIXct(NA), DATE_SORTIE = as.POSIXct(NA),
    RSS = NA_character_, GHM = NA_character_, DP_RSS = NA_character_, DR_RSS = NA_character_,
    DATE_DEBUT_RSS = as.POSIXct(NA), DATE_FIN_RSS = as.POSIXct(NA), RUM = NA_character_,
    CHRONO = NA_real_, DATE_DEBUT_MVT = as.POSIXct(NA), DATE_FIN_MVT = as.POSIXct(NA), CODE_UNITE = NA_character_
  ))
  res |>
    mutate(across(c(IPP, IEP, RSS, RUM, CODE_UNITE, GHM, DP_RSS, DR_RSS), as.character),
           across(c(DATE_ENTREE, DATE_SORTIE, DATE_DEBUT_RSS, DATE_FIN_RSS, DATE_DEBUT_MVT, DATE_FIN_MVT), en_date))
}

extraire_lpp <- function(con_cora, iep) {
  res <- requete(con_cora, charger_sql("cora_lpp"), ":IEP:", iep)
  res <- assurer_colonnes(res, list(
    IEP = NA_character_, ID_LPP = NA_character_, CODE_LPP = NA_character_, LIB_LPP = NA_character_,
    DATE_CONSOMMATION = as.POSIXct(NA), HEURE_CONSOMMATION = as.POSIXct(NA), QTE_LPP = NA_real_,
    PRIX_ACHAT = NA_real_, PRIX_VENTE = NA_real_, FACTURABLE = NA_character_, UF_LPP = NA_character_
  ))
  res |>
    mutate(across(c(IEP, ID_LPP, CODE_LPP, UF_LPP), as.character),
           DATE_CONSOMMATION = en_date(DATE_CONSOMMATION),
           across(c(QTE_LPP, PRIX_ACHAT, PRIX_VENTE), as.numeric))
}

extraire_interventions <- function(con_cora, iep) {
  res <- requete(con_cora, charger_sql("cora_interventions"), ":IEP:", iep)
  res <- assurer_colonnes(res, list(
    IEP = NA_character_, ID_INTERVENTION = NA_character_, NO_INTERVENTION = NA_character_,
    NO_INTERVENTION_CCAM = NA_character_, DATE_INTERVENTION = as.POSIXct(NA),
    ENTREE_EN_SALLE = as.POSIXct(NA), DEBUT_INTERVENTION = as.POSIXct(NA), FIN_INTERVENTION = as.POSIXct(NA),
    SORTIE_EN_SALLE = as.POSIXct(NA), SALLE = NA_character_, TYPE_INTERVENTION = NA_character_,
    CLASSE_CONTAM = NA_character_, SCORE_ASA = NA_character_, UF_EXECUTANTE = NA_character_
  ))
  res |>
    mutate(across(c(IEP, ID_INTERVENTION, NO_INTERVENTION, NO_INTERVENTION_CCAM, UF_EXECUTANTE), as.character),
           DATE_INTERVENTION_J = en_date(DATE_INTERVENTION))
}

# Clé de jointure CCAM : 7 premiers caractères alphanumériques en majuscules
# (neutralise espaces, suffixes d'activité / phase, casse)
cle_ccam <- function(x) str_sub(str_remove_all(toupper(as.character(x)), "[^A-Z0-9]"), 1, 7)

extraire_actes <- function(con_cora, iep, cdam) {
  res <- requete(con_cora, charger_sql("cora_actes"), ":IEP:", iep)
  res <- assurer_colonnes(res, list(
    IEP = NA_character_, ID_ACTE = NA_character_, CODE_ACTE = NA_character_, DATE_ACTE = as.POSIXct(NA),
    HEURE_ACTE = as.POSIXct(NA), NO_INTERVENTION_CCAM = NA_character_, PHASE_ACTE = NA_character_,
    UF_EXECUTANTE = NA_character_
  ))
  res |>
    mutate(across(c(IEP, ID_ACTE, CODE_ACTE, NO_INTERVENTION_CCAM, UF_EXECUTANTE), as.character),
           DATE_ACTE = en_date(DATE_ACTE),
           CLE_CCAM = cle_ccam(CODE_ACTE)) |>
    # actes CCAM uniquement (4 lettres + 3 chiffres)
    filter(str_detect(CLE_CCAM, "^[A-Z]{4}[0-9]{3}$")) |>
    left_join(cdam, by = "CLE_CCAM") |>
    mutate(ACTE_CLASSANT = coalesce(ACTE_CLASSANT, FALSE))
}

extraire_cdam <- function(con_cora) {
  res <- requete(con_cora, charger_sql("cora_ccam_ref"))
  res <- assurer_colonnes(res, list(CODE_ACTE = NA_character_, CLASSANT = NA_character_, LIBELLE = NA_character_))
  out <- res |>
    mutate(CLE_CCAM = cle_ccam(CODE_ACTE),
           CLASSANT_OUI = toupper(str_trim(coalesce(as.character(CLASSANT), ""))) %in% c("Y", "O", "OUI", "1", "T")) |>
    filter(nzchar(CLE_CCAM)) |>
    group_by(CLE_CCAM) |>
    summarise(LIBELLE_ACTE  = first(na.omit(as.character(LIBELLE))),
              ACTE_CLASSANT = any(CLASSANT_OUI), .groups = "drop")
  log_msg("Référentiel CCAM (CCAM_NV) : ", nrow(out), " codes, dont ", sum(out$ACTE_CLASSANT), " classants")
  out
}

extraire_patients <- function(con_eds, iep) {
  res <- requete(con_eds, charger_sql("eds_patients"), ":IEP:", iep)
  res <- assurer_colonnes(res, list(IEP = NA_character_, IPP = NA_character_, DATENAIS = as.POSIXct(NA),
                                    SEXE = NA_character_, DATE_DECES = as.POSIXct(NA)))
  res |>
    mutate(across(c(IEP, IPP, SEXE), as.character),
           DATENAIS = en_date(DATENAIS), DATE_DECES = en_date(DATE_DECES)) |>
    distinct(IEP, .keep_all = TRUE)
}

extraire_oppositions <- function(con_eds, ipp) {
  res <- requete(con_eds, charger_sql("eds_opposition"), ":IPP:", ipp)
  if (is.null(res) || nrow(res) == 0) return(character(0))
  unique(as.character(res$IPP))
}

extraire_documents <- function(con_eds, iep, cfg) {
  # 1) Métadonnées sans CLOB, par paquets d'IEP (requête légère)
  sql_meta <- charger_sql("eds_documents_meta", ":TYPE_DOC_REGEX:" = sql_str(cfg$perimetre$type_doc_regex))
  meta <- requete(con_eds, sql_meta, ":IEP:", iep)
  meta <- assurer_colonnes(meta, list(
    ID_ENTREPOT = NA_character_, IEP = NA_character_, IPP = NA_character_, TYPE_DOC = NA_character_,
    TITRE = NA_character_, CODE_UF = NA_character_, DATESIGNATURE = as.POSIXct(NA)
  )) |>
    mutate(across(c(ID_ENTREPOT, IEP, IPP, CODE_UF), as.character), DATESIGNATURE = en_date(DATESIGNATURE)) |>
    distinct(ID_ENTREPOT, .keep_all = TRUE)
  log_msg("Documents operatoires : ", nrow(meta), " documents pour ", n_distinct(meta$IEP), " sejours")

  lire_textes(con_eds, meta, cfg)
}

# Autres documents du séjour (tous types sauf ceux déjà lus comme CRO). Le comptage par type ne lit aucun texte.
extraire_autres_documents <- function(con_eds, iep, cfg) {
  if (cfg$documents$mode == "aucun") return(NULL)
  meta <- requete(con_eds, charger_sql("eds_documents_meta", ":TYPE_DOC_REGEX:" = sql_str(cfg$documents$type_doc_regex)), ":IEP:", iep)
  meta <- assurer_colonnes(meta, list(
    ID_ENTREPOT = NA_character_, IEP = NA_character_, IPP = NA_character_, TYPE_DOC = NA_character_,
    TITRE = NA_character_, CODE_UF = NA_character_, DATESIGNATURE = as.POSIXct(NA)
  )) |>
    mutate(across(c(ID_ENTREPOT, IEP, IPP, TYPE_DOC, TITRE, CODE_UF), as.character), DATESIGNATURE = en_date(DATESIGNATURE)) |>
    distinct(ID_ENTREPOT, .keep_all = TRUE)
  types <- meta |>
    mutate(LU_COMME_CRO = str_detect(coalesce(TYPE_DOC, ""), cfg$perimetre$type_doc_regex)) |>
    group_by(TYPE_DOC, LU_COMME_CRO) |>
    summarise(NB_DOCUMENTS = n(), NB_SEJOURS = n_distinct(IEP), .groups = "drop") |>
    arrange(desc(NB_DOCUMENTS))
  log_msg("Documents du sejour : ", nrow(meta), " documents, ", nrow(types), " types pour ", n_distinct(meta$IEP), " sejours")
  for (i in seq_len(min(nrow(types), 40)))
    log_msg("  ", types$TYPE_DOC[i], " : ", types$NB_DOCUMENTS[i], " documents, ", types$NB_SEJOURS[i], " sejours")
  autres <- meta |> filter(!str_detect(coalesce(TYPE_DOC, ""), cfg$perimetre$type_doc_regex)) |>
    mutate(CATEGORIE_DOC = categorie_document(TYPE_DOC, TITRE, cfg))
  list(types = types,
       documents = if (cfg$documents$mode == "complet") lire_textes(con_eds, autres, cfg) else NULL)
}

# Rangement dans l'explorateur : première catégorie reconnue (type puis titre), sinon le type de l'entrepôt
categorie_document <- function(type, titre, cfg) {
  k <- norm_cle(paste(coalesce(type, ""), coalesce(titre, "")))
  coalesce(premiere_categorie(k, cfg$documents$categories), type)
}

# Texte et HTML des documents d'une table de métadonnées
lire_textes <- function(con_eds, meta, cfg) {
  # 2) Texte et HTML (CLOB) par petits paquets de documents
  textes <- requete(con_eds, charger_sql("eds_documents_texte"), ":ID_DOC:", meta$ID_ENTREPOT,
                    chunk = cfg$technique$chunk_documents)
  textes <- assurer_colonnes(textes, list(ID_ENTREPOT = NA_character_, TEXTE = NA_character_,
                                          TEXTE_AFFICHAGE = NA_character_)) |>
    mutate(across(c(ID_ENTREPOT, TEXTE, TEXTE_AFFICHAGE), as.character)) |>
    distinct(ID_ENTREPOT, .keep_all = TRUE)

  # 3) Documents restés en erreur : relecture par morceaux de 1000 caractères
  en_erreur <- intersect(.moteur$valeurs_en_erreur, setdiff(meta$ID_ENTREPOT, textes$ID_ENTREPOT))
  if (length(en_erreur)) {
    log_msg("Relecture par morceaux de ", length(en_erreur), " document(s) en erreur")
    secours <- lapply(en_erreur, lire_document_morceaux, con_eds = con_eds)
    ok <- Filter(Negate(is.null), secours)
    if (length(ok)) {
      textes <- bind_rows(textes, bind_rows(ok))
      .moteur$valeurs_en_erreur <- setdiff(.moteur$valeurs_en_erreur, bind_rows(ok)$ID_ENTREPOT)
    }
    log_msg("  relus : ", length(ok), " / ", length(en_erreur))
  }

  res <- meta |> inner_join(textes, by = "ID_ENTREPOT")
  if (nrow(res) < nrow(meta))
    log_msg("Documents sans texte recupere (pas de texte EDS ou erreur) : ", nrow(meta) - nrow(res))
  res
}


# Lecture d'un document par morceaux (texte brut puis HTML), pour les CLOB qui ne passent pas d'un bloc
lire_document_morceaux <- function(id, con_eds) {
  lire <- function(colonne) {
    sql <- charger_sql("eds_document_morceaux", ":COLONNE:" = colonne)
    m <- tryCatch(extractData(connexion(con_eds), sql, ":ID_DOC:", list(id)), error = function(e) e)
    if (inherits(m, "error")) {
      log_fichier("  morceaux ", colonne, " en erreur pour ", id, " : ", conditionMessage(m))
      if (is.character(con_eds) && !is.null(.moteur$cons[[con_eds]])) reconnecter(con_eds)
      return(NA_character_)
    }
    m <- normaliser_resultat(m)
    if (!nrow(m)) return(NA_character_)
    m <- m[order(as.integer(m$NUM_MORCEAU)), ]
    paste(coalesce(as.character(m$MORCEAU), ""), collapse = "")
  }
  texte <- lire("et.texte")
  html  <- lire("ee.texte_affichage")
  if (is.na(texte) && is.na(html)) return(NULL)
  tibble(ID_ENTREPOT = as.character(id), TEXTE = texte, TEXTE_AFFICHAGE = html)
}


# ---------------------------------------------------------------------
# Bloc (HMBloc) : interventions de la période et des secteurs configurés, une seule requête
# ---------------------------------------------------------------------
extraire_bloc <- function(con_bloc, cfg) {
  scal <- list(":DATE_DEBUT:"    = sql_date(as.Date(cfg$perimetre$date_debut) - cfg$regles$tolerance_jours),
               ":DATE_FIN:"      = sql_date(as.Date(cfg$perimetre$date_fin) + cfg$regles$tolerance_jours),
               ":SECTEURS:"      = if (length(cfg$bloc$secteurs)) paste(sql_str(cfg$bloc$secteurs), collapse = ", ") else "''",
               ":REGEX_ARTICLE:" = sql_str(toupper(cfg$bloc$regex_article)))
  interv <- requete(con_bloc, do.call(charger_sql, c(list("hmbloc_interventions"), scal)))
  interv <- assurer_colonnes(interv, list(IEP = NA_character_, FSI_ID = NA_character_, FSI_DATEDEBUT = as.POSIXct(NA),
                                FSI_HDEBUTR = as.POSIXct(NA), FSI_HFINR = as.POSIXct(NA), FSI_SECTEURLIB = NA_character_,
                                FSI_ACTE = NA_character_, FSI_SEPTICITE = NA_character_, FSI_REPRISE = NA_real_,
                                FSI_POIDS = NA_real_, FSI_TAILLE = NA_real_)) |>
    mutate(across(c(IEP, FSI_ID, FSI_SECTEURLIB, FSI_ACTE, FSI_SEPTICITE), as.character),
           FSI_DATEDEBUT = en_date(FSI_DATEDEBUT),
           across(c(FSI_HDEBUTR, FSI_HFINR), en_datetime),
           across(c(FSI_REPRISE, FSI_POIDS, FSI_TAILLE), \(x) suppressWarnings(as.numeric(x)))) |>
    distinct(FSI_ID, .keep_all = TRUE)

  art <- requete(con_bloc, do.call(charger_sql, c(list("hmbloc_articles"), scal[c(":DATE_DEBUT:", ":DATE_FIN:", ":REGEX_ARTICLE:")])))
  art <- assurer_colonnes(art, list(FSI_ID = NA_character_, ARTL_OID = NA_character_, ART_ID = NA_character_,
                                    ART_LIBELLE = NA_character_, ART_FABLIB = NA_character_, ARTL_NUMLOT = NA_character_,
                                    ARTL_NUMSER = NA_character_, ARTL_QTE = NA_real_)) |>
    mutate(across(c(FSI_ID, ARTL_OID, ART_ID, ART_LIBELLE, ART_FABLIB, ARTL_NUMLOT, ARTL_NUMSER), as.character),
           ARTL_QTE = coalesce(suppressWarnings(as.numeric(ARTL_QTE)), 1)) |>
    distinct(ARTL_OID, .keep_all = TRUE)
  art <- classer_articles(art, cfg)

  log_msg("Bloc (HMBloc) : ", nrow(interv), " interventions (", paste(c(cfg$bloc$secteurs, "tracees"), collapse = " + "),
          "), ", n_distinct(art$FSI_ID[art$ROLE == "Dispositif"]), " avec le dispositif trace, ",
          nrow(art), " articles")
  list(interventions = interv, articles = art)
}

# Première ligne d'un tableau categorie / regex reconnue dans chaque clé (NA si aucune)
premiere_categorie <- function(cles, tableau, colonne = "categorie") {
  out <- rep(NA_character_, length(cles))
  for (i in seq_len(nrow(tableau))) {
    vu <- is.na(out) & str_detect(cles, regex(tableau$regex[i], ignore_case = TRUE))
    out[vu] <- as.character(tableau[[colonne]][i])
  }
  out
}

# Rôle de chaque article tracé : dispositif suivi, article associé (catégorie configurée), autre.
# GROUPE_ARTICLE regroupe des catégories (facultatif, ex. toutes les catégories de boîtiers).
classer_articles <- function(art, cfg) {
  if (!nrow(art)) return(art |> mutate(ROLE = character(0), CATEGORIE_ARTICLE = character(0), GROUPE_ARTICLE = character(0)))
  k <- norm_cle(coalesce(art$ART_LIBELLE, ""))
  ass <- cfg$bloc$articles_associes
  ass$.N <- as.character(seq_len(nrow(ass)))
  n_ass <- as.integer(premiere_categorie(k, ass, ".N"))
  art |> mutate(
    ROLE = case_when(str_detect(toupper(coalesce(ART_LIBELLE, "")), regex(cfg$bloc$regex_article, ignore_case = TRUE)) ~ "Dispositif",
                     !is.na(n_ass) ~ "Associe", TRUE ~ "Autre"),
    # référence non reconnue : le libellé du catalogue, jamais une valeur inventée
    CATEGORIE_ARTICLE = case_when(ROLE == "Dispositif" ~ coalesce(premiere_categorie(k, cfg$bloc$references), ART_LIBELLE),
                                  ROLE == "Associe" ~ as.character(ass$categorie)[n_ass], TRUE ~ NA_character_),
    GROUPE_ARTICLE = if_else(ROLE == "Associe", as.character(ass$groupe)[n_ass], NA_character_))
}
