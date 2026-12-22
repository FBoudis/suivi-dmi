# =====================================================================
# Faux DBConnect2 + données FICTIVES pour tester le moteur sans base
# (aucune donnée réelle : IEP 9000xx, IPP 8000xx inventés)
# =====================================================================

# Marqueur : le moteur refuse de tourner avec ce faux DBConnect2 hors du test
.MOTEUR_FAUX_DBCONNECT <- TRUE
getOracleConnection <- function(nom) nom
currentDbDisconnect <- function(con) invisible(TRUE)
loadSql <- function(chemin) paste(readLines(chemin, encoding = "UTF-8", warn = FALSE), collapse = "\n")

d  <- function(x) as.POSIXct(x, tz = "")
html_pos <- function(lignes) {
  # pdftohtml : une <p> positionnée par cellule ; lignes = list(list(top, list(c(left, texte))...))
  ps <- unlist(lapply(lignes, function(l) vapply(l$cells, function(c)
    sprintf('<p style="position:absolute;top:%spx;left:%spx;white-space:nowrap" class="ft01">%s</p>', l$top, c[1], c[2]),
    character(1))))
  paste0('<html><head><title>CRO</title></head><body><div id="page1-div" style="position:relative;">',
         paste(ps, collapse = "\n"), '</div></body></html>')
}

doc1 <- html_pos(list(
  list(top = 100, cells = list(c(50, "COMPTE RENDU OP&Eacute;RATOIRE"))),
  list(top = 130, cells = list(c(50, "Date de l'intervention :"), c(260, "12/03/2024"))),
  list(top = 150, cells = list(c(50, "Indication"), c(260, ": Changement de bo&icirc;tier pour usure de pile"))),
  list(top = 170, cells = list(c(50, "Op&eacute;rateur :"), c(260, "Dr X"))),
  list(top = 200, cells = list(c(50, "Mat&eacute;riel implant&eacute; :"))),
  list(top = 220, cells = list(c(50, "1"), c(80, "81414"), c(140, "#TREILLIS LARGE ANTIBACT ABSORB TYRX CMRM6133INT*"), c(420, "CMRM6133INT Lot : R220525"))),
  list(top = 222, cells = list(c(600, "Exp 2027-01"))),
  list(top = 240, cells = list(c(50, "1"), c(80, "70021"), c(140, "Boitier DAI simple chambre DVFB1D4"), c(420, "DVFB1D4 Lot: X99-7"))),
  list(top = 270, cells = list(c(50, "Compte rendu :"), c(260, "Mise en place d'une enveloppe TYRX dans la loge.")))
))

doc2 <- paste0("<html><head></head><body><p>Date : 20/05/2024</p><p>Indication : Primo-implantation pour BAV complet</p>",
               "<table><tr><td>Mat&eacute;riel</td><td>Stimulateur double chambre</td></tr></table></body></html>")

doc3_brut <- paste("COMPTE RENDU OPERATOIRE", "Date : 07/01/2025", "Indication: infection de loge, reprise",
                   "Matériel :", "07/01/2025 | 10:12 | Treillis antibacterien absorbable", "N° de lot : R881201", "Suites simples", sep = "\n")

doc4 <- paste0("<html><head></head><body><p>Date de l'intervention : 02/06/2025</p>",
               "<p>Motif de l'intervention : pr&eacute;vention primaire, cardiopathie isch&eacute;mique</p>",
               "<p>Dispositifs m&eacute;dicaux implantables :</p><p>02/06/2025 | 11:17 | ENVELOPPE ANTIBACTERIENNE - R556601</p>",
               "<p>Enveloppe TYRX positionn&eacute;e autour du bo&icirc;tier.</p><p>Hémostase : soigneuse</p></body></html>")

