# =====================================================================
# 50_controles.r : anomalies et points de vigilance (une ligne par constat)
# =====================================================================

controles <- function(res, cro, actes, inclusion, cfg, nb_opposition = 0) {
  tol <- cfg$regles$tolerance_jours
  p <- res$poses
  ctl <- function(df, niveau, controle, detail) {
    if (nrow(df) == 0) return(NULL)
    col <- function(nm) if (nm %in% names(df)) as.character(df[[nm]]) else NA_character_
    tibble(NIVEAU = niveau, POSE_ID = col("POSE_ID"), IEP = col("IEP"),
           ID_ENTREPOT = coalesce(col("ID_ENTREPOT"), col("ID_ENTREPOT_CRO")),
           CONTROLE = controle, DETAIL = as.character(detail))
  }
  datees <- p |> filter(!is.na(DATE_POSE))

  err <- unique(.moteur$valeurs_en_erreur)
  out <- list(
    ctl(tibble(IEP = err), "requete", "Valeur ignoree apres erreur SQL repetee",
        "Requete en erreur meme seule (voir log.txt) : donnees manquantes pour cette valeur"),
    ctl(p |> filter(DOUBLON_LPP), "pose", "Lignes LPP en double",
        paste0(p$NB_LIGNES_LPP[p$DOUBLON_LPP], " lignes pour ", p$NB_LIGNES_LPP_RETENUES[p$DOUBLON_LPP], " retenue(s)")),
    ctl(p |> filter(STATUT_POSE == "CRO sans LPP"), "pose", "Dispositif cite au CRO sans ligne LPP",
        "Tracabilite ou facturation a verifier"),
    ctl(p |> filter(STATUT_POSE == "LPP sans CRO mentionnant le dispositif"), "pose",
        "LPP sans CRO mentionnant le dispositif",
        if_else(is.na(p$ID_ENTREPOT_CRO[p$STATUT_POSE == "LPP sans CRO mentionnant le dispositif"]),
                "Aucun CRO proche de la date de pose", "CRO proche trouve sans mention du dispositif")),
    ctl(p |> filter(SOURCE_CRO, !LOT_RETROUVE), "pose", "Lot non retrouve dans le CRO", "Extraction code produit -> lot sans resultat"),
    ctl(p |> filter(CONCORDANCE_LOT_BLOC_CRO %in% c("Discordant", "Partiel")), "pose", "Lot bloc / CRO discordant",
        "Le lot trace au bloc differe du lot ecrit dans le CRO"),
    ctl(p |> filter(CONCORDANCE_REF_BLOC_CRO %in% c("Discordant", "Partiel")), "pose", "Reference bloc / CRO discordante",
        "La reference tracee au bloc differe de celle du CRO"),
    ctl(p |> filter(CONCORDANCE_POSE_FACTURE %in% c("Facture > pose", "Facture < pose", "Pose au bloc, non facture")),
        "pose", "Facturation LPP differente de la pose", p$CONCORDANCE_POSE_FACTURE[p$CONCORDANCE_POSE_FACTURE %in%
                                                                                    c("Facture > pose", "Facture < pose", "Pose au bloc, non facture")]),
    ctl(p |> filter(CONFIANCE_LOT == "A verifier"), "pose", "Lot a verifier",
        p$RAISON_CONFIANCE_LOT[p$CONFIANCE_LOT == "A verifier"]),
    ctl(datees |> filter(is.na(ID_INTERVENTION)), "pose", "Aucune intervention bloc rattachee",
        paste0("Pas d'intervention a +/- ", tol, " jour(s) de la pose")),
    ctl(datees |> filter(!is.na(ECART_POSE_INTERVENTION), ECART_POSE_INTERVENTION != 0), "pose",
        "Ecart date de pose / intervention",
        paste0(datees$ECART_POSE_INTERVENTION[!is.na(datees$ECART_POSE_INTERVENTION) & datees$ECART_POSE_INTERVENTION != 0], " jour(s)")),
    ctl(datees |> filter(RSS_RATTACHEMENT == "non rattache"), "pose", "RSS non rattache", "Aucun RSS ne couvre la date de pose"),
    ctl(datees |> filter(NB_ACTES == 0), "pose", "Aucun acte CCAM rattache", "Ni par intervention ni le jour de la pose"),
    ctl(datees |> filter(NB_ACTES > 0, is.na(ACTE_CLASSANT_PRINCIPAL)), "pose", "Aucun acte classant",
        datees$ACTES[datees$NB_ACTES > 0 & is.na(datees$ACTE_CLASSANT_PRINCIPAL)]),
    ctl(res$sejours |> filter(ENTREE_LISTE, !TROUVE_CORA), "sejour", "IEP introuvable dans CORA", "Verifier l'IEP saisi"),
    ctl(res$sejours |> filter(NB_CRO == 0), "sejour", "Aucun CRO dans l'entrepot pour ce sejour",
        paste0("Types de documents : ", cfg$perimetre$type_doc_regex)),
    ctl(cro$documents |> filter(!is.na(ERREUR_ANALYSE)), "document", "Erreur d'analyse du CRO",
        cro$documents$ERREUR_ANALYSE[!is.na(cro$documents$ERREUR_ANALYSE)]),
    ctl(cro$documents |> filter(!is.na(LABELS_INCONNUS), nzchar(LABELS_INCONNUS)), "document",
        "Libelles de rubrique non reconnus", cro$documents$LABELS_INCONNUS[!is.na(cro$documents$LABELS_INCONNUS) & nzchar(cro$documents$LABELS_INCONNUS)])
  )

  # Contrôles globaux
  glob <- list()
  if (nrow(actes) > 0) {
    couv <- mean(!is.na(actes$LIBELLE_ACTE))
    if (couv < 0.5) glob[[length(glob) + 1]] <- tibble(
      NIVEAU = "global", POSE_ID = NA_character_, IEP = NA_character_, ID_ENTREPOT = NA_character_,
      CONTROLE = "Jointure actes / referentiel CCAM faible",
      DETAIL = sprintf("%.0f%% des actes ont un libelle CCAM : indicateur classant peu fiable", 100 * couv))
  }
  if (nb_opposition > 0) glob[[length(glob) + 1]] <- tibble(
    NIVEAU = "global", POSE_ID = NA_character_, IEP = NA_character_, ID_ENTREPOT = NA_character_,
    CONTROLE = "Patients opposes exclus", DETAIL = paste0(nb_opposition, " sejour(s) exclu(s)"))

  bind_rows(c(out, glob)) |>
    assurer_colonnes(list(NIVEAU = NA_character_, POSE_ID = NA_character_, IEP = NA_character_,
                          ID_ENTREPOT = NA_character_, CONTROLE = NA_character_, DETAIL = NA_character_))
}


# ---------------------------------------------------------------------
# Complétude : taux de remplissage de chaque colonne des poses (aucune donnée patient)
# + répartition des niveaux de confiance du lot. Sert à juger la qualité du résultat.
# ---------------------------------------------------------------------
completude <- function(poses) {
  if (is.null(poses) || !nrow(poses)) return(tibble(COLONNE = character(0), N = integer(0),
                                                     N_REMPLI = integer(0), PCT_REMPLI = numeric(0)))
  rempli <- function(x) {
    if (is.logical(x)) return(!is.na(x))
    if (is.character(x)) return(!is.na(x) & nzchar(str_trim(x)))
    !is.na(x)
  }
  tibble(COLONNE = names(poses),
         N = nrow(poses),
         N_REMPLI = vapply(poses, \(x) sum(rempli(x)), integer(1))) |>
    mutate(PCT_REMPLI = round(100 * N_REMPLI / N, 1))
}
