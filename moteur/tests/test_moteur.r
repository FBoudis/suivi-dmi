# Test de bout en bout sur données fictives (sans base Oracle)
#   Rscript moteur/tests/test_moteur.r

dossier_tests <- local({
  arg <- grep("^--file=", commandArgs(FALSE), value = TRUE)
  if (length(arg)) dirname(normalizePath(sub("^--file=", "", arg[1]))) else "moteur/tests"
})
`%||%` <- function(a, b) if (is.null(a) || length(a) == 0) b else a
suppressPackageStartupMessages(library(dplyr))
source(file.path(dossier_tests, "mock_dbconnect.r"), encoding = "utf-8")
source(file.path(dossier_tests, "..", "run_extraction.r"), encoding = "utf-8")

# Écriture : parquet si arrow/nanoparquet disponible, sinon .rds (test uniquement)
if (!requireNamespace("arrow", quietly = TRUE) && !requireNamespace("nanoparquet", quietly = TRUE))
  options(moteur.ecrire_parquet = function(df, chemin) saveRDS(df, sub("\\.parquet$", ".rds", chemin)))

options(moteur.autoriser_faux_dbconnect = TRUE)
sortie <- Sys.getenv("MOTEUR_TEST_SORTIE", file.path(tempdir(), "moteur_test"))
cfg <- jsonlite::fromJSON(file.path(dossier_tests, "..", "config", "tyrx.json"), simplifyVector = FALSE)
cfg$job_id <- "test"
cfg$perimetre$date_debut <- "2023-01-01"; cfg$perimetre$date_fin <- "2026-12-31"   # donnees fictives 2024-2025
cfg$entree$iep <- list("900001", "900099")
cfg$bloc$actif <- TRUE
Sys.setenv(HMBLOC_USER = "fictif", HMBLOC_MDP = "fictif")   # connexion personnalisée lue dans l'environnement
cfg$technique$dossier_sortie <- sortie; cfg$technique$workers <- as.integer(Sys.getenv("MOTEUR_WORKERS", "1"))
chemin <- file.path(tempdir(), "job_test.json")
jsonlite::write_json(cfg, chemin, auto_unbox = TRUE, pretty = TRUE, null = "null")

res <- run_extraction(chemin)

verif <- function(cond, msg) { cat(if (cond) "OK   " else "ECHEC", msg, "\n"); if (!cond) assign("echecs", echecs + 1, envir = globalenv()) }
echecs <- 0
p <- res$poses
pose <- function(iep) p[p$IEP == iep, ]

verif(nrow(p) == 5, "5 lignes de poses (4 poses + 1 IEP de liste introuvable)")
verif(pose("900001")$STATUT_POSE == "LPP + CRO", "900001 : LPP + CRO")
verif(pose("900001")$LOT_CRO == "R220525", "900001 : lot lu dans le HTML positionne (format pharmacie)")
verif(pose("900001")$CODE_PRODUIT_CRO == "CMRM6133INT", "900001 : reference produit TYRX")
verif(grepl("Boitier DAI simple chambre (DVFB1D4)", pose("900001")$AUTRES_DMI_CRO, fixed = TRUE), "900001 : autres DMI du CRO")
verif(res$completude$PCT_REMPLI[res$completude$COLONNE == "IEP"] == 100, "completude calculee")
verif(grepl("AUTRE DMI (3140339)", pose("900002")$AUTRES_DMI_LPP, fixed = TRUE), "900002 : autre DMI facture (LPP du sejour)")
verif(pose("900001")$ACTE_BLOC == "CHANGEMENT BOITIER DEF" && pose("900001")$TYPE_INTERVENTION_POSE == "Changement de boitier" &&
        pose("900001")$SOURCE_TYPE_INTERVENTION == "Bloc (HMBloc)", "900001 : intervention du bloc preferee a l'EEP du meme jour")
verif(grepl("Defibrillateur endocavitaire", pose("900001")$TYPE_DISPOSITIF_BLOC) && !grepl("sous-cutane", pose("900001")$TYPE_DISPOSITIF_BLOC),
      "900001 : type de dispositif (defibrillateur endocavitaire)")
verif(pose("900001")$DUREE_BLOC_MIN == 50 && pose("900001")$IMC_BLOC == 26.1, "900001 : duree reelle et IMC du bloc")
verif(pose("900001")$TRACE_BLOC == "Trace au bloc" && pose("900001")$REFERENCE_BLOC == "Enveloppe antibac TYRX grande taille 7,4 x 8,5 cm cm réf CMRM6133INT" &&
        pose("900001")$LOT_BLOC == "R220525" && pose("900001")$ARTICLES_ASSOCIES_BLOC == "Défibrillateur triple chambre",
      "900001 : tracabilite HMBloc (reference, lot, DM associe)")
