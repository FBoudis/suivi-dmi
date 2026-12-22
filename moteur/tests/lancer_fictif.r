# Lance le moteur sur les données FICTIVES des tests, pour essayer l'application sans base.
#   Rscript moteur/tests/lancer_fictif.r --config job.json     (appelé par l'application si SUIVI_DMI_FICTIF=1)
args <- commandArgs(trailingOnly = TRUE)
chemin <- args[match("--config", args) + 1]
cfg <- jsonlite::fromJSON(chemin, simplifyVector = FALSE)
`%||%` <- function(a, b) if (is.null(a) || length(a) == 0) b else a
suppressPackageStartupMessages(library(dplyr))
source("moteur/tests/mock_dbconnect.r", encoding = "utf-8")
hanche <- any(grepl("hanche|cotyle", unlist(cfg$dispositif$mots_cles), ignore.case = TRUE))
if (hanche) source("moteur/tests/mock_hanche.r", encoding = "utf-8") else {
  if (!"3412370" %in% unlist(cfg$dispositif$codes_lpp)) stop("Donnees fictives : seulement TYRX et la prothese de hanche.")
  autres <- tibble(ID_ENTREPOT = c("1101", "1102", "1103"), IEP = c("900001", "900001", "900002"), IPP = c("800001", "800001", "800002"),
    TYPE_DOC = c("CR_CONSULT", "LETTRE_LIAISON", "LETTRE_LIAISON"), TITRE = c("Consultation d'anesthesie", "Lettre de sortie", "Lettre de sortie"),
    CODE_UF = "2101", DATESIGNATURE = d(c("2024-03-08", "2024-03-14", "2024-05-25")),
    TEXTE = c("Consultation\nAntécédents : diabète de type 2, sous anticoagulant\nAllergie : aucune",
              "Cher confrère,\nVotre patient a été hospitalisé pour changement de boîtier.\nPas de signe d'infection à la sortie.",
              "Cher confrère,\nPrimo-implantation sans complication."), TEXTE_AFFICHAGE = NA_character_)
  mock$eds_documents <- bind_rows(mock$eds_documents, autres)
  mock$eds_documents_meta <- select(mock$eds_documents, -TEXTE, -TEXTE_AFFICHAGE)
  mock$eds_documents_texte <- select(mock$eds_documents, ID_ENTREPOT, TEXTE, TEXTE_AFFICHAGE)
  extractData_base <- extractData
  extractData <- function(con, sql, param = NULL, valeurs = NULL) {   # le vrai Oracle filtre sur le type de document
    r <- extractData_base(con, sql, param, valeurs)
    m <- stringr::str_match(sql, "regexp_like\\(ee.type_doc, '([^']*)'\\)")[1, 2]
    if (!is.na(m) && "TYPE_DOC" %in% names(r)) r[grepl(m, r$TYPE_DOC), ] else r
  }
}
source("moteur/run_extraction.r", encoding = "utf-8")
options(moteur.autoriser_faux_dbconnect = TRUE)
Sys.setenv(HMBLOC_USER = "fictif", HMBLOC_MDP = "fictif")
# les séjours fictifs datent de 2024 et 2025
cfg$perimetre$date_debut <- "2024-01-01"; cfg$perimetre$date_fin <- "2026-12-31"
tmp <- tempfile(fileext = ".json")
jsonlite::write_json(cfg, tmp, auto_unbox = TRUE, null = "null")
run_extraction(tmp)
