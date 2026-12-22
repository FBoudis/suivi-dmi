# Le moteur sur un dispositif sans rapport avec TYRX : cotyle de hanche FICTIF (codes, références, lots, séjours inventés).
#   Rscript moteur/tests/test_generique.r
# Vérifie que rien ne dépend de TYRX : seul le JSON de configuration change.

dossier_tests <- local({
  arg <- grep("^--file=", commandArgs(FALSE), value = TRUE)
  if (length(arg)) dirname(normalizePath(sub("^--file=", "", arg[1]))) else "moteur/tests"
})
`%||%` <- function(a, b) if (is.null(a) || length(a) == 0) b else a
suppressPackageStartupMessages(library(dplyr))
source(file.path(dossier_tests, "mock_dbconnect.r"), encoding = "utf-8")
source(file.path(dossier_tests, "..", "run_extraction.r"), encoding = "utf-8")
if (!requireNamespace("arrow", quietly = TRUE) && !requireNamespace("nanoparquet", quietly = TRUE))
  options(moteur.ecrire_parquet = function(df, chemin) saveRDS(df, sub("\\.parquet$", ".rds", chemin)))
options(moteur.autoriser_faux_dbconnect = TRUE)
Sys.setenv(HMBLOC_USER = "fictif", HMBLOC_MDP = "fictif")

source(file.path(dossier_tests, "mock_hanche.r"), encoding = "utf-8")

config <- function(...) utils::modifyList(list(
  job_id = "hanche",
  dispositif = list(nom = "Cotyle fictif", codes_lpp = list("0000101"), codes_produit = list("HX-5201", "HX-5204"), mots_cles = list("proth\u00e8se de hanche", "cotyle")),
  perimetre = list(date_debut = "2025-01-01", date_fin = "2025-12-31"),
  bloc = list(actif = TRUE, articles_associes = list(list(categorie = "Tige f\u00e9morale", regex = "\\btige"), list(categorie = "T\u00eate", regex = "\\btete"))),
  documents = list(mode = "complet", categories = list(list(categorie = "Courriers", regex = "lettre"))),
  technique = list(dossier_sortie = file.path(tempdir(), "generique"),
                   connexions = list(eds = "eds", cora = "cora", bloc = list(fonction = "getOracleConnectionCustom", arguments = list("eds", "env:HMBLOC_USER", "env:HMBLOC_MDP"))))), list(...))
ecrire <- function(cfg) { f <- tempfile(fileext = ".json"); jsonlite::write_json(cfg, f, auto_unbox = TRUE, null = "null"); f }

echecs <- 0
verif <- function(cond, msg) { ok <- isTRUE(cond); cat(if (ok) "OK   " else "ECHEC", msg, "\n"); if (!ok) echecs <<- echecs + 1 }
refuse <- function(cfg, motif) tryCatch({ valider_config(lire_config(ecrire(cfg))); FALSE }, error = function(e) grepl(motif, conditionMessage(e)))

res <- run_extraction(ecrire(config()))
p <- res$poses; pose <- function(i) p[p$IEP == iep[i], ]

