# =====================================================================
# 30_cro.r : lecture des CRO
#   - reconstruction des lignes (HTML pdftohtml positionné, HTML, texte brut)
#   - rubriques (indication, date d'intervention, matériel...)
#   - matériel : code produit | libellé | lot
#   - HTML annoté pour l'affichage dans l'application
# Reprend les fonctions de 02_data_management.r et 10_normalisation.r.
# =====================================================================

# ---------------------------------------------------------------------
# Dictionnaire des rubriques (libellé normalisé -> concept), modifiable dans la config
# ---------------------------------------------------------------------
dico_rubriques_defaut <- function() {
  data.frame(
    CONCEPT = c("DATE_INTERVENTION", "ACTE", "INDICATION", "OPERATEUR", "URGENCE", "DEPENDANCE",
                "SECTEUR", "BLOC", "SALLE", "ANESTHESIE", "MATERIEL", "COMPLICATIONS",
                "SCOPIE", "DUREE_EXPOSITION", "MEDICAMENTS", "ANESTHESISTE", "SONDES", "CORRESPONDANT", "AUTRE"),
    REGEX = c(
      "^date( de l intervention| d intervention| operatoire)?$",
      "^(actes?( operatoires?| realises?)?|intervention( realisee)?|geste|procedure|operation)$",
      "^(indications?( operatoires?)?|motifs?( de l intervention| d hospitalisation)?|diagnostic( pre ?operatoire)?)$",
      "^(operateurs?|chirurgiens?|operateur principal)$",
      "^(degre d urgence|urgence|priorite)$",
      "^dependance$",
      "^secteur$",
      "^bloc$",
      "^salle$",
      "^(anesthesie|type d anesthesie)$",
      "^(materiels?( implantes?| utilises?)?|dispositifs?( medicaux)?( implantables?)?|dmi|d m [isu]( utilises?)?|tracabilite( des dmi)?|implants?)$",
      "^(complications?|incidents?)$",
      "^(temps de scopie|duree de scopie)$",
      "^(duree d expo?s?i?tion( en min)?|dose|appareil radio)$",
      "^(medicaments? administres?|antibioprophylaxie|antibiotiques?)$",
      "^(anesthesistes?|medecin anesthesiste)$",
      "^((sondes?|sonde [vo]d|[vo]d) ?(verifiees? au bloc)?|parametres de sondes?|reglages?|nombre de positionnements)$",
      "^correspondants?$",
      # rubriques connues sans usage dans le moteur (modèle de CRO du bloc)
      "^(ecologie|equipe d intervention|horodatage|no ipp|infirmieres?|observations?)$"
    ),
    stringsAsFactors = FALSE
  )
}

# ---------------------------------------------------------------------
# Normalisation du texte
# ---------------------------------------------------------------------
decode_entities <- function(x) {
  ents <- c("&nbsp;" = " ", "&#160;" = " ", "&amp;" = "&", "&lt;" = "<", "&gt;" = ">",
            "&quot;" = "\"", "&#39;" = "'", "&apos;" = "'", "&deg;" = "°",
            "&eacute;" = "é", "&egrave;" = "è", "&ecirc;" = "ê",
            "&agrave;" = "à", "&acirc;" = "â", "&ccedil;" = "ç",
            "&ocirc;" = "ô", "&icirc;" = "î", "&ugrave;" = "ù",
            "&ucirc;" = "û", "&Eacute;" = "É", "&oelig;" = "oe", "&OElig;" = "OE")
  x <- stri_replace_all_fixed(x, names(ents), ents, vectorize_all = FALSE)
  x <- str_replace_all(x, "&#(\\d+);", \(m) intToUtf8(as.integer(str_sub(m, 3, -2)), multiple = FALSE))
  str_replace_all(x, "&#[xX]([0-9a-fA-F]+);", \(m) intToUtf8(strtoi(str_sub(m, 4, -2), 16L), multiple = FALSE))
}

# Sans accents, casse conservée, espaces et tirets unifiés
# (accents = TRUE : texte destiné à l'affichage, accents gardés)
norm_txt <- function(x, accents = FALSE) {
  if (!accents) x <- x |> stri_replace_all_fixed("°", "o") |> stri_trans_general("Latin-ASCII")
  x |>
    str_replace_all("[\\u00a0\\u2000-\\u200B\\u202F\\u205F\\u3000\\t]", " ") |>
    str_replace_all("[\\u2010-\\u2015\\u2212]", "-") |>
    str_replace_all("[\\u2018\\u2019\\u02bc]", "'") |>
    str_squish()
}

# Pour les comparaisons : minuscules, sans accents ni ponctuation
norm_cle <- function(x) {
  x |> norm_txt() |> tolower() |> str_replace_all("[^a-z0-9]+", " ") |> str_squish()
}

# Petites capitales : "P ACEMAKER - C HANGEMENT" -> "PACEMAKER - CHANGEMENT"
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

# ---------------------------------------------------------------------
# Reconstruction des lignes
# ---------------------------------------------------------------------
html_inutilisable <- function(html) {
  is.na(html) || !nzchar(html) || str_detect(html, "^\\s*/data/ehop/5_tmp/html/\\d+\\s*$")
}

