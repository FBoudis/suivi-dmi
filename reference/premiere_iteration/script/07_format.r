# =====================================================================
#            SCRIPT DE FORMATTAGE EXCEL AVEC openxlsx2
# =====================================================================

library(openxlsx2)
library(stringr)

# ---------------------------------------------------------------------
# 1) Mots-clés (avec couleurs de mise en évidence)
# ---------------------------------------------------------------------

kw_colors <- c("blue")
names(kw_colors) <- key_words


# ---------------------------------------------------------------------
# 2) Fonction : construction du rich text avec coloration des mots-clés
# ---------------------------------------------------------------------

make_rich_text <- function(text, key_words, kw_colors) {
  if (is.na(text) || text == "") return(text)
  
  # Trouver toutes les occurrences
  all_matches_list <- lapply(seq_along(key_words), function(k) {
    loc <- str_locate_all(text, regex(key_words[k], ignore_case = TRUE))[[1]]
    if (nrow(loc) == 0) return(NULL)
    cbind(loc, kw = k)
  })
  
  all_matches_list <- Filter(Negate(is.null), all_matches_list)
  if (length(all_matches_list) == 0) {
    return(text)
  }
  
  all_matches <- do.call(rbind, all_matches_list)
  all_matches <- as.data.frame(all_matches)
  colnames(all_matches) <- c("start", "end", "kw")
  
  # Ordonner
  all_matches <- all_matches[order(all_matches$start), , drop = FALSE]
  
  pieces <- list()
  start_pos <- 1
  
  for (i in seq_len(nrow(all_matches))) {
    from <- all_matches$start[i]
    to   <- all_matches$end[i]
    k    <- all_matches$kw[i]
    
    # Texte normal avant
    if (from > start_pos) {
      pieces <- c(pieces, list(fmt_txt(substr(text, start_pos, from - 1))))
    }
    
    # Mot-clé coloré
    pieces <- c(pieces, list(
      fmt_txt(
        substr(text, from, to),
        bold  = TRUE,
        color = wb_color(kw_colors[k])
      )
    ))
    
    start_pos <- to + 1
  }
  
  # Texte final après dernier mot-clé
  if (start_pos <= nchar(text)) {
    pieces <- c(pieces, list(fmt_txt(substr(text, start_pos, nchar(text)))))
  }
  
  # Fusion des fmt_txt
  rt <- pieces[[1]]
  if (length(pieces) > 1) {
    for (j in 2:length(pieces)) rt <- rt + pieces[[j]]
  }
  
  rt
}


# ---------------------------------------------------------------------
# 3) Chargement du fichier source et récupération de la feuille
# ---------------------------------------------------------------------

input_path  <- "03_LIVRABLES/DIMA 3849 - Listes des documents avec extraits pour sélection.xlsx"
output_path <- "03_LIVRABLES/DIMA 3849 - Résultats.xlsx"

wb <- wb_load(input_path)
sheet_name <- wb$sheet_names[1]

df <- wb_to_df(wb, sheet = sheet_name, col_names = TRUE)

if (!"EXTRAITS" %in% names(df)) stop("EXTRAITS manquant.")
if (!"IPP"  %in% names(df)) stop("IPP manquant.")

texts    <- df$EXTRAITS
col_extr <- which(names(df) == "EXTRAITS")
n_cols   <- ncol(df)
n_rows   <- nrow(df)


# ---------------------------------------------------------------------
# 4) Application : insertion du rich text dans la colonne EXTRAITS
# ---------------------------------------------------------------------

for (i in seq_along(texts)) {
  rt <- make_rich_text(texts[i], key_words, kw_colors)
  
  wb$add_data(
    sheet     = sheet_name,
    x         = rt,
    dims      = wb_dims(rows = i + 1, cols = col_extr),
    col_names = FALSE
  )
}


# ---------------------------------------------------------------------
# 5) Alternance de couleur de fond par patient (gris clair / gris moyen)
# ---------------------------------------------------------------------

palette_patients <- c("#F2F2F2", "#D9D9D9")  # gris clair / gris moyen

id_patients <- unique(df$IPP)

patient_colors <- setNames(
  lapply(seq_along(id_patients), function(i) {
    wb_color(palette_patients[(i - 1) %% 2 + 1])
  }),
  as.character(id_patients)
)

for (id in id_patients) {
  rows_id <- which(df$IPP == id) + 1
  
  dims_pat <- wb_dims(rows = rows_id, cols = 1:n_cols)
  
  wb <- wb_add_fill(
    wb,
    sheet = sheet_name,
    dims  = dims_pat,
    color = patient_colors[[as.character(id)]],
    pattern = "solid"
  )
}


# ---------------------------------------------------------------------
# 6) Séparateurs visuels (documents + patients)
# ---------------------------------------------------------------------

border_doc_color <- wb_color("grey80")
border_pat_color <- wb_color("black")

for (r in seq_len(n_rows)) {
  excel_row <- r + 1
  dims_row  <- wb_dims(rows = excel_row, cols = 1:n_cols)
  
  # Séparateur entre documents
  wb <- wb_add_border(
    wb,
    sheet         = sheet_name,
    dims          = dims_row,
    bottom_border = "thin",
    bottom_color  = border_doc_color
  )
  
  # Séparateur entre patients
  if (r == 1 || df$ID_PAT[r] != df$ID_PAT[r - 1]) {
    wb <- wb_add_border(
      wb,
      sheet      = sheet_name,
      dims       = dims_row,
      top_border = "medium",
      top_color  = border_pat_color
    )
  }
}


# ---------------------------------------------------------------------
# 7) Wrap text dans EXTRAITS + largeur colonne
# ---------------------------------------------------------------------

dims_extr <- wb_dims(rows = 2:(n_rows + 1), cols = col_extr)

wb <- wb_add_cell_style(
  wb,
  sheet           = sheet_name,
  dims            = dims_extr,
  wrap_text       = "1",
  vertical        = "top",
  horizontal      = "left",
  apply_alignment = TRUE
)

wb$set_col_widths(sheet = sheet_name, cols = col_extr, widths = 60)

# ---------------------------------------------------------------------
# 8) Hyperliens dans la colonne DOCUMENT
# ---------------------------------------------------------------------
# Ici on considère que TOUTE la chaîne DOCUMENT est la cible:
# "/doc//500036813, ID - 110260498, Type - LS.html"
# Excel acceptera ça comme lien (éventuellement relatif). Si besoin,
# tu pourras préfixer par un file:// ou une base URL.

doc_raw <- as.character(df$DOCUMENT)
col_doc <- which(names(df) == "DOCUMENT")

# Cible = texte complet de la cellule DOCUMENT
doc_target <- ifelse(
  is.na(doc_raw) | doc_raw == "",
  NA_character_,
  doc_raw
)

idx_links <- which(!is.na(doc_target) & doc_target != "")

if (length(idx_links) > 0) {
  wb <- wb_add_hyperlink(
    wb,
    sheet      = sheet_name,
    dims       = wb_dims(rows = idx_links + 1, cols = col_doc),
    target     = doc_target[idx_links],
    tooltip    = "Ouvrir le document",
    is_external = TRUE
  )
}


# ---------------------------------------------------------------------
# 9) Sauvegarde
# ---------------------------------------------------------------------

wb_save(wb, output_path, overwrite = TRUE)
cat("Fichier Excel sauvegardé :", output_path, "\n")
