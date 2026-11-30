# Exploration (2e passe) : TB_LPP CORA, lien LPP -> acte, types de CRO
# Un fichier .sql par requête dans 02_TRAVAIL/sql/explo/
# Préfixe A = connexion 'eds', B = connexion 'cora'.
# Sortie : un classeur avec un onglet par requête (métadonnées et comptages uniquement).

library(tidyverse)
library(writexl)

source("D:/PackagesR/DBConnect2/main.r", encoding = "utf-8")

dir_sql  <- "exploration/sql/explo2"
out_path <- "exploration/resultats/explo_lpp_resultats_2.xlsx"
dir.create(dirname(out_path), showWarnings = FALSE, recursive = TRUE)

fichiers <- list.files(dir_sql, pattern = "\\.sql$", full.names = TRUE)
fichiers <- fichiers[order(str_extract(basename(fichiers), "^[AB]"),
                           as.integer(str_extract(basename(fichiers), "(?<=^[AB])\\d+")))]

# Exécute une requête sans arrêter la boucle en cas d'erreur
# (table absente, droits insuffisants, index texte manquant...)
run_query <- function(con, fichier) {
  message("-> ", basename(fichier))
  tryCatch(
    extractData(con, loadSql(fichier)),
    error = function(e) tibble(ERREUR = conditionMessage(e))
  )
}

run_bloc <- function(prefixe, connexion) {
  f <- fichiers[str_starts(basename(fichiers), prefixe)]
  if (length(f) == 0) return(list())
  con <- getOracleConnection(connexion)
  on.exit(currentDbDisconnect(con))
  set_names(map(f, \(x) run_query(con, x)),
            str_remove(basename(f), "\\.sql$"))
}

resultats <- c(
  run_bloc("A", "eds"),
  run_bloc("B", "cora")
)

# Noms d'onglets Excel limités à 31 caractères
names(resultats) <- str_trunc(names(resultats), 31, ellipsis = "")

write_xlsx(resultats, out_path)
message("Résultats : ", out_path)

# Synthèse rapide dans la console
imap(resultats, \(df, nom) tibble(requete = nom, nb_lignes = nrow(df),
                                   erreur = "ERREUR" %in% names(df))) |>
  list_rbind() |>
  print(n = Inf)