extract_positioned_blocks <- function(html) {
  if (html_inutilisable(html)) return(data.frame())
  pages <- str_match_all(html, "(?s)<div id=\"page\\d+-div\"[^>]*>(.*?)</div>")[[1]]
  if (nrow(pages) == 0) return(data.frame())
  parts <- list()
  for (i in seq_len(nrow(pages))) {
    m <- str_match_all(
      pages[i, 2],
      "(?s)<p[^>]*style=\"[^\"]*position:absolute;[^\"']*top:([0-9.]+)px;left:([0-9.]+)px;[^\"]*\"[^>]*>(.*?)</p>"
    )[[1]]
    if (nrow(m) > 0) {
      txt <- m[, 4] |>
        str_replace_all("(?i)<br\\s*/?>", " ") |>
        str_replace_all("<[^>]+>", " ") |>
        str_replace_all("\\s+", " ")
      parts[[length(parts) + 1]] <- data.frame(page = i, top = as.numeric(m[, 2]),
                                               left = as.numeric(m[, 3]), text = txt,
                                               stringsAsFactors = FALSE)
    }
  }
  if (length(parts) == 0) return(data.frame())
  do.call(rbind, parts)
}

# Blocs -> lignes : regroupement par hauteur (tolérance en px), cellules gauche -> droite
blocks_to_lines <- function(b, tol = 4, accents = FALSE) {
  b <- b[order(b$page, b$top, b$left), ]
  id <- integer(nrow(b)); cur <- 1L; anc <- b$top[1]; pg <- b$page[1]
  for (i in seq_len(nrow(b))) {
    if (b$page[i] != pg || b$top[i] - anc > tol) { cur <- cur + 1L; anc <- b$top[i]; pg <- b$page[i] }
    id[i] <- cur
  }
  vapply(split(seq_len(nrow(b)), id), function(ix) {
    cells <- fix_caps(norm_txt(decode_entities(b$text[ix][order(b$left[ix])]), accents))
    paste(recolle_cellules(cells), collapse = " | ")
  }, character(1), USE.NAMES = FALSE)
}

html_to_lines <- function(html) {
  html |>
    str_replace_all("(?si)<script.*?</script>|<style.*?</style>", " ") |>
    str_replace_all("(?i)<br\\s*/?>|</(p|div|tr|li|h[1-6])>", "\n") |>
    str_replace_all("(?i)</t[dh]>", " | ") |>
    str_replace_all("<[^>]+>", " ") |>
    decode_entities() |>
    str_split("\n") |>
    unlist()
}

nettoie_lignes <- function(l, accents = FALSE) {
  l |>
    norm_txt(accents) |>
    fix_caps() |>
    str_replace_all("\\s*\\|\\s*:", " :") |>
    str_replace_all(":\\s*\\|\\s*", ": ") |>
    str_replace_all("^(\\s*\\|\\s*)+|(\\s*\\|\\s*)+$", "") |>
    str_remove("^[^[:alnum:](\\[]+") |>
    str_squish()
}

mode_lecture <- function(html, brut) {
  if (!html_inutilisable(html)) {
    if (str_detect(html, "position:absolute") && nrow(extract_positioned_blocks(html)) > 1) return("positionne")
    return("html")
  }
  if (!is.na(brut) && nzchar(brut)) return("texte brut")
  "vide"
}

doc_to_lines <- function(html, brut, mode, accents = FALSE) {
  l <- switch(mode,
    "positionne" = blocks_to_lines(extract_positioned_blocks(html), accents = accents),
    "html"       = html_to_lines(html),
    "texte brut" = str_split(brut, "\\r?\\n")[[1]],
    character(0))
  l <- nettoie_lignes(l, accents)
  l[nzchar(l)]
}

# ---------------------------------------------------------------------
# Rubriques
# ---------------------------------------------------------------------
# Une ligne ouvre une rubrique si elle commence par "Libellé :" ou "Libellé | ..."
# avec un libellé reconnu, ou si elle se réduit à un libellé reconnu (titre seul).
# Les lignes suivantes sont rattachées jusqu'au prochain libellé (max 10 lignes).
detecter_label <- function(ligne, dico) {
  m <- str_match(ligne, "^([^:|]{2,60}?)\\s*[:|]\\s*(.*)$")
  cand <- if (!is.na(m[1, 1])) list(label = m[1, 2], valeur = m[1, 3]) else list(label = ligne, valeur = "")
  cle <- norm_cle(cand$label)
  hit <- which(vapply(dico$REGEX, \(r) str_detect(cle, r), logical(1)))
  if (length(hit)) return(list(concept = dico$CONCEPT[hit[1]], label = cand$label, valeur = cand$valeur, connu = TRUE))
  # libellé inconnu d'allure "titre de rubrique" : court, suivi de ':'
  # (sauf champs descriptifs d'un dispositif : lot, référence, péremption, quantité...)
  if (str_detect(cle, "\\b(lot|ref|reference|exp|peremption|quantite|qte|taille|serie|code)\\b")) return(NULL)
  if (!is.na(m[1, 1]) && str_detect(ligne, "^[^:|]{2,40}:") && str_count(cle, " ") <= 4 && !str_detect(cle, "\\d"))
    return(list(concept = "AUTRE", label = cand$label, valeur = cand$valeur, connu = FALSE))
  NULL
}