verif(pose("900002")$NB_ARTICLES_ASSOCIES_BLOC == 3 && sum(res$bloc_articles$GROUPE_ARTICLE %in% "Sonde") == 2 && !pose("900002")$TOUS_ARTICLES_AVEC_LOT_BLOC %in% FALSE,
      "900002 : sondes comptees, lot ou numero de serie pour chaque article")
verif(pose("900003")$TRACE_BLOC == "Non trace au bloc", "900003 : pose non tracee au bloc")
gr <- function(iep) res$grille[res$grille$IEP == iep, ][1, ]
verif(gr("900001")$`Indication de pose dans la situation à haut risque d'infection` == "Procédure_de_remplacement" &&
        is.na(gr("900001")$`Indication : à vérifier`) && gr("900001")$`Conformité 2` == "CONFORME",
      "grille 900001 : remplacement confirme par les articles (boitier seul), conforme")
verif(gr("900001")$`Préciser le DM concerné par la procédure de remplacement, révision ou upgrade le cas échéant` ==
        "Procédure de remplacement d'un défibrillateur TC", "grille 900001 : DM concerne")
verif(gr("900002")$`Indication de pose dans la situation à haut risque d'infection` ==
        "Autre :  indication hors LPP dans le cadre d'une implantation d'un stimulateur ou d'un défibrillateur" &&
        gr("900002")$`Conformité 2` == "NON CONFORME", "grille 900002 : primo-implantation stimulateur = hors LPPR")
verif(gr("900002")$`Une seule enveloppe par opération a été facturée ?` == "Oui", "grille 900002 : une seule enveloppe facturee (doublon LPP ecarte)")
verif(all(c("Date de pose", "Age (ans)", "Conformité 1", "Conformité globale du dossier") %in% names(res$grille)), "grille : colonnes de la grille RESOMEDIT")
verif(pose("900001")$CONCORDANCE_LOT_BLOC_CRO == "Concordant" && pose("900001")$CONCORDANCE_REF_BLOC_CRO == "Concordant",
      "900001 : lot et taille concordants entre bloc et CRO")
verif(pose("900002")$CONCORDANCE_POSE_FACTURE == "Facture = pose", "900002 : une enveloppe posee, une facturee")
verif(pose("900003")$CONCORDANCE_POSE_FACTURE == "Facture, non trace au bloc", "900003 : facture sans tracabilite bloc")
verif(pose("900001")$LOT_SUIVI && !pose("900003")$LOT_SUIVI, "lot suivi R220525 signale")
verif(pose("900001")$ACTE_CLASSANT_PRINCIPAL == "DEKA002", "900001 : acte classant via n d'intervention")
verif(grepl("Changement de boitier", pose("900001")$MOTIF_CATEGORIE), "900001 : motif categorise")
verif(pose("900001")$AGE_POSE == 78, "900001 : age a la pose")
verif(pose("900002")$DOUBLON_LPP && pose("900002")$NB_LIGNES_LPP == 2, "900002 : doublon LPP detecte")
verif(pose("900002")$STATUT_POSE == "LPP sans CRO mentionnant le dispositif", "900002 : LPP sans mention au CRO")
verif(pose("900002")$ID_INTERVENTION == "I3", "900002 : intervention avec actes classants preferee")
verif(pose("900002")$RSS == "R2a" && pose("900002")$GHM == "05K141", "900002 : RSS couvrant la date de pose")
verif(pose("900003")$LOT_CRO == "R881201", "900003 : lot sur la ligne suivante (texte brut)")
verif(pose("900003")$ECART_POSE_INTERVENTION == 1, "900003 : intervention a J+1")
verif(pose("900001")$CONFIANCE_LOT == "Fiable", "900001 : lot fiable (code + lot meme ligne)")
verif(pose("900003")$CONFIANCE_LOT == "A verifier" && grepl("ligne suivante", pose("900003")$RAISON_CONFIANCE_LOT),
      "900003 : lot a verifier (ligne suivante)")
verif(pose("900002")$CONFIANCE_LOT == "Sans CRO citant le dispositif", "900002 : pas de CRO citant le dispositif")
verif(pose("900003")$LIEN_ACTE == "meme_jour", "900003 : actes par repli meme jour")
verif(pose("900004")$STATUT_POSE == "CRO sans LPP", "900004 : CRO sans LPP")
verif(pose("900004")$DATE_POSE == as.Date("2025-06-02"), "900004 : date de pose = date d'intervention du CRO")
verif(pose("900004")$LOT_CRO == "R556601" && pose("900004")$CONFIANCE_LOT == "Fiable", "900004 : lot sans le mot lot (format R + 6 chiffres)")
verif(pose("900099")$STATUT_POSE == "Sejour sans pose reperee", "900099 : IEP de la liste sans pose")
verif(any(res$controles$CONTROLE == "IEP introuvable dans CORA" & res$controles$IEP == "900099"), "controle IEP introuvable")
verif(any(res$controles$CONTROLE == "Dispositif cite au CRO sans ligne LPP"), "controle CRO sans LPP")
verif(all(c("DVFB1D4", "CMRM6133INT") %in% res$materiel$CODE_PRODUIT), "materiel : tous les produits extraits")
verif(any(res$materiel$LOT[res$materiel$CODE_PRODUIT %in% "DVFB1D4"] %in% "X99-7"), "materiel : lot d'un autre produit")
verif(grepl('<mark class="lot">R220525</mark>', res$documents$HTML_ANNOTE[res$documents$ID_ENTREPOT == "1001"]), "HTML annote : lot surligne")
verif(grepl('<mark class="dispositif">TYRX</mark>', res$documents$HTML_ANNOTE[res$documents$ID_ENTREPOT == "1004"]), "HTML annote : mot-cle surligne")
verif(file.exists(file.path(res$dossier, "status.json")) &&
        jsonlite::fromJSON(file.path(res$dossier, "status.json"))$statut == "termine", "status.json termine")