mock <- list(
  cora_lpp_entree = tibble(IEP = c("900001", "900002", "900002", "900003"), CODE_LPP = "3412370"),
  eds_cro_entree  = tibble(ID_ENTREPOT = c("1001", "1004"), IEP = c("900001", "900004")),
  cora_sejour_rss = tibble(
    IPP = c("800001", "800002", "800002", "800003", "800004"),
    IEP = c("900001", "900002", "900002", "900003", "900004"),
    DATE_ENTREE = d(c("2024-03-11", "2024-05-19", "2024-05-19", "2025-01-06", "2025-06-01")),
    DATE_SORTIE = d(c("2024-03-14", "2024-05-25", "2024-05-25", "2025-01-15", "2025-06-05")),
    RSS = c("R1", "R2a", "R2b", "R3", "R4"),
    GHM = c("05C191", "05K141", "05M092", "05C142", "05C193"),
    DP_RSS = c("Z450", "I442", "I501", "T827", "I255"), DR_RSS = c(NA, NA, NA, NA, "I472"),
    DATE_DEBUT_RSS = d(c("2024-03-11", "2024-05-19", "2024-05-22", "2025-01-06", "2025-06-01")),
    DATE_FIN_RSS   = d(c("2024-03-14", "2024-05-21", "2024-05-25", "2025-01-15", "2025-06-05")),
    RUM = c("R101", "R2a01", "R2b01", "R301", "R401"), CHRONO = 1,
    DATE_DEBUT_MVT = d(c("2024-03-11", "2024-05-19", "2024-05-22", "2025-01-06", "2025-06-01")),
    DATE_FIN_MVT   = d(c("2024-03-14", "2024-05-21", "2024-05-25", "2025-01-15", "2025-06-05")),
    CODE_UNITE = c("2101", "2102", "2150", "2101", "2103")
  ),
  cora_lpp = tibble(
    IEP = c("900001", "900002", "900002", "900002", "900003"),
    ID_LPP = c("L1", "L2", "L3", "L4", "L5"),
    CODE_LPP = c("3412370", "3412370", "3412370", "3140339", "3412370"),
    LIB_LPP = c("ENVELOPPE ANTIBACTERIENNE ... TYRX", "ENVELOPPE ANTIBACTERIENNE ... TYRX", "ENVELOPPE ANTIBACTERIENNE ... TYRX", "AUTRE DMI", "ENVELOPPE ANTIBACTERIENNE ... TYRX"),
    DATE_CONSOMMATION = d(c("2024-03-12", "2024-05-20", "2024-05-20", "2024-05-20", "2025-01-07")),
    HEURE_CONSOMMATION = NA, QTE_LPP = 1, PRIX_ACHAT = 900, PRIX_VENTE = 1000, FACTURABLE = "O",
    UF_LPP = c("2101", "2102", "2102", "2102", "2101")
  ),
  cora_interventions = tibble(
    IEP = c("900001", "900002", "900002", "900003", "900004"),
    ID_INTERVENTION = c("I1", "I2", "I3", "I4", "I5"), NO_INTERVENTION = c("1", "2", "3", "4", "5"),
    NO_INTERVENTION_CCAM = c("5001", "5003", "5002", "5004", "5005"),
    DATE_INTERVENTION = d(c("2024-03-12", "2024-05-20", "2024-05-20", "2025-01-08", "2025-06-02")),
    ENTREE_EN_SALLE = d(c("2024-03-12 08:00", "2024-05-20 07:30", "2024-05-20 13:00", "2025-01-08 09:00", "2025-06-02 10:00")),
    DEBUT_INTERVENTION = d(c("2024-03-12 08:30", "2024-05-20 08:00", "2024-05-20 13:30", "2025-01-08 09:20", "2025-06-02 10:30")),
    FIN_INTERVENTION = d(c("2024-03-12 09:15", "2024-05-20 08:20", "2024-05-20 14:40", "2025-01-08 10:00", "2025-06-02 11:45")),
    SORTIE_EN_SALLE = NA, SALLE = c("S1", "S2", "S1", "S3", "S1"), TYPE_INTERVENTION = "P",
    CLASSE_CONTAM = c("1", "1", "1", "3", "1"), SCORE_ASA = c("3", NA, "2", "3", "2"),
    UF_EXECUTANTE = "2190"
  ),
  cora_ccam_ref = tibble(CODE_ACTE = c("DEKA001 ", "deka002", "DELF014-1", "ZZQK002", "YYYY300"),
                     CLASSANT = c("Y", "Y", "Y", NA, NA),
                     LIBELLE = c("Pose stimulateur (fictif)", "Changement boitier (fictif)", "Pose sonde (fictif)", "Radio (fictif)", "Supplement (fictif)")),
  cora_actes = tibble(
    IEP = c("900001", "900001", "900002", "900003", "900004", "900004"),
    ID_ACTE = c("A1", "A2", "A3", "A4", "A5", "A6"),
    CODE_ACTE = c("DEKA002", "ZZQK002", "DEKA001", "DELF014", "DEKA001", "YYYY300"),
    DATE_ACTE = d(c("2024-03-12", "2024-03-12", "2024-05-20", "2025-01-07", "2025-06-02", "2025-06-02")),
    HEURE_ACTE = NA,
    NO_INTERVENTION_CCAM = c("5001", "5001", "5002", NA, "5005", "5005"),
    PHASE_ACTE = "0", UF_EXECUTANTE = "2190"
  ),
  eds_patients = tibble(IEP = c("900001", "900002", "900003", "900004"), IPP = c("800001", "800002", "800003", "800004"),
                        DATENAIS = d(c("1945-06-01", "1960-01-15", "1938-11-30", "1971-04-02")),
                        SEXE = c("M", "F", "M", "M"), DATE_DECES = NA),
  eds_documents = tibble(
    ID_ENTREPOT = c("1001", "1002", "1003", "1004"),
    IEP = c("900001", "900002", "900003", "900004"), IPP = c("800001", "800002", "800003", "800004"),
    TYPE_DOC = c("CRO_ASIP", "CRO", "CRO_ASIP", "CRO"), TITRE = "CR operatoire", CODE_UF = "2190",
    DATESIGNATURE = d(c("2024-03-13", "2024-05-21", "2025-01-09", "2025-06-04")),
    TEXTE = c("texte brut 1", "texte brut 2", doc3_brut, "texte brut 4"),
    TEXTE_AFFICHAGE = c(doc1, doc2, "/data/ehop/5_tmp/html/123456", doc4)
  ),
  eds_opposition = tibble(IPP = character(0), DATE_OPPOSITION = as.POSIXct(character(0)))
)