decouper_rubriques <- function(lignes, dico, max_suite = 10) {
  out <- list(); cur <- NULL; n_suite <- 0
  fermer <- function() if (!is.null(cur)) out[[length(out) + 1]] <<- cur
  for (i in seq_along(lignes)) {
    lab <- detecter_label(lignes[i], dico)
    if (!is.null(lab)) {
      fermer()
      cur <- list(N_LIGNE = i, CONCEPT = lab$concept, LABEL = str_squish(lab$label),
                  VALEUR = str_squish(lab$valeur), CONNU = lab$connu)
      n_suite <- 0
    } else if (!is.null(cur) && n_suite < max_suite) {
      cur$VALEUR <- str_squish(paste(cur$VALEUR, lignes[i]))
      n_suite <- n_suite + 1
    }
  }
  fermer()
  if (!length(out)) return(tibble(N_LIGNE = integer(0), CONCEPT = character(0), LABEL = character(0),
                                  VALEUR = character(0), CONNU = logical(0)))
  bind_rows(lapply(out, as_tibble))
}

# ---------------------------------------------------------------------
# Matériel : code produit | libellé | lot
# ---------------------------------------------------------------------
# "LOT", "Lot :", "N de lot", "No lot", "Numero de lot"... suivi d'un identifiant
regex_lot <- "(?i)\\b(?:n(?:o|umero)?\\.?\\s*(?:de\\s+)?)?lot\\b\\s*(?:n(?:o)?\\.?\\s*)?[:#.]?\\s*([A-Z0-9][A-Z0-9./-]{2,})"

extraire_materiel <- function(lignes, regex_code, codes_produit = character(0)) {
  motif <- regex_code
  if (length(codes_produit)) motif <- paste0("(?:", regex_code, ")|(?:\\b(?:", paste(codes_produit, collapse = "|"), ")\\b)")
  vide <- tibble(N_LIGNE = integer(0), CODE_PRODUIT = character(0), LIBELLE_PRODUIT = character(0),
                 LOT = character(0), LIGNE_SOURCE = character(0), LOT_LIGNE_SUIVANTE = logical(0))
  res <- list()
  for (i in seq_along(lignes)) {
    l <- lignes[i]
    codes <- unique(str_extract_all(l, motif)[[1]])
    codes <- codes[!str_detect(codes, "^[A-Z]{4}\\d{3}$")]          # pas les codes CCAM
    if (!length(codes)) next
    debuts <- vapply(codes, \(c) str_locate(l, fixed(c))[1, 1], integer(1))
    ordre <- order(debuts); codes <- codes[ordre]; debuts <- debuts[ordre]
    cells <- str_trim(str_split(l, "\\|")[[1]])
    for (k in seq_along(codes)) {
      c <- codes[k]
      fin <- if (k < length(codes)) debuts[k + 1] - 1 else nchar(l)
      seg <- str_sub(l, debuts[k], fin)
      lot_m <- str_match(seg, regex_lot); lot <- lot_m[1, 2]; suivante <- FALSE
      if (is.na(lot)) for (j in 1:2) {
        if (i + j > length(lignes) || str_detect(lignes[i + j], motif)) break
        lot_m <- str_match(lignes[i + j], regex_lot)
        if (!is.na(lot_m[1, 1])) { lot <- lot_m[1, 2]; suivante <- TRUE; break }
      }
      # libellé : cellule (séparée par |) où le code apparaît, sinon texte entre le code et le lot
      cell <- cells[str_detect(cells, fixed(c))][1]
      lib <- if (length(cells) > 1 && !is.na(cell)) cell else str_sub(seg, nchar(c) + 1)
      # texte libre « Medtronic CAPSURE Sense 4074 (implantée le ...) (PJN2154505) » : le nom est AVANT le code
      if (length(cells) <= 1) {
        apres <- str_squish(str_remove_all(lib, "\\(?implant[a-z\u00e9]* le [0-9/]+\\)?|[()]"))
        deb_avant <- if (k > 1) debuts[k - 1] + nchar(codes[k - 1]) else 1L
        avant <- str_sub(l, deb_avant, debuts[k] - 1) |> str_remove("^.*:") |>
          str_remove_all("\\(?implant[a-z\u00e9]* le [0-9/]+\\)?|[()]") |> str_remove_all("^[\\s/;,.-]+|[\\s/;,.-]+$") |> str_squish()
        if ((!nzchar(apres) || str_detect(apres, "^(lot|n\u00b0|no)\\b")) && nzchar(avant)) lib <- avant
      }
      lib <- lib |> str_remove(regex_lot) |> str_remove_all(fixed(c)) |> str_replace_all("[#*|]", " ") |>
        str_remove_all("^[\\s:;,.-]+|[\\s:;,.-]+$") |> str_squish()
      if (!nzchar(lib) && length(cells) > 1) {
        prev <- cells[max(1, which(str_detect(cells, fixed(c)))[1] - 1)]
        if (!str_detect(prev, "^[\\d\\s/:.]*$")) lib <- str_squish(str_replace_all(prev, "[#*]", " "))
      }
      res[[length(res) + 1]] <- tibble(N_LIGNE = i, CODE_PRODUIT = c, LIBELLE_PRODUIT = lib, LOT = lot,
                                       LIGNE_SOURCE = l, LOT_LIGNE_SUIVANTE = suivante)
    }
  }
  if (!length(res)) vide else bind_rows(res)
}

