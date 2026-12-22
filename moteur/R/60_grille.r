# =====================================================================
# 60_grille.r : préremplissage de la grille d'audit RESOMEDIT (enveloppes antibactériennes résorbables)
# Une ligne par pose, colonnes dans l'ordre de la grille « Grille_recueil_TYRXV1 », valeurs = libellés exacts
# des « Listes déroulantes ». Pour chaque question : la valeur proposée, sa source et, si besoin, la raison
# d'un « A verifier ». Méthode : docs/grille_audit.md. Les questions sans source automatique restent vides.
# =====================================================================

GRILLE_LISTES <- list(
  age = c("moins de 20 ans", "20 - 59 ans", "60 à 69 ans", "70 ans et +"),
  ciblage = c(
    plus_une   = "Plus d'une enveloppe facturée (non conforme à la LPPR )",
    c14_c16    = "Code GHM 05C14 / 05C16 (potentiellement non conforme à la LPPR )",
    c19_k23    = "Code GHM 05C19 / 05K23 (ne permettant pas de préjuger de la conformité à la LPPR)",
    autre      = "Autre code GHM (ne permettant pas de préjuger de la conformité à la LPPR)"),
  reference_sans_taille = "Enveloppe antibac TYRX sans précision de taille ",
  indication = c(
    remplacement = "Procédure_de_remplacement",
    revision     = "Révision",
    upgrade      = "Upgrade",
    primo_crtd   = "Primo implantation de défibrillateur cardiaque triple chambre (CRT-D)",
    hors_lppr    = "Autre :  indication hors LPP dans le cadre d'une implantation d'un stimulateur ou d'un défibrillateur"),
  tous_dmi = c(oui = "Oui pour TOUS les DMI posés",
               non = "Non, il manque au moins 1 carte d'implant ou la description d'au moins 1 DMI dans le document")
)

# Catégorie de type d'intervention (configuration types_intervention) -> indication de la grille
indication_grille <- function(type, dm_associe) {
  t <- coalesce(type, "")
  case_when(
    str_detect(t, ";")                              ~ NA_character_,            # plusieurs types : à vérifier
    t == "Changement de boitier"                    ~ GRILLE_LISTES$indication[["remplacement"]],
    t == "Reprise / revision de loge"               ~ GRILLE_LISTES$indication[["revision"]],
    t == "Upgrade / ajout de sonde"                 ~ GRILLE_LISTES$indication[["upgrade"]],
    t == "Primo-implantation" & coalesce(dm_associe, "") == "Défibrillateur triple chambre"
                                                    ~ GRILLE_LISTES$indication[["primo_crtd"]],
    t == "Primo-implantation"                       ~ GRILLE_LISTES$indication[["hors_lppr"]],
    TRUE                                            ~ NA_character_)
}

# Vérification de l'indication programmée par les articles posés pendant l'intervention
verifier_indication <- function(type, nb_boitiers, nb_sondes) {
  t <- coalesce(type, ""); b <- coalesce(nb_boitiers, 0); s <- coalesce(nb_sondes, 0)
  case_when(
    t == ""                                   ~ "Pas d'intervention programmee rattachee",
    str_detect(t, ";")                        ~ "Plusieurs types d'intervention possibles",
    t == "Non categorise"                     ~ "Intervention programmee non reconnue",
    t == "Changement de boitier" & b == 0     ~ "Changement programme mais aucun boitier trace",
    t == "Changement de boitier" & s > 0      ~ "Changement programme mais sonde posee (upgrade ?)",
    t == "Primo-implantation" & b == 0        ~ "Implantation programmee mais aucun boitier trace",
    t == "Upgrade / ajout de sonde" & s == 0  ~ "Upgrade programme mais aucune sonde tracee",
    t == "Reprise / revision de loge" & b > 0 ~ "Revision programmee mais boitier trace (remplacement ?)",
    t == "Extraction / explantation"          ~ "Extraction : hors liste de la grille",
    TRUE                                      ~ NA_character_)
}

dm_concerne <- function(indication, dm_associe) {
  type <- case_when(str_detect(coalesce(dm_associe, ""), "^Stimulateur") ~ "stimulateur",
                    str_detect(coalesce(dm_associe, ""), "^Défibrillateur (simple|double|triple)") ~ "défibrillateur",
                    TRUE ~ NA_character_)
  ch <- case_when(str_detect(coalesce(dm_associe, ""), "simple") ~ "SC",
                  str_detect(coalesce(dm_associe, ""), "double") ~ "DC",
                  str_detect(coalesce(dm_associe, ""), "triple") ~ "TC", TRUE ~ NA_character_)
  ind <- coalesce(indication, "")
  case_when(
    is.na(type) | is.na(ch) ~ NA_character_,
    ind == GRILLE_LISTES$indication[["remplacement"]] ~ paste0("Procédure de remplacement d'un ", type, " ", ch),
    ind == GRILLE_LISTES$indication[["revision"]]     ~ paste0("Révision d'un ", type, " ", ch),
    ind == GRILLE_LISTES$indication[["upgrade"]]      ~ paste0("Upgrade ", type, " cardiaque ", ch),
    TRUE ~ NA_character_)
}