verif(nrow(p) == 3, "3 poses")
verif(pose(1)$SOURCES_POSE == "BLOC+LPP+CRO" && pose(3)$SOURCES_POSE == "CRO", "sources croisees")
verif(pose(1)$REFERENCE_BLOC == "HX-5201", "references deduites des codes produit")
verif(pose(1)$CONCORDANCE_REF_BLOC_CRO == "Concordant" && pose(2)$CONCORDANCE_REF_BLOC_CRO == "Discordant", "references bloc / CRO comparees")
verif(pose(1)$CONCORDANCE_LOT_BLOC_CRO == "Concordant" && pose(2)$CONCORDANCE_LOT_BLOC_CRO == "Discordant", "lots compares sans format impose")
verif(is.na(pose(3)$LOT_CRO) && pose(3)$CONFIANCE_LOT == "Absent", "CRO sans lot : absent, rien d'invente")
verif(pose(1)$LIBELLE_PRODUIT_CRO == "COTYLE IMPACTE MODELE A HX-5201", "libelle du CRO non tronque")
verif(pose(1)$ARTICLES_ASSOCIES_BLOC == "Tige f\u00e9morale" && pose(2)$ARTICLES_ASSOCIES_BLOC == "T\u00eate", "articles associes par categorie")
verif(grepl("VIS A OS 30MM", pose(1)$AUTRES_ARTICLES_BLOC), "article non reconnu montre avec son libelle")
verif(isFALSE(pose(2)$TOUS_ARTICLES_AVEC_LOT_BLOC), "article sans lot signale")
verif(pose(2)$CONCORDANCE_POSE_FACTURE == "Facture > pose", "facture superieur au pose")
verif(any(res$controles$CONTROLE == "Reference bloc / CRO discordante" & res$controles$IEP == iep[2]), "controle de reference")
verif(is.null(res$grille), "pas de grille si elle n'est pas demandee")
verif(nrow(res$autres_documents) == 3 && !any(grepl("^CRO", res$autres_documents$TYPE_DOC)) && nrow(res$documents) == 3, "autres documents lus a part des CRO")
verif(setequal(res$autres_documents$CATEGORIE_DOC, c("Courriers", "CR_CONSULT")), "documents ranges par categorie, sinon type de l'entrepot")
verif(all(grepl('<mark class="dispositif">proth&egrave;se de hanche</mark>', res$autres_documents$HTML_ANNOTE)), "mot-cle accentue surligne dans le HTML")
verif(sum(res$types_documents$NB_DOCUMENTS) == 6, "comptage des types de documents")
verif(grepl("{proth\u00e8se de hanche} OR {prothese de hanche}", requete_texte("proth\u00e8se de hanche"), fixed = TRUE), "recherche avec et sans accent")
txt <- paste(unlist(lapply(res[vapply(res, is.data.frame, logical(1))], \(t) c(names(t), unlist(lapply(t, as.character))))), collapse = " ")
verif(!grepl("tyrx|enveloppe|sonde pm|d.fibrillateur|stimulateur", txt, ignore.case = TRUE), "aucune trace de TYRX dans les sorties")
sql_bloc <- Filter(\(a) a$id == "hmbloc_interventions", .appels_sql)[[1]]$sql
verif(grepl("in ('')", sql_bloc, fixed = TRUE) && grepl("HX-5201", sql_bloc), "bloc sans secteur : recherche par article")

seul <- config(); seul$dispositif$codes_lpp <- NULL; seul$entree <- list(lpp = FALSE, cro = FALSE)
verif(isTRUE(tryCatch(valider_config(lire_config(ecrire(seul))), error = function(e) FALSE)), "bloc accepte comme seule porte d'entree")
verif(refuse(config(grille = "inconnue"), "Grille inconnue"), "grille inconnue refusee")
verif(refuse(config(documents = list(mode = "tout")), "documents.mode"), "mode de documents inconnu refuse")
verif(refuse(config(bloc = list(regex_sonde = "x")), "articles_associes"), "ancienne cle : message clair")

seul$job_id <- "bloc_seul"
rs <- run_extraction(ecrire(seul))
verif(nrow(rs$poses) == 2 && all(rs$poses$SOURCE_BLOC), "lancement avec le bloc seul")
verif(isTRUE(tryCatch(valider_config(lire_config(file.path(dossier_tests, "..", "config", "prothese_hanche.json"))), error = function(e) FALSE)),
      "prereglage prothese de hanche valide")

# Aucun terme propre à TYRX dans le code (hors commentaires et hors grille facultative)
code <- unlist(lapply(setdiff(list.files(file.path(dossier_tests, "..", "R"), full.names = TRUE), file.path(dossier_tests, "..", "R", "60_grille.r")),
                      \(f) sub("#.*$", "", readLines(f, encoding = "UTF-8", warn = FALSE))))
verif(!any(grepl("6133|6122|tyrx|enveloppe|boitier|defibrill", code, ignore.case = TRUE)), "code du moteur sans terme propre a TYRX")

cat("\n", if (echecs == 0) "Tous les tests passent" else paste(echecs, "echec(s)"), "\n")
if (echecs > 0) quit(status = 1)