# ---------------------------------------------------------------------
# Mots-clés à une faute près : distance d'édition <= tol (substitution, insertion, suppression)
# ou deux lettres voisines inversées (tryx). Mots de 4 lettres et plus seulement.
# Renvoie le mot du texte qui correspond (variante), "" si correspondance exacte, NA sinon.
variante_mot_cle <- function(cle_ligne, mots, tol) {
  if (!length(mots)) return(NA_character_)
  for (m in mots) if (str_detect(cle_ligne, paste0("\\b", m, "\\b"))) return("")
  if (tol < 1) return(NA_character_)
  simples <- mots[!str_detect(mots, " ") & nchar(mots) >= 4]
  if (!length(simples)) return(NA_character_)
  toks <- unique(str_split(cle_ligne, "[^a-z0-9]+")[[1]])
  toks <- toks[nchar(toks) >= 4 & !str_detect(toks, "^[0-9]+$")]
  if (!length(toks)) return(NA_character_)
  d <- utils::adist(toks, simples)
  inverse <- function(a, b) nchar(a) == nchar(b) && {
    x <- strsplit(a, "")[[1]]; y <- strsplit(b, "")[[1]]; k <- which(x != y)
    length(k) == 2 && k[2] == k[1] + 1 && x[k[1]] == y[k[2]] && x[k[2]] == y[k[1]] }
  for (i in seq_along(toks)) for (j in seq_along(simples))
    if (d[i, j] <= tol || inverse(toks[i], simples[j])) return(toks[i])
  NA_character_
}

# ---------------------------------------------------------------------
# Lignes du dispositif suivi (formats réels TYRX, 21/12/2026) :
#   "1 | 81414 | #TREILLIS LARGE ANTIBACT ABSORB TYRX CMRM6133INT* | CMRM6133INT Lot : R220525"
#   "10/01/2024 | 11:01 | TYRX 7.4CM X 8.5CM - lot R220525"
#   "05/01/2024 | 09:08 | ENVELOPPE ANTIBACTERIENNE - R220525"
# Une ligne est retenue si elle contient une référence produit, un mot-clé ou un marqueur de libellé.
# Lot : d'abord après le mot « lot », sinon un identifiant au format regex_lot sur la ligne,
# sinon « lot » sur l'une des 2 lignes suivantes.
# ---------------------------------------------------------------------
extraire_lignes_dispositif <- function(lignes, d) {
  vide <- tibble(N_LIGNE = integer(0), CODE_PRODUIT = character(0), LIBELLE_PRODUIT = character(0),
                 LOT = character(0), LIGNE_SOURCE = character(0), LOT_LIGNE_SUIVANTE = logical(0),
                 LOT_MOT_LOT = logical(0), LOT_FORMAT_OK = logical(0), LIGNE_TRACABILITE = logical(0),
                 REPERE_PAR = character(0), VARIANTE_MOT_CLE = character(0), CIBLE = logical(0))
  if (!length(lignes)) return(vide)
  refs <- d$codes_produit; mots <- norm_cle(d$mots_cles); marq <- d$marqueurs_ligne
  fmt_lot <- if (nzchar(d$regex_lot %||% "")) d$regex_lot else "(?=[A-Z0-9./-]*\\d)[A-Z0-9][A-Z0-9./-]{2,}"
  # « lot » éventuellement collé au numéro (LotR123456), insensible à la casse
  re_lot_mot <- paste0("(?i)\\blot\\s*(?:n[o\u00b0]?\\.?\\s*)?[:#.-]?\\s*(", fmt_lot, ")")
  # identifiant au format du lot sans le mot « lot » : NoR123456, r123456, code-barres ]C...R123456
  re_lot_seul <- if (nzchar(d$regex_lot %||% "")) paste0("(?i)(", d$regex_lot, ")(?![0-9A-Za-z])") else NA_character_
  re_ref <- if (length(refs)) paste0("(?i)\\b(", paste(refs, collapse = "|"), ")") else NA_character_
  cles <- norm_cle(lignes)
  est_ref  <- if (!is.na(re_ref)) str_detect(lignes, re_ref) else rep(FALSE, length(lignes))
  tol <- d$tolerance_orthographe %||% 0L
  var_mot  <- unname(vapply(cles, \(k) variante_mot_cle(k, mots, tol), character(1)))
  est_mot  <- !is.na(var_mot)
  est_marq <- vapply(cles, \(k) length(marq) > 0 && any(str_detect(k, marq)), logical(1))
  est_cible <- est_ref | est_mot | est_marq
  res <- list()
  for (i in seq_along(lignes)) {
    l <- lignes[i]
    a_ref <- est_ref[i]; a_mot <- est_mot[i]
    if (!est_cible[i]) next
    code <- if (a_ref) toupper(str_match(l, re_ref)[1, 2]) else NA_character_
    lot <- NA_character_; mot_lot <- FALSE; suivante <- FALSE
    m <- str_match(l, re_lot_mot)
    if (!is.na(m[1, 1])) { lot <- toupper(m[1, 2]); mot_lot <- TRUE }
    else if (nzchar(d$regex_lot %||% "")) {
      cand <- toupper(str_match_all(l, re_lot_seul)[[1]][, 2])
      cand <- setdiff(cand, toupper(code))
      if (length(cand)) lot <- cand[1]
    }
    if (is.na(lot)) for (j in 1:2) {
      # pas de lot emprunté à une autre ligne du dispositif ou à une autre ligne de tableau
      if (i + j > length(lignes) || est_cible[i + j] || str_detect(lignes[i + j], "\\|")) break
      m <- str_match(lignes[i + j], re_lot_mot)
      if (!is.na(m[1, 1])) { lot <- toupper(m[1, 2]); mot_lot <- TRUE; suivante <- TRUE; break }
    }
    # libellé : la cellule qui porte la référence, le mot-clé ou le marqueur, sans le lot
    cells <- str_trim(str_split(l, "\\|")[[1]])
    cle_cells <- norm_cle(cells)
    porte <- (if (!is.na(re_ref)) str_detect(cells, re_ref) else FALSE) |
      vapply(cle_cells, \(c) (length(mots) > 0 && any(str_detect(c, paste0("\\b", mots, "\\b")))) ||
                              (length(marq) > 0 && any(str_detect(c, marq))), logical(1))
    lib <- if (any(porte)) cells[which(porte)[1]] else l
    lib <- lib |> str_remove(re_lot_mot) |>
      (\(x) if (!is.na(re_lot_seul)) str_remove_all(x, paste0("(?i)(\\bno|\\]c\\d*)?", "(", d$regex_lot, ")(?![0-9A-Za-z])")) else x)() |>
      (\(x) if (nzchar(d$regex_lot %||% "")) str_remove(x, paste0("\\b", fmt_lot, "\\s*$")) else x)() |>
      str_remove_all("^[\\s#:;,.-]+|[\\s*:;,.-]+$") |> str_squish()
    res[[length(res) + 1]] <- tibble(
      N_LIGNE = i, CODE_PRODUIT = code, LIBELLE_PRODUIT = lib, LOT = lot, LIGNE_SOURCE = l,
      LOT_LIGNE_SUIVANTE = suivante, LOT_MOT_LOT = mot_lot,
      LOT_FORMAT_OK = !is.na(lot) & (!nzchar(d$regex_lot %||% "") | str_detect(toupper(coalesce(lot, "")), regex(paste0("^", d$regex_lot, "$"), ignore_case = TRUE))),
      # ligne de traçabilité (tableau « date | heure | dispositif » ou « qté | article | ... ») ou simple mention dans le récit
      LIGNE_TRACABILITE = str_detect(l, "\\|") || !is.na(lot) || a_ref,
      REPERE_PAR = if (a_ref) "reference" else if (a_mot && nzchar(var_mot[i])) "mot-cle approche" else if (a_mot) "mot-cle" else "libelle",
      VARIANTE_MOT_CLE = if (a_mot && nzchar(var_mot[i])) var_mot[i] else NA_character_,
      CIBLE = TRUE)
  }
  if (!length(res)) vide else bind_rows(res)
}

