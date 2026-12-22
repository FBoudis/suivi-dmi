# Données FICTIVES d'une prothèse de hanche (à charger après mock_dbconnect.r) : codes, références, lots, séjours inventés
# --- données fictives : 3 séjours, bloc complet pour deux, le 3e vu par le CRO seulement
cro <- function(date, ref, lot) paste("COMPTE RENDU OPERATOIRE", paste("Date de l'intervention :", date),
  "Indication : coxarthrose invalidante", "Actes : Remplacement total de hanche", "Matériel :",
  paste0("1 | 55501 | COTYLE IMPACTE MODELE A ", ref, if (nzchar(lot)) paste0(" | Lot : ", lot)),
  "Compte rendu :", "Mise en place de la prothèse de hanche.", sep = "\n")
iep <- c("910001", "910002", "910003")
j <- c("2025-03-04", "2025-04-08", "2025-05-13")
un <- function(...) tibble(IEP = iep, ...)
mock$eds_cro_entree <- tibble(ID_ENTREPOT = c("2001", "2002", "2003"), IEP = iep)
mock$cora_lpp_entree <- tibble(IEP = iep[1:2], CODE_LPP = "0000101")
mock$cora_sejour_rss <- un(IPP = paste0("81000", 1:3), DATE_ENTREE = d(j) - 86400, DATE_SORTIE = d(j) + 4 * 86400, RSS = paste0("H", 1:3),
  GHM = "08C481", DP_RSS = "M161", DR_RSS = NA, DATE_DEBUT_RSS = d(j) - 86400, DATE_FIN_RSS = d(j) + 4 * 86400, RUM = paste0("H", 1:3, "01"),
  CHRONO = 1, DATE_DEBUT_MVT = d(j) - 86400, DATE_FIN_MVT = d(j) + 4 * 86400, CODE_UNITE = "3101")
mock$cora_lpp <- tibble(IEP = iep[1:2], ID_LPP = c("L1", "L2"), CODE_LPP = "0000101", LIB_LPP = "COTYLE FICTIF", DATE_CONSOMMATION = d(j[1:2]),
  HEURE_CONSOMMATION = NA, QTE_LPP = c(1, 2), PRIX_ACHAT = 1, PRIX_VENTE = 1, FACTURABLE = "O", UF_LPP = NA)
mock$cora_interventions <- mock$cora_interventions[1:3, ] |> mutate(IEP = iep, NO_INTERVENTION_CCAM = paste0("70", 1:3), DATE_INTERVENTION = d(j), ENTREE_EN_SALLE = d(j))
mock$cora_ccam_ref <- tibble(CODE_ACTE = "NEKA020", CLASSANT = "Y", LIBELLE = "Prothese de hanche (fictif)")
mock$cora_actes <- un(ID_ACTE = paste0("H", 1:3), CODE_ACTE = "NEKA020", DATE_ACTE = d(j), HEURE_ACTE = NA, NO_INTERVENTION_CCAM = paste0("70", 1:3), PHASE_ACTE = "0", UF_EXECUTANTE = NA)
mock$eds_patients <- un(IPP = paste0("81000", 1:3), DATENAIS = d("1950-01-01"), SEXE = "F", DATE_DECES = NA)
mock$eds_documents <- bind_rows(
  un(ID_ENTREPOT = c("2001", "2002", "2003"), TYPE_DOC = "CRO", TITRE = "CR operatoire", TEXTE_AFFICHAGE = NA_character_, DATESIGNATURE = d(j),
     TEXTE = c(cro("04/03/2025", "HX-5201", "H71000"), cro("08/04/2025", "HX-5204", "H79999"), cro("13/05/2025", "HX-5201", ""))),
  un(ID_ENTREPOT = c("2101", "2102", "2103"), TYPE_DOC = c("LETTRE_LIAISON", "LETTRE_LIAISON", "CR_CONSULT"), TITRE = c("Sortie", "Sortie", "Anesthesie"),
     TEXTE = "Cher confrere", DATESIGNATURE = d(j) + 86400,
     TEXTE_AFFICHAGE = "<html><head></head><body><p>Pose d'une proth&egrave;se de hanche.</p></body></html>")) |>
  mutate(IPP = paste0("81", substr(IEP, 3, 6)), CODE_UF = NA_character_)
mock$eds_documents_texte <- select(mock$eds_documents, ID_ENTREPOT, TEXTE, TEXTE_AFFICHAGE)
mock$eds_documents_meta <- select(mock$eds_documents, -TEXTE, -TEXTE_AFFICHAGE)
mock$hmbloc_interventions <- tibble(IEP = iep[1:2], FSI_ID = c("C1", "C2"), FSI_DATEDEBUT = d(j[1:2]), FSI_HDEBUTR = d(j[1:2]), FSI_HFINR = d(j[1:2]) + 4800,
  FSI_SECTEURLIB = "ORTHOPEDIE", FSI_ACTE = "PTH", FSI_SEPTICITE = "1", FSI_REPRISE = 0, FSI_POIDS = 70, FSI_TAILLE = 165)
mock$hmbloc_articles <- tibble(FSI_ID = c("C1", "C1", "C1", "C2", "C2"), ARTL_OID = paste0("H", 1:5), ART_ID = "1",
  ART_LIBELLE = c("COTYLE IMPACTE HX-5201", "TIGE FEMORALE T3", "VIS A OS 30MM", "COTYLE IMPACTE HX-5201", "TETE CERAMIQUE 32"),
  ART_FABLIB = "FICTIF", ARTL_NUMLOT = c("H71000", "T1", "V1", "H71037", NA), ARTL_NUMSER = NA, ARTL_QTE = 1)
# la vraie requête filtre sur le type de document : le faux DBConnect2 l'ignore, on le reproduit ici
extractData_base <- extractData
extractData <- function(con, sql, param = NULL, valeurs = NULL) {
  r <- extractData_base(con, sql, param, valeurs)
  m <- stringr::str_match(sql, "regexp_like\\(ee.type_doc, '([^']*)'\\)")[1, 2]
  if (!is.na(m) && "TYPE_DOC" %in% names(r)) r <- r[grepl(m, r$TYPE_DOC), ]
  r
}
