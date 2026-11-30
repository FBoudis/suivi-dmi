# Exploration (3e passe) : TB_LPP est-elle alimentée ? TYRX est-il dans le catalogue articles ?
# Sortie : 02_TRAVAIL/explo_lpp_resultats_3.xlsx (comptages, structures, lignes du catalogue
# produits uniquement : aucune donnée patient)

library(tidyverse)
library(writexl)

source("D:/PackagesR/DBConnect2/main.r", encoding = "utf-8")

dir_sql   <- "exploration/sql/explo3"
dir_param <- "exploration/sql/explo3_param"
out_path  <- "exploration/resultats/explo_lpp_resultats_3.xlsx"
dir.create(dirname(out_path), showWarnings = FALSE, recursive = TRUE)

# Motif de repérage de TYRX dans le catalogue (toutes colonnes texte)
motif_tyrx <- regex("R220525|tyr ?-?x|treillis|antibact|envelop", ignore_case = TRUE)

run_query <- function(con, sql, ...) {
  tryCatch(extractData(con, sql, ...),
           error = function(e) tibble(ERREUR = conditionMessage(e)))
}

cora <- getOracleConnection("cora")

# 1. Requêtes simples C1 à C5
fichiers  <- sort(list.files(dir_sql, pattern = "\\.sql$", full.names = TRUE))
resultats <- set_names(
  map(fichiers, \(f) { message("-> ", basename(f)); run_query(cora, loadSql(f)) }),
  str_remove(basename(fichiers), "\\.sql$")
)

# 2. Catalogue articles : chargé en entier (référentiel produits, non identifiant)
#    puis recherche du motif dans toutes les colonnes texte
tables_catalogue <- c("LPP_ARTICLE_FOURNISSEUR", "LPP_ARTICLE_DETAIL")

catalogue_hits <- map(tables_catalogue, \(t) {
  message("-> catalogue ", t)
  df <- run_query(cora, paste0("select * from cora_ccam.", t))
  if ("ERREUR" %in% names(df)) return(df |> mutate(TABLE = t))
  df |>
    filter(if_any(where(is.character), \(x) str_detect(coalesce(x, ""), motif_tyrx))) |>
    mutate(TABLE = t, NB_LIGNES_TABLE = nrow(df), .before = 1)
}) |>
  set_names(paste0("C6_hits_", str_to_lower(tables_catalogue)))

resultats <- c(resultats, catalogue_hits)

# 3. Si des articles TYRX sont trouvés : leurs lignes dans TB_LPP (comptages)
ids <- catalogue_hits |>
  keep(\(df) "ID_ARTICLE_FOURNISSEUR" %in% names(df)) |>
  map(\(df) df$ID_ARTICLE_FOURNISSEUR) |>
  unlist() |>
  unique() |>
  na.omit()

if (length(ids) > 0) {
  message("-> D1 : ", length(ids), " article(s) repéré(s)")
  resultats[["D1_tb_lpp_par_article"]] <- run_query(
    cora, loadSql(file.path(dir_param, "D1_tb_lpp_par_article.sql")),
    ":ID_ARTICLE:", list(ids)
  )
} else {
  resultats[["D1_tb_lpp_par_article"]] <- tibble(INFO = "Aucun article TYRX repéré dans le catalogue")
}

currentDbDisconnect(cora)

names(resultats) <- str_trunc(names(resultats), 31, ellipsis = "")
write_xlsx(resultats, out_path)
message("Résultats : ", out_path)

imap(resultats, \(df, nom) tibble(requete = nom, nb_lignes = nrow(df),
                                   erreur = "ERREUR" %in% names(df))) |>
  list_rbind() |>
  print(n = Inf)