# ---------------------------------------------------------------------
# Date d'intervention dans le CRO
# ---------------------------------------------------------------------
parse_date_fr <- function(x) {
  m <- str_match(x, "\\b(\\d{1,2})[/.-](\\d{1,2})[/.-](\\d{2,4})\\b")
  if (is.na(m[1, 1])) return(as.Date(NA))
  an <- as.integer(m[1, 4]); if (an < 100) an <- 2000L + an
  d <- suppressWarnings(as.Date(sprintf("%04d-%02d-%02d", an, as.integer(m[1, 3]), as.integer(m[1, 2]))))
  if (is.na(d) || an < 2000 || an > 2100) as.Date(NA) else d
}

date_intervention_cro <- function(rubriques, lignes) {
  v <- rubriques$VALEUR[rubriques$CONCEPT == "DATE_INTERVENTION"]
  for (x in v) { d <- parse_date_fr(x); if (!is.na(d)) return(d) }
  # repli : "date ... jj/mm/aaaa" dans les 30 premières lignes
  for (x in head(lignes, 30)) {
    if (str_detect(x, "(?i)\\b(date|le)\\b.{0,30}\\d{1,2}[/.-]\\d{1,2}[/.-]\\d{2,4}")) {
      d <- parse_date_fr(str_extract(x, "(?i)\\b(date|le)\\b.{0,30}\\d{1,2}[/.-]\\d{1,2}[/.-]\\d{2,4}"))
      if (!is.na(d)) return(d)
    }
  }
  as.Date(NA)
}

# ---------------------------------------------------------------------
# Motifs
# ---------------------------------------------------------------------
categoriser_motif <- function(texte, motifs) {
  if (is.na(texte) || !nzchar(texte)) return(NA_character_)
  if (nrow(motifs) == 0) return("Non categorise")
  t <- norm_cle(texte)
  hit <- motifs$categorie[vapply(motifs$regex, \(r) str_detect(t, regex(r, ignore_case = TRUE)), logical(1))]
  if (length(hit)) paste(unique(hit), collapse = " ; ") else "Non categorise"
}

# Repli quand le CRO n'a pas de rubrique Indication : phrases du texte qui décrivent un motif
# (regex des motifs), hors antécédents, hors lignes du dispositif suivi et hors lignes de tableau.
indication_dans_texte <- function(lignes, exclure, motifs) {
  if (!length(lignes) || !nrow(motifs)) return(NA_character_)
  garder <- setdiff(seq_along(lignes), exclure)
  l <- lignes[garder]
  k <- norm_cle(l)
  ok <- !str_detect(l, "\\|") & !str_detect(k, "\\b(antecedents?|atcd|ant)\\b") & nchar(l) <= 400
  hit <- ok & vapply(k, \(x) any(vapply(motifs$regex, \(r) str_detect(x, regex(r, ignore_case = TRUE)), logical(1))), logical(1))
  if (!any(hit)) return(NA_character_)
  paste(head(str_trunc(str_squish(l[hit]), 250), 2), collapse = " / ")
}

