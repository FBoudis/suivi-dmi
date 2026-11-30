omedit_doc_ = omedit_doc %>%
    select(
      IPP, IEP, AGE, SEXE, GHM, RACINE_GHM, 
      DATE_ENTREE, DATE_SORTIE, CODE_UF,
      ID_ENTREPOT, TYPE_DOC, TITRE, EXTRAITS, DOCUMENT, 
      SEJOUR_OMEDIT, TYRX_2, FAIT_PAR, X10, X11
    ) %>%
    group_by(IPP) %>%
    mutate(NB_DOCUMENT = n_distinct(ID_ENTREPOT)) %>%
    arrange(IPP, IEP) %>%
    unique() 

write_xlsx(omedit_doc_, "03_LIVRABLES/DIMA 3849 - Listes des documents avec extraits pour sélection.xlsx")
write_xlsx(omedit_not_in_doc, "03_LIVRABLES/DIMA 3849 - Séjours sans mention dans documents.xlsx")
write_xlsx(omedit_doc_not_in_data, "03_LIVRABLES/DIMA 3849 - Documents sans mention dans séjours.xlsx")

dir.create("03_LIVRABLES/doc", showWarnings = FALSE, recursive = TRUE)

key_words = c('TYRX')
kw_colors <- c("blue")

colorize_html <- function(html, key_words, kw_colors) {
  if (is.na(html) || html == "") return(html)
  
  # 1) Forcer un fond blanc via un <style> dans le <head>
  if (str_detect(html, regex("</head>", ignore_case = TRUE))) {
    html <- sub(
      regex("</head>", ignore_case = TRUE),
      "<style>body { background-color:#FFFFFF !important; }</style>\n</head>",
      html
    )
  } else {
    # Si pas de head, on colle le style au début
    html <- paste0(
      "<style>body { background-color:#FFFFFF !important; }</style>\n",
      html
    )
  }
  
  # 2) Colorer les mots-clés dans tout le HTML (on garde la casse originale)
  for (k in seq_along(key_words)) {
    pat <- regex(key_words[k], ignore_case = TRUE)
    
    repl <- sprintf(
      "<span style=\"color:%s; font-weight:bold;\">\\0</span>",
      kw_colors[k]
    )
    
    html <- str_replace_all(html, pat, repl)
  }
  
  html
}

for (i in 1:nrow(doc_)) {
  document <- doc_[i, ]

  titre <- paste0(
    document$IPP,
    ", ID - ",
    document$ID_ENTREPOT,
    ", Type - ",
    document$TYPE_DOC,
    ".html"
  )
  
  # On part du HTML existant
  html_page <- as.character(document$TEXTE_AFFICHAGE)
  
  # On ajoute le fond blanc et les mots-clés colorés
  html_page <- colorize_html(html_page, key_words, kw_colors)
  
  # On écrit tel quel (sans échapper)
  writeLines(
    html_page,
    paste0("03_LIVRABLES/doc/", titre),
    useBytes = TRUE
  )
}