# Bloc (HMBloc) fictif
mock$hmbloc_interventions <- tibble::tibble(
  IEP = c("900001", "900001", "900002"), FSI_ID = c("B1", "B2", "B3"),
  FSI_DATEDEBUT = as.POSIXct(c("2024-03-12", "2024-03-12", "2024-05-20"), tz = "Europe/Paris"),
  FSI_HDEBUTR = as.POSIXct(c("2024-03-12 08:30", "2024-03-12 15:00", "2024-05-20 08:00"), tz = "Europe/Paris"),
  FSI_HFINR   = as.POSIXct(c("2024-03-12 09:20", "2024-03-12 15:30", "2024-05-20 08:45"), tz = "Europe/Paris"),
  FSI_SECTEURLIB = "RYTHMOLOGIE",
  FSI_ACTE = c("CHANGEMENT BOITIER DEF", "EEP", "IMPLANTATION PACE DOUBLE"),
  FSI_SEPTICITE = c("1", "1", "1"), FSI_REPRISE = 0, FSI_POIDS = c(80, 80, 60), FSI_TAILLE = c(175, 175, 160))

mock$hmbloc_articles <- tibble::tibble(
  FSI_ID   = c("B1", "B1", "B3", "B3", "B3", "B3"),
  ARTL_OID = paste0("A", 1:6),
  ART_ID   = c("81414", "90001", "81864", "90002", "90003", "90003"),
  ART_LIBELLE = c("#TREILLIS LARGE ANTIBACT ABSORB TYRX CMRM6133INT*", "=DEF. TRIPLE CH GALLANT DF4 CDHFA500Q*",
                  "#TREILLIS MOYEN ANTIBACT ABSORB TYRX CMRM6122INT*", "#PM DBLE CH FA ALIZEA IS1 DR TPM020C*",
                  "#SONDE PM IRM SOLIA S53 377177*", "#SONDE PM IRM SOLIA S53 377177*"),
  ART_FABLIB = "FICTIF",
  ARTL_NUMLOT = c("R220525", "L-BOIT-1", "R990001", "L-BOIT-2", "L-SON-1", NA),
  ARTL_NUMSER = c(NA, "SER1", NA, "SER2", "SER3", "SER4"),
  ARTL_QTE = 1)
getOracleConnectionCustom <- function(base, utilisateur, mdp) paste0("custom_", base)

# Le moteur lit les CRO en deux requêtes (métadonnées puis CLOB)
mock$eds_documents_meta  <- dplyr::select(mock$eds_documents, -TEXTE, -TEXTE_AFFICHAGE)
mock$eds_documents_texte <- dplyr::select(mock$eds_documents, ID_ENTREPOT, TEXTE, TEXTE_AFFICHAGE)

.appels_sql <- list()

extractData <- function(con, sql, param = NULL, valeurs = NULL) {
  id <- stringr::str_match(sql, "@id: (\\w+)")[1, 2]
  restants <- setdiff(unique(stringr::str_extract_all(sql, ":[A-Z_]+:")[[1]]), param %||% character(0))
  if (length(restants)) stop("Parametres non remplaces dans ", id, " : ", paste(restants, collapse = ", "))
  .appels_sql[[length(.appels_sql) + 1]] <<- list(id = id, con = con, sql = sql, n = length(unlist(valeurs)))
  if (identical(id, "eds_document_morceaux")) {
    colonne <- if (grepl("et.texte c", sql, fixed = TRUE)) "TEXTE" else "TEXTE_AFFICHAGE"
    d <- mock$eds_documents[mock$eds_documents$ID_ENTREPOT %in% unlist(valeurs), ]
    if (!nrow(d) || is.na(d[[colonne]][1])) return(data.frame())
    x <- d[[colonne]][1]; deb <- seq(1, max(1, nchar(x)), by = 1000)
    return(data.frame(ID_ENTREPOT = d$ID_ENTREPOT[1], NUM_MORCEAU = seq_along(deb),
                      MORCEAU = substring(x, deb, pmin(deb + 999, nchar(x)))))
  }
  df <- mock[[id]]
  if (is.null(df)) stop("Pas de donnees fictives pour ", id)
  if (!is.null(param)) {
    v <- unlist(valeurs)
    col <- c(":IEP:" = "IEP", ":CODE_LPP:" = "CODE_LPP", ":IPP:" = "IPP", ":ID_DOC:" = "ID_ENTREPOT")[[param]]
    df <- df[df[[col]] %in% v, ]
  }
  if (id == "cora_lpp_entree") df <- dplyr::distinct(df["IEP"])
  as.data.frame(df)
}
extractData2 <- function(...) stop("extractData2 ne doit pas etre utilise par le moteur")