# ---------------------------------------------------------------------
# HTML annoté (surlignage dans les seuls noeuds texte)
# ---------------------------------------------------------------------
echapper_regex <- function(x) str_replace_all(x, "([\\^$.|?*+()\\[\\]{}\\\\/-])", "\\\\\\1")

html_echappe <- function(x) x |> str_replace_all("&", "&amp;") |> str_replace_all("<", "&lt;") |> str_replace_all(">", "&gt;")

style_annotation <- paste0(
  "<style>body{background:#ffffff !important;}",
  "mark.dispositif{background:#ffd43b;color:#000;font-weight:bold;padding:0 2px;}",
  "mark.lot{background:#69db7c;color:#000;font-weight:bold;padding:0 2px;}",
  "mark.produit{background:#a5d8ff;color:#000;padding:0 2px;}</style>"
)

annoter_html <- function(html, brut, termes) {
  if (html_inutilisable(html)) {
    html <- paste0("<html><head></head><body><pre style=\"white-space:pre-wrap;font-family:sans-serif\">",
                   html_echappe(coalesce(brut, "")), "</pre></body></html>")
  }
  html <- str_replace_all(html, "(?si)<script.*?</script>", "")
  # termes : vecteur nommé terme -> classe (dispositif, lot, produit)
  termes <- termes[!is.na(names(termes)) & nzchar(names(termes))]
  termes <- termes[!duplicated(tolower(names(termes)))]
  if (length(termes)) {
    t_ord <- names(termes)[order(-nchar(names(termes)))]
    classe_de <- setNames(unname(termes), tolower(names(termes)))
    motif <- paste0("(?i)(?<![A-Za-z0-9])(", paste(echapper_regex(t_ord), collapse = "|"), ")(?![A-Za-z0-9])")
    tags  <- regmatches(html, gregexpr("<[^>]*>", html))[[1]]
    texte <- regmatches(html, gregexpr("<[^>]*>", html), invert = TRUE)[[1]]
    texte <- vapply(texte, function(s) {
      if (!nzchar(s)) return(s)
      m <- gregexpr(motif, s, perl = TRUE)
      regmatches(s, m) <- lapply(regmatches(s, m), \(v) sprintf("<mark class=\"%s\">%s</mark>", classe_de[tolower(v)], v))
      s
    }, character(1), USE.NAMES = FALSE)
    html <- paste0(c(rbind(texte, c(tags, ""))), collapse = "")
  }
  if (str_detect(html, "(?i)</head>")) sub("(?i)</head>", paste0(style_annotation, "</head>"), html, perl = TRUE)
  else paste0(style_annotation, html)
}

# Termes du dispositif à surligner : tels quels, sans accent, et avec les accents écrits en entités HTML
termes_dispositif_html <- function(cfg) {
  t <- c(cfg$dispositif$codes_produit, cfg$dispositif$mots_cles)
  ent <- c("\u00e9" = "&eacute;", "\u00e8" = "&egrave;", "\u00ea" = "&ecirc;", "\u00e0" = "&agrave;", "\u00e2" = "&acirc;",
           "\u00e7" = "&ccedil;", "\u00ee" = "&icirc;", "\u00f4" = "&ocirc;", "\u00fb" = "&ucirc;")
  v <- unique(c(unlist(lapply(t, variantes_terme)), if (length(t)) str_replace_all(tolower(t), ent)))
  setNames(rep("dispositif", length(v)), v)
}

# Autres documents du séjour : texte en lignes et HTML annoté, sans interprétation
analyser_autres_documents <- function(docs, cfg) {
  if (is.null(docs)) return(NULL)
  termes <- termes_dispositif_html(cfg)
  if (nrow(docs)) progres_debut(nrow(docs), "Autres documents lus")
  res <- lapply(seq_len(nrow(docs)), function(i) {
    h <- docs$TEXTE_AFFICHAGE[[i]]; b <- docs$TEXTE[[i]]
    r <- tryCatch({
      mode <- mode_lecture(h, b)
      list(mode, paste(doc_to_lines(h, b, mode, accents = TRUE), collapse = "\n"), annoter_html(h, b, termes), NA_character_)
    }, error = function(e) list(NA_character_, NA_character_, NA_character_, conditionMessage(e)))
    progres(i)
    r
  })
  col <- function(j) vapply(res, \(r) as.character(r[[j]]), character(1))
  out <- docs |> select(-TEXTE_AFFICHAGE, -TEXTE) |>
    mutate(MODE_LECTURE = col(1), TEXTE_LIGNES = col(2), HTML_ANNOTE = col(3), ERREUR_ANALYSE = col(4), DATE_DOC = DATESIGNATURE)
  log_msg("Autres documents lus : ", nrow(out), " (", sum(!is.na(out$ERREUR_ANALYSE)), " erreur(s))")
  out
}

