# Exploration (4e passe) : code LPP de TYRX, volumétrie dans TB_LPP,
# rattachement à l'intervention bloc et aux actes CCAM du jour
# Sortie : 02_TRAVAIL/explo_lpp_resultats_4.xlsx (nomenclature et comptages uniquement)

library(tidyverse)
library(writexl)

source("D:/PackagesR/DBConnect2/main.r", encoding = "utf-8")

dir_sql   <- "exploration/sql/explo4"
dir_param <- "exploration/sql/explo4_param"
out_path  <- "exploration/resultats/explo_lpp_resultats_4.xlsx"
dir.create(dirname(out_path), showWarnings = FALSE, recursive = TRUE)

# Codes LPP à forcer si la recherche par libellé ne trouve rien
# (à renseigner si la pharmacie communique le code), ex. c("1234567")
codes_lpp_manuels <- character(0)

run_query <- function(con, sql, ...) {
  tryCatch(extractData(con, sql, ...),
           error = function(e) tibble(ERREUR = conditionMessage(e)))
}

cora <- getOracleConnection("cora")

fichiers  <- sort(list.files(dir_sql, pattern = "\\.sql$", full.names = TRUE))
resultats <- set_names(
  map(fichiers, \(f) { message("-> ", basename(f)); run_query(cora, loadSql(f)) }),
  str_remove(basename(fichiers), "\\.sql$")
)

codes_lpp <- unique(c(
  if ("CODE_LPP" %in% names(resultats$E1_nomenclature_tyrx)) resultats$E1_nomenclature_tyrx$CODE_LPP,
  codes_lpp_manuels
))

if (length(codes_lpp) > 0) {
  message("-> codes LPP TYRX : ", paste(codes_lpp, collapse = ", "))
  fichiers_p <- sort(list.files(dir_param, pattern = "\\.sql$", full.names = TRUE))
  resultats <- c(resultats, set_names(
    map(fichiers_p, \(f) {
      message("-> ", basename(f))
      run_query(cora, loadSql(f), ":CODE_LPP:", list(codes_lpp))
    }),
    str_remove(basename(fichiers_p), "\\.sql$")
  ))
} else {
  resultats[["F_info"]] <- tibble(INFO = "Aucun code LPP TYRX trouvé : renseigner codes_lpp_manuels")
}

currentDbDisconnect(cora)

names(resultats) <- str_trunc(names(resultats), 31, ellipsis = "")
write_xlsx(resultats, out_path)
message("Résultats : ", out_path)

imap(resultats, \(df, nom) tibble(requete = nom, nb_lignes = nrow(df),
                                   erreur = "ERREUR" %in% names(df))) |>
  list_rbind() |>
  print(n = Inf)
