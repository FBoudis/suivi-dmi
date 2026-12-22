# =====================================================================
# 40_poses.r : construction des poses (séjour x date) et enrichissement
#   pose = ligne LPP du dispositif (dédoublonnée) et/ou CRO mentionnant le dispositif
#   -> intervention bloc la plus proche (tolérance), actes, RSS, UF, âge, CRO, lot
# =====================================================================

parcours_uf <- function(uf, debut) {
  uf <- as.character(uf[order(debut)])
  uf <- uf[!is.na(uf)]
  if (!length(uf)) return(NA_character_)
  paste(rle(uf)$values, collapse = " > ")
}

# Regroupe des dates d'un même séjour séparées de moins de 'tol' jours
grappes_dates <- function(d, tol) {
  o <- order(d); g <- integer(length(d)); cur <- 1L; prev <- NA
  for (i in o) {
    if (!is.na(prev) && !is.na(d[i]) && as.numeric(d[i] - prev) > tol) cur <- cur + 1L
    g[i] <- cur; if (!is.na(d[i])) prev <- d[i]
  }
  g
}

# Toutes les catégories d'un tableau categorie / regex reconnues dans chaque clé, séparées par « / »
categories_reconnues <- function(cles, tableau) {
  vapply(cles, function(k) {
    hit <- tableau$categorie[vapply(tableau$regex, \(r) str_detect(k, regex(r, ignore_case = TRUE)), logical(1))]
    if (length(hit)) paste(unique(hit), collapse = " / ") else NA_character_
  }, character(1), USE.NAMES = FALSE)
}