# ---------------------------------------------------------------------
# Analyse d'un document
# ---------------------------------------------------------------------
analyser_document <- function(html, brut, cfg) {
  mode <- mode_lecture(html, brut)
  lignes <- doc_to_lines(html, brut, mode)
  dico <- cfg$rubriques_cro
  rub <- decouper_rubriques(lignes, dico)
  # Lignes du dispositif suivi, puis reste du matériel (autres produits, CIBLE = FALSE)
  cible <- extraire_lignes_dispositif(lignes, cfg$dispositif)
  reste <- setdiff(seq_along(lignes), cible$N_LIGNE)
  autres <- extraire_materiel(lignes[reste], cfg$dispositif$regex_code_produit) |> mutate(N_LIGNE = reste[N_LIGNE])
  mat <- bind_rows(cible, autres |> mutate(CIBLE = FALSE))

  texte_norm <- norm_cle(paste(lignes, collapse = " "))
  termes_dispo <- c(cfg$dispositif$codes_produit, cfg$dispositif$mots_cles, cfg$dispositif$lots_suivis)
  # mention du dispositif : référence, mot-clé ou marqueur de libellé
  trouves <- termes_dispo[vapply(norm_cle(termes_dispo), \(t) str_detect(texte_norm, paste0("\\b", t, "\\b")), logical(1))]

  indication <- rub$VALEUR[rub$CONCEPT == "INDICATION" & nzchar(rub$VALEUR)]
  indication <- if (length(indication)) paste(unique(indication), collapse = " / ") else NA_character_
  valeur_rub <- function(concept) {
    v <- rub$VALEUR[rub$CONCEPT == concept & nzchar(rub$VALEUR)]
    if (length(v)) paste(unique(v), collapse = " / ") else NA_character_
  }
  acte_cro <- valeur_rub("ACTE")
  ind_txt <- if (is.na(indication)) indication_dans_texte(lignes, cible$N_LIGNE, cfg$motifs) else NA_character_
  # antibiotiques cités dans le CRO (liste de la configuration)
  atb <- norm_cle(cfg$antibiotiques %||% character(0))
  atb_trouves <- atb[vapply(atb, \(a) str_detect(texte_norm, paste0("\\b", a, "\\b")), logical(1))]

  termes_html <- c(
    termes_dispositif_html(cfg),
    setNames(rep("lot", sum(!is.na(mat$LOT[mat$CIBLE]))), mat$LOT[mat$CIBLE & !is.na(mat$LOT)]),
    setNames(rep("produit", nrow(mat)), mat$CODE_PRODUIT),
    { v <- unique(na.omit(mat$VARIANTE_MOT_CLE)); setNames(rep("dispositif", length(v)), v) }
  )

  list(
    MODE_LECTURE          = mode,
    NB_LIGNES             = length(lignes),
    TEXTE_LIGNES          = paste(doc_to_lines(html, brut, mode, accents = TRUE), collapse = "\n"),   # pour la lecture
    DATE_INTERVENTION_CRO = date_intervention_cro(rub, lignes),
    MENTION_DISPOSITIF    = length(trouves) > 0 || nrow(cible) > 0,
    TERMES_TROUVES        = paste(trouves, collapse = ", "),
    INDICATION            = indication,
    INDICATION_TEXTE      = ind_txt,
    MOTIF_CATEGORIE       = categoriser_motif(coalesce(indication, ind_txt), cfg$motifs),
    MOTIF_SOURCE          = if (!is.na(indication)) "Rubrique indication" else if (!is.na(ind_txt)) "Texte du CRO" else NA_character_,
    ACTE_CRO              = acte_cro,
    TYPE_INTERVENTION_CRO = categoriser_motif(paste(coalesce(acte_cro, ""), coalesce(indication, "")),
                                              cfg$types_intervention %||% data.frame(categorie = character(0), regex = character(0))),
    ANTIBIOTIQUES_CRO     = if (length(atb_trouves)) paste(atb_trouves, collapse = ", ") else NA_character_,
    TEMPS_SCOPIE          = valeur_rub("SCOPIE"),
    SONDES_VERIFIEES      = valeur_rub("SONDES"),
    LABELS_INCONNUS       = paste(unique(rub$LABEL[!rub$CONNU]), collapse = " ; "),
    HTML_ANNOTE           = annoter_html(html, brut, termes_html),
    rubriques             = rub,
    materiel              = mat
  )
}