grille_resomedit_tyrx <- function(poses, cfg, bloc_articles = NULL) {
  if (is.null(poses) || !nrow(poses)) return(tibble())
  # Boîtiers et sondes : groupes « Boitier » et « Sonde » de bloc.articles_associes
  resume <- if (!is.null(bloc_articles) && nrow(bloc_articles)) bloc_articles |>
    group_by(FSI_ID_RETENU = FSI_ID) |>
    summarise(DM_ASSOCIE = na_if(paste(unique(CATEGORIE_ARTICLE[GROUPE_ARTICLE %in% "Boitier"]), collapse = " / "), ""),
              NB_SONDES = sum(ARTL_QTE[GROUPE_ARTICLE %in% "Sonde"]), .groups = "drop") else
    tibble(FSI_ID_RETENU = character(0), DM_ASSOCIE = character(0), NB_SONDES = numeric(0))
  p <- poses |> filter(!is.na(DATE_POSE)) |> left_join(resume, by = "FSI_ID_RETENU")
  col <- function(nm, defaut = NA) if (nm %in% names(p)) p[[nm]] else rep(defaut, nrow(p))

  qte_lpp   <- suppressWarnings(as.numeric(col("QTE_LPP")))
  racine    <- coalesce(col("RACINE_GHM"), "")
  dm        <- col("DM_ASSOCIE")
  type_bloc <- col("TYPE_INTERVENTION_BLOC")
  boitiers  <- ifelse(is.na(dm), 0, str_count(dm, " / ") + 1)
  sondes    <- suppressWarnings(as.numeric(col("NB_SONDES")))
  ref_cro <- col("REFERENCE_CRO")

  ind  <- indication_grille(type_bloc, dm)
  doute <- verifier_indication(type_bloc, boitiers, sondes)
  lot_bloc <- col("LOT_BLOC"); lot_cro <- col("LOT_CRO")

  g <- tibble(
    POSE_ID = p$POSE_ID, IEP = p$IEP,
    `Date de pose` = p$DATE_POSE,
    `Age (ans)` = as.character(cut(col("AGE_POSE"), c(-Inf, 19.999, 59.999, 69.999, Inf),
                                   labels = GRILLE_LISTES$age, right = TRUE)),
    `Ciblage PMSI (si méthode 2)` = case_when(
      !is.na(qte_lpp) & qte_lpp > 1               ~ GRILLE_LISTES$ciblage[["plus_une"]],
      racine %in% c("05C14", "05C16")             ~ GRILLE_LISTES$ciblage[["c14_c16"]],
      racine %in% c("05C19", "05K23")             ~ GRILLE_LISTES$ciblage[["c19_k23"]],
      nzchar(racine)                              ~ GRILLE_LISTES$ciblage[["autre"]],
      TRUE                                        ~ NA_character_),
    `Préciser le GHM codé si recherché` = col("GHM"),
    `Référence enveloppe implantée` = coalesce(col("REFERENCE_BLOC"), ref_cro,
                                               if_else(col("SOURCE_CRO") %in% TRUE | col("SOURCE_LPP") %in% TRUE,
                                                       GRILLE_LISTES$reference_sans_taille, NA_character_)),
    `Référence : source` = case_when(!is.na(col("REFERENCE_BLOC")) ~ "Bloc", !is.na(ref_cro) ~ "CRO",
                                     TRUE ~ NA_character_),
    `DM associé` = dm,
    `Nombre d'enveloppe utilisée par opération` = coalesce(suppressWarnings(as.numeric(col("NB_DISPOSITIF_BLOC"))),
                                                           ifelse(is.na(lot_cro), NA, str_count(lot_cro, ",") + 1)),
    `Une seule enveloppe par opération a été facturée ?` = case_when(is.na(qte_lpp) ~ NA_character_,
                                                                     qte_lpp <= 1 ~ "Oui", TRUE ~ "Non"),
    `Conformité 1` = case_when(is.na(qte_lpp) ~ NA_character_, qte_lpp <= 1 ~ "CONFORME", TRUE ~ "NON CONFORME"),
    `Intervention programmée (bloc)` = col("ACTE_BLOC"),
    `Indication de pose dans la situation à haut risque d'infection` = ind,
    `Indication : à vérifier` = doute,
    `Préciser le DM concerné par la procédure de remplacement, révision ou upgrade le cas échéant` = dm_concerne(ind, dm),
    `Conformité 2` = case_when(!is.na(doute) | is.na(ind) ~ NA_character_,
                               ind == GRILLE_LISTES$indication[["hors_lppr"]] ~ "NON CONFORME",
                               TRUE ~ "CONFORME"),
    `Patient non atteint de LED ?` = NA_character_,                                  # DAS : à venir
    `Absence de plaie contaminée ou infectée au niveau du site opératoire ?` = NA_character_,
    `Septicité (bloc)` = col("SEPTICITE_BLOC"),
    `Données traçabilité renseignées dans le DPI` = case_when(!is.na(lot_bloc) | !is.na(lot_cro) ~ "Oui",
                                                              col("SOURCE_BLOC") %in% TRUE | col("SOURCE_CRO") %in% TRUE ~ "Non",
                                                              TRUE ~ NA_character_),
    `Pour_tous_les_DMI_?` = case_when(col("TOUS_ARTICLES_AVEC_LOT_BLOC") %in% TRUE  ~ GRILLE_LISTES$tous_dmi[["oui"]],
                                      col("TOUS_ARTICLES_AVEC_LOT_BLOC") %in% FALSE ~ GRILLE_LISTES$tous_dmi[["non"]],
                                      TRUE ~ NA_character_),
    `Statut de la pose` = col("STATUT_POSE"),
    `Tracé au bloc` = col("TRACE_BLOC")
  )
  # Conformité globale : seulement si les conformités calculées sont toutes connues
  g |> mutate(`Conformité globale du dossier` = case_when(
    is.na(`Conformité 1`) | is.na(`Conformité 2`) ~ NA_character_,
    `Conformité 1` == "CONFORME" & `Conformité 2` == "CONFORME" ~ "A completer (conformite 3 et tracabilite)",
    TRUE ~ "Non"))
}

# Grilles disponibles (clé « grille » de la configuration). Le moteur n'en produit aucune par défaut.
GRILLES <- list(resomedit_tyrx = grille_resomedit_tyrx)