construire_poses <- function(inclusion, lpp, cro, interventions, actes, sejours, patients, cfg, bloc = NULL) {
  tol   <- cfg$regles$tolerance_jours
  codes <- cfg$dispositif$codes_lpp
  docs  <- cro$documents

  # -------------------------------------------------------------------
  # 1. Poses issues du LPP
  # -------------------------------------------------------------------
  lpp_d <- lpp |>
    filter(CODE_LPP %in% codes) |>
    group_by(IEP, CODE_LPP, DATE_CONSOMMATION) |>
    mutate(N_LIGNES_IDENTIQUES = n()) |>
    ungroup()
  lpp_retenu <- if (isTRUE(cfg$regles$dedoublonner_lpp))
    distinct(lpp_d, IEP, CODE_LPP, DATE_CONSOMMATION, .keep_all = TRUE) else lpp_d

  poses_lpp <- lpp_retenu |>
    group_by(IEP, DATE_POSE = DATE_CONSOMMATION) |>
    summarise(
      CODES_LPP       = paste(sort(unique(CODE_LPP)), collapse = ", "),
      LIB_LPP         = first(LIB_LPP),
      NB_LIGNES_LPP   = sum(N_LIGNES_IDENTIQUES[!duplicated(paste(CODE_LPP))]),
      NB_LIGNES_LPP_RETENUES = n(),
      QTE_LPP         = sum(QTE_LPP, na.rm = TRUE),
      PRIX_ACHAT_LPP  = sum(PRIX_ACHAT, na.rm = TRUE),
      PRIX_VENTE_LPP  = sum(PRIX_VENTE, na.rm = TRUE),
      DOUBLON_LPP     = any(N_LIGNES_IDENTIQUES > 1),
      .groups = "drop"
    ) |>
    mutate(SOURCE_LPP = TRUE)

  # -------------------------------------------------------------------
  # 1 bis. Bloc (HMBloc), source n° 1 : une pose par séjour et par jour où le dispositif a été tracé.
  #        Les poses LPP à ± tolérance d'une pose bloc y sont rattachées (contrôle de facturation).
  # -------------------------------------------------------------------
  bloc_i <- if (!is.null(bloc)) bloc$interventions else NULL
  bloc_a <- if (!is.null(bloc)) bloc$articles else NULL
  poses_bloc <- if (!is.null(bloc_a) && any(bloc_a$ROLE == "Dispositif")) {
    bloc_a |> filter(ROLE == "Dispositif") |>
      inner_join(bloc_i |> select(FSI_ID, IEP, DATE_POSE = FSI_DATEDEBUT), by = "FSI_ID") |>
      filter(!is.na(IEP), !is.na(DATE_POSE)) |>
      group_by(IEP, DATE_POSE) |>
      summarise(FSI_ID_POSE = first(FSI_ID), .groups = "drop") |>
      mutate(SOURCE_BLOC = TRUE)
  } else tibble(IEP = character(0), DATE_POSE = as.Date(character(0)), FSI_ID_POSE = character(0), SOURCE_BLOC = logical(0))

  if (nrow(poses_bloc)) {
    lpp_m <- rapprocher_dates(poses_lpp, poses_bloc |> select(IEP, DATE_POSE_BLOC = DATE_POSE),
                              "DATE_POSE", "DATE_POSE_BLOC", tol, "ECART_LPP_BLOC")
    lpp_agg <- lpp_m |> filter(!is.na(DATE_POSE_BLOC)) |>
      group_by(IEP, DATE_POSE = DATE_POSE_BLOC) |>
      summarise(CODES_LPP = paste(sort(unique(unlist(str_split(CODES_LPP, ", ")))), collapse = ", "),
                LIB_LPP = first(LIB_LPP), NB_LIGNES_LPP = sum(NB_LIGNES_LPP), NB_LIGNES_LPP_RETENUES = sum(NB_LIGNES_LPP_RETENUES),
                QTE_LPP = sum(QTE_LPP), PRIX_ACHAT_LPP = sum(PRIX_ACHAT_LPP), PRIX_VENTE_LPP = sum(PRIX_VENTE_LPP),
                DOUBLON_LPP = any(DOUBLON_LPP), DATE_LPP = min(DATE_POSE), .groups = "drop") |>
      mutate(SOURCE_LPP = TRUE)
    poses_lpp <- bind_rows(
      poses_bloc |> left_join(lpp_agg, by = c("IEP", "DATE_POSE")) |> mutate(SOURCE_LPP = coalesce(SOURCE_LPP, FALSE)),
      lpp_m |> filter(is.na(DATE_POSE_BLOC)) |> select(-DATE_POSE_BLOC, -ECART_LPP_BLOC) |>
        mutate(DATE_LPP = DATE_POSE, SOURCE_BLOC = FALSE))
  } else {
    poses_lpp <- poses_lpp |> mutate(DATE_LPP = DATE_POSE, SOURCE_BLOC = FALSE, FSI_ID_POSE = NA_character_)
  }

  # -------------------------------------------------------------------
  # 2. CRO mentionnant le dispositif : rattachement aux poses bloc / LPP, sinon nouvelles poses
  # -------------------------------------------------------------------
  cro_cand <- docs |>
    filter(MENTION_DISPOSITIF %in% TRUE) |>
    select(IEP, ID_ENTREPOT, DATE_DOC)

  cro_rattache <- rapprocher_dates(cro_cand, poses_lpp |> select(IEP, DATE_POSE_LPP = DATE_POSE),
                                   "DATE_DOC", "DATE_POSE_LPP", tol, "ECART_CRO_LPP")

  cro_seuls <- cro_rattache |>
    filter(is.na(DATE_POSE_LPP)) |>
    group_by(IEP) |>
    mutate(.g = grappes_dates(DATE_DOC, tol)) |>
    group_by(IEP, .g) |>
    mutate(DATE_POSE = suppressWarnings(min(DATE_DOC, na.rm = TRUE))) |>
    ungroup() |>
    mutate(DATE_POSE = if_else(is.infinite(as.numeric(DATE_POSE)), as.Date(NA), DATE_POSE)) |>
    select(-.g)

  poses_cro <- cro_seuls |>
    distinct(IEP, DATE_POSE) |>
    mutate(SOURCE_LPP = FALSE, SOURCE_BLOC = FALSE)

  liens_mention <- bind_rows(
    cro_rattache |> filter(!is.na(DATE_POSE_LPP)) |> transmute(IEP, ID_ENTREPOT, DATE_DOC, DATE_POSE = DATE_POSE_LPP),
    cro_seuls |> transmute(IEP, ID_ENTREPOT, DATE_DOC, DATE_POSE)
  )

  # -------------------------------------------------------------------
  # 3. Séjours de la liste sans pose repérée
  # -------------------------------------------------------------------
  poses <- bind_rows(poses_lpp, poses_cro)
  sans_pose <- inclusion |>
    filter(ENTREE_LISTE, !IEP %in% poses$IEP) |>
    transmute(IEP, DATE_POSE = as.Date(NA), SOURCE_LPP = FALSE, SOURCE_BLOC = FALSE)
  poses <- bind_rows(poses, sans_pose) |>
    mutate(DOUBLON_LPP = coalesce(DOUBLON_LPP, FALSE), SOURCE_BLOC = coalesce(SOURCE_BLOC, FALSE),
           POSE_ID = paste0(IEP, "_", if_else(is.na(DATE_POSE), "SANSDATE", format(DATE_POSE, "%Y%m%d"))))

  # Périmètre : poses datées dans la période (les IEP de la liste sont toujours conservés)
  p <- cfg$perimetre
  poses <- poses |>
    left_join(inclusion, by = "IEP") |>
    filter(ENTREE_LISTE %in% TRUE | (!is.na(DATE_POSE) & DATE_POSE >= p$date_debut & DATE_POSE <= p$date_fin))

  liens_mention <- liens_mention |>
    mutate(POSE_ID = paste0(IEP, "_", if_else(is.na(DATE_POSE), "SANSDATE", format(DATE_POSE, "%Y%m%d")))) |>
    filter(POSE_ID %in% poses$POSE_ID)

  # -------------------------------------------------------------------
  # 4. CRO de la pose : CRO mentionnant le dispositif le plus proche, sinon CRO du séjour le plus proche
  # -------------------------------------------------------------------
  cro_principal_mention <- liens_mention |>
    mutate(.ecart = abs(as.numeric(DATE_DOC - DATE_POSE))) |>
    group_by(POSE_ID) |>
    arrange(.ecart, .by_group = TRUE) |>
    summarise(ID_ENTREPOT_CRO = first(ID_ENTREPOT), NB_CRO_MENTION = n_distinct(ID_ENTREPOT), .groups = "drop")

  poses <- poses |> left_join(cro_principal_mention, by = "POSE_ID") |>
    mutate(NB_CRO_MENTION = coalesce(NB_CRO_MENTION, 0L), SOURCE_CRO = NB_CRO_MENTION > 0)

  a_completer <- poses |> filter(is.na(ID_ENTREPOT_CRO), !is.na(DATE_POSE)) |> select(POSE_ID, IEP, DATE_POSE)
  cro_proche <- rapprocher_dates(a_completer, docs |> select(IEP, ID_ENTREPOT_PROCHE = ID_ENTREPOT, DATE_DOC),
                                 "DATE_POSE", "DATE_DOC", tol, "ECART_CRO") |>
    select(POSE_ID, ID_ENTREPOT_PROCHE)
  poses <- poses |>
    left_join(cro_proche, by = "POSE_ID") |>
    mutate(ID_ENTREPOT_CRO = coalesce(ID_ENTREPOT_CRO, ID_ENTREPOT_PROCHE)) |>
    select(-ID_ENTREPOT_PROCHE)

  lots_suivis <- toupper(unlist(cfg$dispositif$lots_suivis))
  # Autres DMI tracés dans le même CRO (boîtier, sondes...) : « libellé (référence) »
  autres_dmi_cro <- if (nrow(cro$materiel)) cro$materiel |>
    filter(!CIBLE) |>
    mutate(DMI = if_else(nzchar(coalesce(LIBELLE_PRODUIT, "")), paste0(LIBELLE_PRODUIT, " (", CODE_PRODUIT, ")"), CODE_PRODUIT)) |>
    group_by(ID_ENTREPOT_CRO = ID_ENTREPOT) |>
    summarise(AUTRES_DMI_CRO = paste(unique(DMI), collapse = " / "),
              NB_AUTRES_DMI_CRO = n_distinct(CODE_PRODUIT), .groups = "drop") else
    tibble(ID_ENTREPOT_CRO = character(0), AUTRES_DMI_CRO = character(0), NB_AUTRES_DMI_CRO = integer(0))
  mat_cible <- cro$materiel
  mat_cible <- if (nrow(mat_cible)) mat_cible |>
    filter(CIBLE) |>
    group_by(ID_ENTREPOT) |>
    summarise(CODE_PRODUIT_CRO = na_if(paste(unique(na.omit(CODE_PRODUIT)), collapse = ", "), ""),
              LIBELLE_PRODUIT_CRO = paste(unique(LIBELLE_PRODUIT[!is.na(LOT) | !is.na(CODE_PRODUIT)]), collapse = " / "),
              LOT_CRO = paste(unique(na.omit(LOT)), collapse = ", "),
              .NB_LOTS = n_distinct(na.omit(LOT)),
              .FORMAT_OK = all(LOT_FORMAT_OK[!is.na(LOT)]),
              .LOT_MEME_LIGNE = any(!is.na(LOT) & !LOT_LIGNE_SUIVANTE),
              .TRACABILITE = any(LIGNE_TRACABILITE %in% TRUE),
              VARIANTES_CRO = na_if(paste(unique(na.omit(VARIANTE_MOT_CLE)), collapse = ", "), ""),
              .groups = "drop") |>
    mutate(LOT_CRO = na_if(LOT_CRO, "")) else
    tibble(ID_ENTREPOT = character(0), CODE_PRODUIT_CRO = character(0), LIBELLE_PRODUIT_CRO = character(0),
           LOT_CRO = character(0), .NB_LOTS = integer(0), .FORMAT_OK = logical(0), .LOT_MEME_LIGNE = logical(0), .TRACABILITE = logical(0),
           VARIANTES_CRO = character(0))

  poses <- poses |>
    left_join(docs |> select(ID_ENTREPOT_CRO = ID_ENTREPOT, TYPE_DOC_CRO = TYPE_DOC, TITRE_CRO = TITRE,
                             DATESIGNATURE_CRO = DATESIGNATURE, DATE_INTERVENTION_CRO,
                             INDICATION, INDICATION_TEXTE, MOTIF_SOURCE, MOTIF_CATEGORIE, ACTE_CRO, TYPE_INTERVENTION_CRO, ANTIBIOTIQUES_CRO,
                             TEMPS_SCOPIE, SONDES_VERIFIEES), by = "ID_ENTREPOT_CRO") |>
    left_join(autres_dmi_cro, by = "ID_ENTREPOT_CRO") |>
    mutate(NB_AUTRES_DMI_CRO = coalesce(NB_AUTRES_DMI_CRO, 0L)) |>
    left_join(mat_cible |> rename(ID_ENTREPOT_CRO = ID_ENTREPOT), by = "ID_ENTREPOT_CRO") |>
    mutate(LOT_RETROUVE = !is.na(LOT_CRO),
           # lot(s) d'intérêt déclaré(s) dans la configuration (ex. R220525)
           LOT_SUIVI = !is.na(LOT_CRO) & vapply(str_split(coalesce(LOT_CRO, ""), ",\\s*"),
                                                \(l) any(toupper(l) %in% lots_suivis), logical(1)),
           # Niveau de confiance du lot, pour l'utilisateur :
           # Fiable     : lot au format attendu (regex_lot), sur la ligne du dispositif, un seul lot
           # A verifier : format inattendu, lot pris sur une ligne suivante, ou plusieurs lots différents
           # Absent     : CRO citant le dispositif, aucun lot lu ; Sans CRO : pas de CRO citant le dispositif
           CONFIANCE_LOT = case_when(
             LOT_RETROUVE & .FORMAT_OK & .LOT_MEME_LIGNE & .NB_LOTS == 1 ~ "Fiable",
             LOT_RETROUVE ~ "A verifier",
             coalesce(SOURCE_CRO, FALSE) ~ "Absent",
             TRUE ~ "Sans CRO citant le dispositif"),
           RAISON_CONFIANCE_LOT = case_when(
             CONFIANCE_LOT == "Fiable" ~ "Lot au format attendu sur la ligne du dispositif",
             CONFIANCE_LOT == "A verifier" ~ str_remove(paste0(
               if_else(!coalesce(.FORMAT_OK, FALSE), " ; format de lot inattendu", ""),
               if_else(!coalesce(.LOT_MEME_LIGNE, FALSE), " ; lot lu sur une ligne suivante", ""),
               if_else(coalesce(.NB_LOTS, 0L) > 1, " ; plusieurs lots differents", "")), "^ ; "),
             CONFIANCE_LOT == "Absent" & coalesce(.TRACABILITE, FALSE) ~ "Ligne de tracabilite du dispositif sans numero de lot",
             CONFIANCE_LOT == "Absent" ~ "Dispositif cite dans le recit seulement, pas de ligne de tracabilite",
             TRUE ~ NA_character_)) |>
    select(-.NB_LOTS, -.FORMAT_OK, -.LOT_MEME_LIGNE, -.TRACABILITE)

  # -------------------------------------------------------------------
  # 5. Intervention bloc la plus proche (à écart égal : celle qui a des actes classants)
  # -------------------------------------------------------------------
  stats_interv <- actes |>
    filter(!is.na(NO_INTERVENTION_CCAM)) |>
    group_by(IEP, NO_INTERVENTION_CCAM) |>
    summarise(NB_ACTES_INTERV = n(), NB_CLASSANTS_INTERV = sum(ACTE_CLASSANT), .groups = "drop")

  interv_sel <- interventions |>
    left_join(stats_interv, by = c("IEP", "NO_INTERVENTION_CCAM")) |>
    mutate(across(c(NB_ACTES_INTERV, NB_CLASSANTS_INTERV), \(x) coalesce(x, 0L))) |>
    arrange(desc(NB_CLASSANTS_INTERV), desc(NB_ACTES_INTERV), ENTREE_EN_SALLE) |>
    # Début / fin d'intervention, sortie de salle, salle, ASA : vides dans CORA (comptage du 21/12/2026,
    # < 1 % de remplissage), non repris dans les poses ; ils restent dans la table interventions.
    select(IEP, DATE_INTERVENTION_J, ID_INTERVENTION, NO_INTERVENTION_CCAM, DATE_INTERVENTION,
           ENTREE_EN_SALLE, TYPE_INTERVENTION, CLASSE_CONTAM, UF_BLOC = UF_EXECUTANTE)

  poses <- rapprocher_dates(poses, interv_sel, "DATE_POSE", "DATE_INTERVENTION_J", tol, "ECART_POSE_INTERVENTION") |>
    select(-DATE_INTERVENTION_J)

  # -------------------------------------------------------------------
  # 6. Actes : par n° d'intervention, sinon actes du séjour le même jour
  # -------------------------------------------------------------------
  cols_actes <- c("IEP", "ID_ACTE", "CODE_ACTE", "LIBELLE_ACTE", "ACTE_CLASSANT", "DATE_ACTE",
                  "NO_INTERVENTION_CCAM", "UF_EXECUTANTE")
  a_interv <- poses |>
    filter(!is.na(NO_INTERVENTION_CCAM)) |>
    select(POSE_ID, IEP, NO_INTERVENTION_CCAM) |>
    inner_join(actes |> select(all_of(cols_actes)), by = c("IEP", "NO_INTERVENTION_CCAM")) |>
    mutate(LIEN_ACTE = "intervention")
  a_jour <- poses |>
    filter(!POSE_ID %in% a_interv$POSE_ID, !is.na(DATE_POSE)) |>
    select(POSE_ID, IEP, DATE_POSE) |>
    inner_join(actes |> select(all_of(cols_actes)), by = c("IEP", "DATE_POSE" = "DATE_ACTE"), keep = FALSE) |>
    mutate(DATE_ACTE = DATE_POSE, LIEN_ACTE = "meme_jour") |>
    select(-DATE_POSE)
  actes_pose <- bind_rows(a_interv, a_jour) |>
    distinct(POSE_ID, ID_ACTE, .keep_all = TRUE) |>
    relocate(POSE_ID, IEP)

  resume_actes <- actes_pose |>
    group_by(POSE_ID) |>
    summarise(
      NB_ACTES         = n(),
      ACTES            = paste(unique(CODE_ACTE), collapse = ", "),
      ACTES_CLASSANTS  = na_if(paste(unique(CODE_ACTE[ACTE_CLASSANT]), collapse = ", "), ""),
      ACTE_CLASSANT_PRINCIPAL = first(CODE_ACTE[ACTE_CLASSANT]),
      LIBELLE_ACTE_PRINCIPAL  = first(LIBELLE_ACTE[ACTE_CLASSANT]),
      LIEN_ACTE        = first(LIEN_ACTE),
      .groups = "drop"
    )
  poses <- poses |> left_join(resume_actes, by = "POSE_ID") |> mutate(NB_ACTES = coalesce(NB_ACTES, 0L))

  # -------------------------------------------------------------------
  # 6 bis. Autres DMI facturés (LPP du séjour, hors codes suivis) à ± tolérance de la pose : libellé LPP
  # -------------------------------------------------------------------
  autres_lpp <- lpp |>
    filter(!CODE_LPP %in% codes, !is.na(DATE_CONSOMMATION)) |>
    distinct(IEP, CODE_LPP, LIB_LPP, DATE_CONSOMMATION) |>
    inner_join(poses |> select(POSE_ID, IEP, DATE_POSE), by = "IEP", relationship = "many-to-many") |>
    filter(abs(as.numeric(difftime(as.Date(DATE_CONSOMMATION), as.Date(DATE_POSE), units = "days"))) <= tol) |>
    mutate(DMI = if_else(is.na(LIB_LPP) | !nzchar(LIB_LPP), CODE_LPP, paste0(str_squish(LIB_LPP), " (", CODE_LPP, ")"))) |>
    group_by(POSE_ID) |>
    summarise(AUTRES_DMI_LPP = paste(unique(DMI), collapse = " / "),
              NB_AUTRES_DMI_LPP = n_distinct(CODE_LPP), .groups = "drop")
  poses <- poses |> left_join(autres_lpp, by = "POSE_ID") |>
    mutate(NB_AUTRES_DMI_LPP = coalesce(NB_AUTRES_DMI_LPP, 0L))

  # -------------------------------------------------------------------
  # 6 ter. Bloc (HMBloc) : intervention de la pose (celle où le dispositif est tracé, sinon la plus proche
  #        du même séjour à ± tolérance) et articles posés pendant cette intervention
  # -------------------------------------------------------------------
  cols_bloc <- c("FSI_ID_RETENU", "ACTE_BLOC", "TYPE_INTERVENTION_BLOC", "TYPE_DISPOSITIF_BLOC", "SEPTICITE_BLOC",
                 "REPRISE_BLOC", "IMC_BLOC", "DUREE_BLOC_MIN", "ECART_POSE_BLOC",
                 "REFERENCE_BLOC", "NB_DISPOSITIF_BLOC", "LOT_BLOC", "ARTICLES_ASSOCIES_BLOC", "NB_ARTICLES_ASSOCIES_BLOC", "AUTRES_ARTICLES_BLOC",
                 "NB_ARTICLES_BLOC", "TOUS_ARTICLES_AVEC_LOT_BLOC")
  if (!is.null(bloc_i) && nrow(bloc_i)) {
    pertinent <- function(a) {
      r <- c(cfg$types_intervention$regex, cfg$types_dispositif$regex)
      if (!length(r)) return(rep(FALSE, length(a)))
      k <- norm_cle(coalesce(a, ""))
      vapply(k, \(x) any(str_detect(x, regex(r, ignore_case = TRUE))), logical(1))
    }
    bp <- bloc_i |>
      inner_join(poses |> select(POSE_ID, IEP, DATE_POSE, FSI_ID_POSE), by = "IEP", relationship = "many-to-many") |>
      mutate(ECART_POSE_BLOC = as.integer(as.Date(FSI_DATEDEBUT) - as.Date(DATE_POSE)),
             .TRACEE = coalesce(FSI_ID == FSI_ID_POSE, FALSE)) |>
      filter(.TRACEE | abs(ECART_POSE_BLOC) <= tol) |>
      mutate(.PERTINENT = pertinent(FSI_ACTE)) |>
      arrange(POSE_ID, desc(.TRACEE), abs(ECART_POSE_BLOC), desc(.PERTINENT)) |>
      distinct(POSE_ID, .keep_all = TRUE) |>
      mutate(
        FSI_ID_RETENU = FSI_ID,
        ACTE_BLOC = FSI_ACTE,
        TYPE_INTERVENTION_BLOC = vapply(FSI_ACTE, \(a) categoriser_motif(a, cfg$types_intervention), character(1)),
        TYPE_DISPOSITIF_BLOC   = vapply(FSI_ACTE, \(a) categoriser_motif(a, cfg$types_dispositif), character(1)),
        SEPTICITE_BLOC = FSI_SEPTICITE,
        REPRISE_BLOC   = FSI_REPRISE,
        IMC_BLOC = {
          t <- if_else(FSI_TAILLE > 3, FSI_TAILLE / 100, FSI_TAILLE)
          i <- round(FSI_POIDS / t^2, 1)
          if_else(is.finite(i) & i >= 10 & i <= 80, i, NA_real_)
        },
        DUREE_BLOC_MIN = {
          d <- as.numeric(difftime(FSI_HFINR, FSI_HDEBUTR, units = "mins"))
          if_else(!is.na(d) & d > 0 & d < 24 * 60, round(d), NA_real_)
        }) |>
      select(POSE_ID, FSI_ID_RETENU, ACTE_BLOC, TYPE_INTERVENTION_BLOC, TYPE_DISPOSITIF_BLOC, SEPTICITE_BLOC,
             REPRISE_BLOC, IMC_BLOC, DUREE_BLOC_MIN, ECART_POSE_BLOC)

    art_resume <- if (!is.null(bloc_a) && nrow(bloc_a)) bloc_a |>
      group_by(FSI_ID_RETENU = FSI_ID) |>
      summarise(
        REFERENCE_BLOC = na_if(paste(unique(na.omit(CATEGORIE_ARTICLE[ROLE == "Dispositif"])), collapse = " / "), ""),
        NB_DISPOSITIF_BLOC = sum(ARTL_QTE[ROLE == "Dispositif"]),
        LOT_BLOC = na_if(paste(unique(na.omit(ARTL_NUMLOT[ROLE == "Dispositif"])), collapse = ", "), ""),
        # catégories reconnues, et libellés bruts de tous les articles autres que le dispositif
        ARTICLES_ASSOCIES_BLOC = na_if(paste(unique(na.omit(CATEGORIE_ARTICLE[ROLE == "Associe"])), collapse = " / "), ""),
        NB_ARTICLES_ASSOCIES_BLOC = sum(ARTL_QTE[ROLE == "Associe"]),
        AUTRES_ARTICLES_BLOC = na_if(paste(unique(na.omit(ART_LIBELLE[ROLE != "Dispositif"])), collapse = " / "), ""),
        NB_ARTICLES_BLOC = n(),
        TOUS_ARTICLES_AVEC_LOT_BLOC = all(!is.na(ARTL_NUMLOT) | !is.na(ARTL_NUMSER)),
        .groups = "drop") else NULL
    if (!is.null(art_resume)) bp <- bp |> left_join(art_resume, by = "FSI_ID_RETENU")
    poses <- poses |> left_join(bp, by = "POSE_ID")
    for (c in setdiff(cols_bloc, names(poses))) poses[[c]] <- NA
  } else {
    for (c in cols_bloc) poses[[c]] <- NA
  }
  poses <- poses |> mutate(across(any_of(c("IMC_BLOC", "DUREE_BLOC_MIN", "REPRISE_BLOC", "NB_DISPOSITIF_BLOC",
                                           "NB_ARTICLES_ASSOCIES_BLOC", "NB_ARTICLES_BLOC")), as.numeric),
                           across(any_of(c("ECART_POSE_BLOC")), as.integer),
                           across(any_of(c("TOUS_ARTICLES_AVEC_LOT_BLOC")), as.logical),
                           across(any_of(setdiff(cols_bloc, c("IMC_BLOC", "DUREE_BLOC_MIN", "REPRISE_BLOC", "NB_DISPOSITIF_BLOC",
                                                             "NB_ARTICLES_ASSOCIES_BLOC", "NB_ARTICLES_BLOC", "ECART_POSE_BLOC",
                                                             "TOUS_ARTICLES_AVEC_LOT_BLOC"))), as.character))

  # -------------------------------------------------------------------
  # 7. RSS contenant la pose (GHM, DP, DR) et UF au moment de la pose
  # -------------------------------------------------------------------
  rss <- sejours |>
    filter(!is.na(RSS)) |>
    distinct(IEP, RSS, GHM, DP_RSS, DR_RSS, DATE_DEBUT_RSS, DATE_FIN_RSS)

  rss_date <- poses |>
    filter(!is.na(DATE_POSE)) |>
    select(POSE_ID, IEP, DATE_POSE) |>
    inner_join(rss, by = "IEP", relationship = "many-to-many") |>
    filter(DATE_POSE >= DATE_DEBUT_RSS, DATE_POSE <= coalesce(DATE_FIN_RSS, DATE_POSE)) |>
    group_by(POSE_ID) |> slice(1) |> ungroup() |>
    transmute(POSE_ID, RSS, RSS_RATTACHEMENT = "date de pose")
  rss_unique <- rss |> group_by(IEP) |> filter(n() == 1) |> ungroup() |>
    transmute(IEP, RSS_U = RSS)

  poses <- poses |>
    left_join(rss_date, by = "POSE_ID") |>
    left_join(rss_unique, by = "IEP") |>
    mutate(RSS_RATTACHEMENT = case_when(!is.na(RSS) ~ RSS_RATTACHEMENT,
                                        !is.na(RSS_U) ~ "RSS unique du sejour",
                                        TRUE ~ "non rattache"),
           RSS = coalesce(RSS, RSS_U)) |>
    select(-RSS_U) |>
    left_join(rss |> select(-IEP), by = "RSS") |>
    mutate(RACINE_GHM = str_sub(GHM, 1, 5), SEVERITE_GHM = str_sub(GHM, 6, 6), CMD = str_sub(GHM, 1, 2))

  uf_pose <- poses |>
    filter(!is.na(DATE_POSE)) |>
    select(POSE_ID, IEP, DATE_POSE) |>
    inner_join(sejours |> distinct(IEP, DATE_DEBUT_MVT, DATE_FIN_MVT, CODE_UNITE), by = "IEP",
               relationship = "many-to-many") |>
    filter(DATE_POSE >= DATE_DEBUT_MVT, DATE_POSE <= coalesce(DATE_FIN_MVT, DATE_POSE)) |>
    group_by(POSE_ID) |> arrange(desc(DATE_DEBUT_MVT), .by_group = TRUE) |> slice(1) |> ungroup() |>
    select(POSE_ID, UF_POSE = CODE_UNITE)
  poses <- poses |> left_join(uf_pose, by = "POSE_ID")

  # -------------------------------------------------------------------
  # 8. Séjour et patient (âge à la pose)
  # -------------------------------------------------------------------
  sej <- sejours |>
    group_by(IEP) |>
    summarise(
      IPP_CORA      = first(na.omit(IPP)),
      DATE_ENTREE   = suppressWarnings(min(DATE_ENTREE, na.rm = TRUE)),
      DATE_SORTIE   = suppressWarnings(max(DATE_SORTIE, na.rm = TRUE)),
      NB_RSS        = n_distinct(RSS, na.rm = TRUE),
      NB_RUM        = n_distinct(RUM, na.rm = TRUE),
      NB_UF         = n_distinct(CODE_UNITE, na.rm = TRUE),
      PARCOURS_UF   = parcours_uf(CODE_UNITE, DATE_DEBUT_MVT),
      .groups = "drop"
    ) |>
    mutate(across(c(DATE_ENTREE, DATE_SORTIE), \(d) if_else(is.infinite(as.numeric(d)), as.Date(NA), d)),
           DUREE_SEJOUR = as.numeric(DATE_SORTIE - DATE_ENTREE))

  poses <- poses |>
    left_join(sej |> select(IEP, IPP_CORA, DATE_ENTREE, DATE_SORTIE, DUREE_SEJOUR), by = "IEP") |>
    left_join(patients |> select(IEP, IPP_EDS = IPP, DATENAIS, SEXE, DATE_DECES), by = "IEP") |>
    mutate(
      IPP = coalesce(IPP_CORA, IPP_EDS),
      .ref = coalesce(DATE_POSE, DATE_ENTREE),
      AGE_POSE = floor(lubridate::time_length(lubridate::interval(DATENAIS, .ref), "years")),
      CLASSE_AGE = cut(AGE_POSE, c(-Inf, 17, 39, 59, 69, 79, Inf),
                       labels = c("<18", "18-39", "40-59", "60-69", "70-79", "80+")) |> as.character(),
      DELAI_ENTREE_POSE = as.numeric(DATE_POSE - DATE_ENTREE),
      ANNEE_POSE = as.integer(format(DATE_POSE, "%Y")),
      MOIS_POSE  = format(DATE_POSE, "%Y-%m")
    ) |>
    select(-.ref, -IPP_CORA, -IPP_EDS)

  # Type d'intervention retenu : libellé du bloc (HMBloc) en priorité, sinon rubrique Actes du CRO
  poses <- poses |>
    mutate(.B = if_else(TYPE_INTERVENTION_BLOC %in% c(NA, "Non categorise"), NA_character_, TYPE_INTERVENTION_BLOC),
           .C = if_else(TYPE_INTERVENTION_CRO %in% c(NA, "Non categorise"), NA_character_, TYPE_INTERVENTION_CRO),
           TYPE_INTERVENTION_POSE = coalesce(.B, .C),
           SOURCE_TYPE_INTERVENTION = case_when(!is.na(.B) ~ "Bloc (HMBloc)", !is.na(.C) ~ "CRO (rubrique Actes)",
                                                TRUE ~ NA_character_)) |>
    select(-.B, -.C)

  # -------------------------------------------------------------------
  # 8 bis. Concordance des sources : bloc (posé) / CRO (documenté) / LPP (facturé)
  # -------------------------------------------------------------------
  lots <- function(x) lapply(str_split(toupper(coalesce(x, "")), ",\\s*"), \(v) sort(unique(v[nzchar(v)])))
  lb <- lots(poses$LOT_BLOC); lc <- lots(poses$LOT_CRO)
  # Référence : le CRO est classé avec les mêmes règles que le bloc (bloc.references), puis comparaison des catégories
  k_cro <- norm_cle(paste(coalesce(poses$CODE_PRODUIT_CRO, ""), coalesce(poses$LIBELLE_PRODUIT_CRO, "")))
  poses$REFERENCE_CRO <- categories_reconnues(k_cro, cfg$bloc$references)
  refs <- function(x) lapply(str_split(coalesce(x, ""), fixed(" / ")), \(v) intersect(v, cfg$bloc$references$categorie))
  comparer <- function(b, c) if (!length(b) && !length(c)) NA_character_ else
    if (!length(c)) "Bloc seul" else if (!length(b)) "CRO seul" else
    if (setequal(b, c)) "Concordant" else if (length(intersect(b, c))) "Partiel" else "Discordant"
  nb_bloc <- suppressWarnings(as.numeric(poses$NB_DISPOSITIF_BLOC)); qte <- suppressWarnings(as.numeric(poses$QTE_LPP))
  poses <- poses |> mutate(
    CONCORDANCE_LOT_BLOC_CRO = as.character(unlist(mapply(comparer, lb, lc))),
    CONCORDANCE_REF_BLOC_CRO = as.character(unlist(mapply(comparer, refs(REFERENCE_BLOC), refs(REFERENCE_CRO)))),
    CONCORDANCE_POSE_FACTURE = case_when(is.na(nb_bloc) & is.na(qte) ~ NA_character_,
                                         is.na(nb_bloc) ~ "Facture, non trace au bloc",
                                         is.na(qte) ~ "Pose au bloc, non facture",
                                         qte == nb_bloc ~ "Facture = pose",
                                         qte > nb_bloc ~ "Facture > pose",
                                         TRUE ~ "Facture < pose"))

  # -------------------------------------------------------------------
  # 9. Statut et sources
  # -------------------------------------------------------------------
  poses <- poses |>
    mutate(
      STATUT_POSE = case_when(
        is.na(DATE_POSE) & !SOURCE_LPP & !SOURCE_CRO & !SOURCE_BLOC ~ "Sejour sans pose reperee",
        SOURCE_LPP & SOURCE_CRO                      ~ "LPP + CRO",
        SOURCE_LPP                                   ~ "LPP sans CRO mentionnant le dispositif",
        SOURCE_CRO                                   ~ "CRO sans LPP",
        SOURCE_BLOC                                  ~ "Bloc seul (ni LPP ni CRO)",
        TRUE                                         ~ "Indetermine"),
      TRACE_BLOC = case_when(SOURCE_BLOC ~ "Trace au bloc", is.na(DATE_POSE) ~ NA_character_,
                             TRUE ~ "Non trace au bloc"),
      SOURCES_POSE = str_remove(paste0(if_else(SOURCE_BLOC, "BLOC+", ""), if_else(SOURCE_LPP, "LPP+", ""), if_else(SOURCE_CRO, "CRO+", ""),
                                       if_else(ENTREE_LISTE %in% TRUE, "LISTE+", "")), "\\+$")
    ) |>
    relocate(POSE_ID, IPP, IEP, DATE_POSE, STATUT_POSE, TRACE_BLOC, SOURCES_POSE, AGE_POSE, CLASSE_AGE, SEXE,
             GHM, RACINE_GHM, DP_RSS, DR_RSS, ACTE_CLASSANT_PRINCIPAL, LIBELLE_ACTE_PRINCIPAL, MOTIF_CATEGORIE,
             LOT_CRO, LOT_SUIVI, CONFIANCE_LOT, RAISON_CONFIANCE_LOT, TYPE_INTERVENTION_POSE, SOURCE_TYPE_INTERVENTION,
             ACTE_BLOC, REFERENCE_BLOC, NB_DISPOSITIF_BLOC, LOT_BLOC, ARTICLES_ASSOCIES_BLOC, NB_ARTICLES_ASSOCIES_BLOC,
             CONCORDANCE_LOT_BLOC_CRO, CONCORDANCE_REF_BLOC_CRO, CONCORDANCE_POSE_FACTURE,
             TYPE_DISPOSITIF_BLOC, TYPE_INTERVENTION_CRO, ACTE_CRO,
             AUTRES_DMI_LPP, AUTRES_DMI_CRO, ANTIBIOTIQUES_CRO, TEMPS_SCOPIE) |>
    arrange(IEP, DATE_POSE)

  # Table séjours (une ligne par IEP de la population)
  autres_dmi <- lpp |>
    filter(!CODE_LPP %in% codes) |>
    group_by(IEP) |>
    summarise(AUTRES_LPP = paste(unique(CODE_LPP), collapse = ", "), .groups = "drop")
  sejours_out <- inclusion |>
    left_join(sej, by = "IEP") |>
    left_join(patients |> select(IEP, IPP_EDS = IPP, DATENAIS, SEXE), by = "IEP") |>
    mutate(IPP = coalesce(IPP_CORA, IPP_EDS), TROUVE_CORA = !is.na(IPP_CORA)) |>
    select(-IPP_CORA, -IPP_EDS) |>
    left_join(poses |> count(IEP, name = "NB_POSES"), by = "IEP") |>
    left_join(docs |> count(IEP, name = "NB_CRO"), by = "IEP") |>
    left_join(autres_dmi, by = "IEP") |>
    mutate(across(c(NB_POSES, NB_CRO), \(x) coalesce(x, 0L))) |>
    relocate(IPP, IEP)

  list(
    poses      = poses,
    actes_pose = actes_pose,
    liens_cro  = liens_mention,
    sejours    = sejours_out,
    rss        = rss,
    lpp_dispositif = lpp_d
  )
}