# Formats réels de lignes TYRX (21/12/2026, dates et numéros fictifs)
cfg_t <- lire_config(file.path(dossier_tests, "..", "config", "tyrx.json"))
lt <- extraire_lignes_dispositif(c(
  "01/02/2023 | 18:35 | Enveloppe tyrex - lot: R123456",
  "03/03/2023 | 09:58 | Enveloppe tyrex - r234567",
  "08/09/2023 | 16:11 | ENVELOPPE ANTIBACTERIENNE - NoR345678",
  "15/02/2023 | 15:19 | Tyrx - Pendant l'examen - LotR456789",
  "05/01/2024 | 09:47 | ENVELOPPE ANTIBACTERIENNE - ]C10123456789012R567890",
  "05/01/2024 | 11:10 | ENVELOPPE ANTIBACTERIENNE",
  "Mise en place d'une enveloppe antibiotique Tyrx.",
  "1 | 81414 | #TREILLIS LARGE ANTIBACT ABSORB TYRX CMRM6133INT* | CMRM6133INT Lot : R220525"), cfg_t$dispositif)
verif(identical(lt$LOT[1:5], c("R123456", "R234567", "R345678", "R456789", "R567890")),
      "lots reels : tyrex, minuscules, NoR, LotR colle, code-barres")
verif(all(is.na(lt$LOT[6:7])), "pas de lot emprunte a la ligne suivante du dispositif")
verif(identical(lt$VARIANTE_MOT_CLE[1:2], c("tyrex", "tyrex")) && lt$REPERE_PAR[1] == "mot-cle approche",
      "tyrex reconnu comme variante de tyrx")
verif(identical(variante_mot_cle("pose d une enveloppe tryx", "tyrx", 1L), "tryx") &&
        is.na(variante_mot_cle("type de boitier", "tyrx", 1L)), "variantes : inversion acceptee, mot voisin refuse")
verif(grepl("fuzzy({tyrx}", requete_texte(c("tyrx", "tyr-x"), TRUE), fixed = TRUE) &&
        grepl("{tyr-x}", requete_texte(c("tyrx", "tyr-x"), TRUE), fixed = TRUE), "recherche approchee : fuzzy sur tyrx, exact sur tyr-x")
lm <- extraire_materiel("Sonde VD : Medtronic CAPSURE Sense 4074 (implantee le 23/03/2010) (PJN2154505)",
                        cfg_t$dispositif$regex_code_produit)
verif(lm$LIBELLE_PRODUIT == "Medtronic CAPSURE Sense 4074", "texte libre : nom du DMI lu avant le numero")
ind <- indication_dans_texte(c("ATCD de BAV en 2010", "Mise en place d'une enveloppe antibiotique Tyrx.",
                                "Changement de boitier pour usure (ERI).", "1 | 81414 | BAV"), exclure = 2L, motifs = cfg_t$motifs)
verif(identical(ind, "Changement de boitier pour usure (ERI)."), "indication dans le texte : hors antecedents, hors ligne du dispositif")
verif(lt$LIGNE_TRACABILITE[6] && !lt$LIGNE_TRACABILITE[7], "tracabilite sans lot vs simple mention dans le recit")

verif(sum(res$types_documents$NB_DOCUMENTS) == 4 && is.null(res$autres_documents), "documents : comptage par type, sans lecture du texte")
verif(pose("900001")$DATE_POSE == as.Date("2024-03-12") && pose("900002")$DATE_POSE == as.Date("2024-05-20"),
      "dates du bloc : jour de Paris, quel que soit le fuseau de la machine")
verif(grepl("Matériel implanté", res$documents$TEXTE_LIGNES[res$documents$ID_ENTREPOT == "1001"]), "texte affiche : accents gardes")
cata <- jsonlite::fromJSON(file.path(dossier_tests, "..", "catalogue.json"))
verif(all(cata$colonne %in% names(p)), "catalogue : chaque element existe dans les poses")

cat("\n", if (echecs == 0) "Tous les tests passent" else paste(echecs, "echec(s)"), "\n")
cat("Sorties :", res$dossier, "\n")
if (echecs > 0) quit(status = 1)
