type_doc_regex <- "^CRO"                 # documents analysés (CRO_ASIP)
code_tyrx      <- "R220525"              # code produit de l'enveloppe TYRX
code_regex     <- "\\b[A-Z]\\d{6}\\b"    # format supposé des codes produits DMI
tol_ligne      <- 4                      # écart vertical (px) toléré sur une même ligne
out_path       <- "03_LIVRABLES/DIMA 3849 - Analyse CRO et DMI.xlsx"
 
# Rubriques reconnues : libellé normalisé par clean_text() -> concept.
# Les libellés absents de ce dictionnaire sont listés à l'export.
dico_concepts <- tribble(
  ~CONCEPT,            ~REGEX,
  "DATE_INTERVENTION", "^date( de l intervention| d intervention| operatoire)?$",
  "ACTE",              "^(actes?( operatoires?| realises?)?|intervention( realisee)?|geste|procedure|operation)$",
  "INDICATION",        "^(indications?( operatoires?)?|motifs?( de l intervention| d hospitalisation)?|diagnostic( pre ?operatoire)?)$",
  "OPERATEUR",         "^(operateurs?|chirurgiens?|operateur principal)$",
  "URGENCE",           "^(degre d urgence|urgence|priorite)$",
  "DEPENDANCE",        "^dependance$",
  "SECTEUR",           "^secteur$",
  "BLOC",              "^bloc$",
  "SALLE",             "^salle$",
  "ANESTHESIE",        "^(anesthesie|type d anesthesie)$",
  "MATERIEL",          "^(materiel( implante| utilise)?|dispositifs?( medicaux)?( implantables?)?|dmi|tracabilite( des dmi)?|implants?)$",
  "COMPLICATIONS",     "^(complications?|incidents?)$"
)
