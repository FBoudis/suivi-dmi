decode_entities <- function(x) {
  ents <- c("&nbsp;" = " ", "&#160;" = " ", "&amp;" = "&", "&lt;" = "<", "&gt;" = ">",
            "&quot;" = "\"", "&#39;" = "'", "&apos;" = "'", "&deg;" = "\u00b0",
            "&eacute;" = "\u00e9", "&egrave;" = "\u00e8", "&ecirc;" = "\u00ea",
            "&agrave;" = "\u00e0", "&acirc;" = "\u00e2", "&ccedil;" = "\u00e7",
            "&ocirc;" = "\u00f4", "&icirc;" = "\u00ee", "&ugrave;" = "\u00f9",
            "&ucirc;" = "\u00fb", "&Eacute;" = "\u00c9", "&oelig;" = "oe", "&OElig;" = "OE")
  x <- stri_replace_all_fixed(x, names(ents), ents, vectorize_all = FALSE)
  x <- str_replace_all(x, "&#(\\d+);", \(m) intToUtf8(as.integer(str_sub(m, 3, -2)), multiple = TRUE))
  str_replace_all(x, "&#[xX]([0-9a-fA-F]+);", \(m) intToUtf8(strtoi(str_sub(m, 4, -2), 16L), multiple = TRUE))
}
 
# Sans accents, casse conservée, espaces et tirets unifiés
norm_txt <- function(x) {
  x |>
    stri_trans_general("Latin-ASCII") |>
    str_replace_all("[\\u00a0\\u2000-\\u200B\\u202F\\u205F\\u3000\\t]", " ") |>
    str_replace_all("[\\u2010-\\u2015\\u2212]", "-") |>
    str_replace_all("[\\u2018\\u2019\\u02bc]", "'") |>
    str_squish()
}
 
# Petites capitales dans une cellule : "P ACEMAKER - C HANGEMENT" -> "PACEMAKER - CHANGEMENT"
# (seulement en début de cellule ou après " - ", pour ne pas coller "ABSORB M LOT")
fix_caps <- function(x) str_replace_all(x, "(^|- )([A-Z]) (?=[A-Z]{2,})", "\\1\\2")
 
# Petites capitales sur deux cellules : "P" | "ACEMAKER" -> "PACEMAKER"
recolle_cellules <- function(cells) {
  cells <- cells[nzchar(cells)]
  out <- character(0)
  for (i in seq_along(cells)) {
    if (i < length(cells) && str_detect(cells[i], "^[A-Z]$") && str_detect(cells[i + 1], "^[A-Z]{2}")) {
      cells[i + 1] <- paste0(cells[i], cells[i + 1])
    } else {
      out <- c(out, cells[i])
    }
  }
  out
}
 
# Blocs pdftohtml -> lignes : regroupement par hauteur, cellules triées
# de gauche à droite et séparées par " | "
blocks_to_lines <- function(b, tol = tol_ligne) {
  b <- b[order(b$page, b$top, b$left), ]
  id <- integer(nrow(b)); cur <- 1L; anc <- b$top[1]; pg <- b$page[1]
  for (i in seq_len(nrow(b))) {
    if (b$page[i] != pg || b$top[i] - anc > tol) {
      cur <- cur + 1L; anc <- b$top[i]; pg <- b$page[i]
    }
    id[i] <- cur
  }
  vapply(split(seq_len(nrow(b)), id), function(ix) {
    cells <- fix_caps(norm_txt(decode_entities(b$text[ix][order(b$left[ix])])))
    paste(recolle_cellules(cells), collapse = " | ")
  }, character(1), USE.NAMES = FALSE)
}
 
# HTML non positionné -> lignes
html_to_lines <- function(html) {
  html |>
    str_replace_all("(?s)<script.*?</script>|<style.*?</style>", " ") |>
    str_replace_all("(?i)<br\\s*/?>|</(p|div|tr|li|h[1-6])>", "\n") |>
    str_replace_all("(?i)</t[dh]>", " | ") |>
    str_replace_all("<[^>]+>", " ") |>
    decode_entities() |>
    str_split("\n") |>
    unlist()
}
 
# Nettoyage commun à toutes les lignes, quelle que soit leur origine
nettoie_lignes <- function(l) {
  l |>
    norm_txt() |>
    fix_caps() |>
    str_replace_all("\\s*\\|\\s*:", " :") |>       # "Indication | : X" -> "Indication : X"
    str_replace_all(":\\s*\\|\\s*", ": ") |>       # "Operateurs: | X"  -> "Operateurs: X"
    str_replace_all("^(\\s*\\|\\s*)+|(\\s*\\|\\s*)+$", "") |>
    str_remove("^[^[:alnum:](\\[]+") |>            # puces en début de ligne
    str_squish()
}
 
mode_lecture <- function(html, brut) {
  html_ok <- !is.na(html) && nzchar(html) &&
    !str_detect(html, "^\\s*/data/ehop/5_tmp/html/\\d+\\s*$")
  if (html_ok && str_detect(html, "position:absolute") &&
      nrow(extract_positioned_blocks(html)) > 1) return("positionne")
  if (html_ok) return("html")
  if (!is.na(brut) && nzchar(brut)) return("texte brut")
  "vide"
}
 
doc_to_lines <- function(html, brut, mode) {
  l <- switch(mode,
    "positionne" = blocks_to_lines(extract_positioned_blocks(html)),
    "html"       = html_to_lines(html),
    "texte brut" = str_split(brut, "\\r?\\n")[[1]],
    character(0)
  )
  l <- nettoie_lignes(l)
  l[nzchar(l)]
}
 
# Documents du périmètre : une ligne par document
cro_docs = omedit_doc |>
  ungroup() |>
  filter(!is.na(ID_ENTREPOT), str_detect(TYPE_DOC, type_doc_regex)) |>
  distinct(ID_ENTREPOT, .keep_all = TRUE) |>
  mutate(MODE_LECTURE = map2_chr(TEXTE_AFFICHAGE, TEXTE, mode_lecture))
 
lignes = cro_docs |>
  mutate(TEXTE_L = future_pmap(list(TEXTE_AFFICHAGE, TEXTE, MODE_LECTURE), doc_to_lines)) |>
  select(ID_ENTREPOT, TEXTE_L) |>
  unnest_longer(TEXTE_L, values_to = "TEXTE", indices_to = "N_LIGNE")