# Analyse de tous les documents -> documents, rubriques, materiel
analyser_documents <- function(docs, cfg) {
  if (nrow(docs) == 0) {
    documents <- docs |> select(-any_of(c("TEXTE_AFFICHAGE", "TEXTE"))) |>
      assurer_colonnes(list(MODE_LECTURE = NA_character_, NB_LIGNES = NA_integer_, TEXTE_LIGNES = NA_character_,
                            DATE_INTERVENTION_CRO = as.Date(NA), MENTION_DISPOSITIF = NA, TERMES_TROUVES = NA_character_,
                            INDICATION = NA_character_, INDICATION_TEXTE = NA_character_, MOTIF_SOURCE = NA_character_,
                            MOTIF_CATEGORIE = NA_character_, LABELS_INCONNUS = NA_character_,
                            ACTE_CRO = NA_character_, TYPE_INTERVENTION_CRO = NA_character_, ANTIBIOTIQUES_CRO = NA_character_,
                            TEMPS_SCOPIE = NA_character_, SONDES_VERIFIEES = NA_character_,
                            HTML_ANNOTE = NA_character_, ERREUR_ANALYSE = NA_character_, DATE_DOC = as.Date(NA)))
    log_msg("CRO analysés : 0")
    return(list(documents = documents, rubriques = tibble(), materiel = tibble()))
  }
  f <- function(h, b) tryCatch(analyser_document(h, b, cfg),
                               error = function(e) list(ERREUR = conditionMessage(e)))
  workers <- as.integer(cfg$technique$workers %||% 1)
  res <- if (workers > 1 && requireNamespace("furrr", quietly = TRUE)) {
    future::plan(future::multisession, workers = workers)
    on.exit(future::plan(future::sequential), add = TRUE)
    log_msg("  Lecture de ", nrow(docs), " CRO en parallele sur ", workers, " processus (barre dans la console R)")
    furrr::future_map2(docs$TEXTE_AFFICHAGE, docs$TEXTE, f, .progress = TRUE,
                       .options = furrr::furrr_options(packages = c("dplyr", "stringr", "stringi", "tibble")))
  } else {
    progres_debut(nrow(docs), "CRO lus")
    lapply(seq_len(nrow(docs)), function(i) {
      r <- f(docs$TEXTE_AFFICHAGE[[i]], docs$TEXTE[[i]])
      progres(i)
      r
    })
  }

  scal <- c("MODE_LECTURE", "NB_LIGNES", "TEXTE_LIGNES", "DATE_INTERVENTION_CRO", "MENTION_DISPOSITIF",
            "TERMES_TROUVES", "INDICATION", "INDICATION_TEXTE", "MOTIF_SOURCE", "MOTIF_CATEGORIE", "LABELS_INCONNUS", "HTML_ANNOTE")
  err <- vapply(res, \(r) r$ERREUR %||% NA_character_, character(1))
  get <- function(nm, defaut) lapply(res, \(r) r[[nm]] %||% defaut)

  documents <- docs |>
    select(-TEXTE_AFFICHAGE, -TEXTE) |>
    mutate(
      MODE_LECTURE          = unlist(get("MODE_LECTURE", NA_character_)),
      NB_LIGNES             = unlist(get("NB_LIGNES", NA_integer_)),
      TEXTE_LIGNES          = unlist(get("TEXTE_LIGNES", NA_character_)),
      DATE_INTERVENTION_CRO = as.Date(unlist(lapply(get("DATE_INTERVENTION_CRO", as.Date(NA)), as.numeric)), origin = "1970-01-01"),
      MENTION_DISPOSITIF    = unlist(get("MENTION_DISPOSITIF", NA)),
      TERMES_TROUVES        = unlist(get("TERMES_TROUVES", NA_character_)),
      INDICATION            = unlist(get("INDICATION", NA_character_)),
      MOTIF_CATEGORIE       = unlist(get("MOTIF_CATEGORIE", NA_character_)),
      INDICATION_TEXTE      = unlist(get("INDICATION_TEXTE", NA_character_)),
      MOTIF_SOURCE          = unlist(get("MOTIF_SOURCE", NA_character_)),
      ACTE_CRO              = unlist(get("ACTE_CRO", NA_character_)),
      TYPE_INTERVENTION_CRO = unlist(get("TYPE_INTERVENTION_CRO", NA_character_)),
      ANTIBIOTIQUES_CRO     = unlist(get("ANTIBIOTIQUES_CRO", NA_character_)),
      TEMPS_SCOPIE          = unlist(get("TEMPS_SCOPIE", NA_character_)),
      SONDES_VERIFIEES      = unlist(get("SONDES_VERIFIEES", NA_character_)),
      LABELS_INCONNUS       = unlist(get("LABELS_INCONNUS", NA_character_)),
      HTML_ANNOTE           = unlist(get("HTML_ANNOTE", NA_character_)),
      ERREUR_ANALYSE        = err,
      DATE_DOC              = coalesce(DATE_INTERVENTION_CRO, DATESIGNATURE)
    )

  ids <- docs$ID_ENTREPOT
  rubriques <- bind_rows(Map(\(r, id) if (!is.null(r$rubriques) && nrow(r$rubriques)) mutate(r$rubriques, ID_ENTREPOT = id, .before = 1), res, ids))
  materiel  <- bind_rows(Map(\(r, id) if (!is.null(r$materiel) && nrow(r$materiel)) mutate(r$materiel, ID_ENTREPOT = id, .before = 1), res, ids))
  if (nrow(materiel)) materiel <- materiel |> left_join(docs |> select(ID_ENTREPOT, IEP), by = "ID_ENTREPOT") |> relocate(IEP, .after = ID_ENTREPOT)

  n_err <- sum(!is.na(err))
  log_msg("CRO analysés : ", nrow(documents), " (", sum(documents$MENTION_DISPOSITIF, na.rm = TRUE),
          " mentionnent le dispositif, ", nrow(materiel), " lignes de matériel, ", n_err, " erreur(s))")
  if ("VARIANTE_MOT_CLE" %in% names(materiel) && any(!is.na(materiel$VARIANTE_MOT_CLE))) {
    v <- sort(table(materiel$VARIANTE_MOT_CLE), decreasing = TRUE)
    log_msg("Variantes orthographiques reconnues (a verifier) : ", paste0(names(v), " (", v, ")", collapse = ", "))
  }
  list(documents = documents, rubriques = rubriques, materiel = materiel)
}
