key_words = c(
  "tyrx",
  "tyr-x"
)

strip_html <- function(text) {
  if (is.na(text) || text == "") return(text)
  text %>%
    str_replace_all("(?s)<script.*?</script>", " ") %>%
    str_replace_all("(?s)<style.*?</style>", " ") %>%
    str_replace_all("<[^>]+>", " ")
}

extract_positioned_blocks <- function(html) {
  if (is.na(html) || html == "") return(data.frame())
  pages <- str_match_all(html, "(?s)<div id=\"page\\d+-div\"[^>]*>(.*?)</div>")[[1]]
  if (nrow(pages) == 0) {
    return(data.frame(page = 1, top = 0, left = 0, text = strip_html(html), stringsAsFactors = FALSE))
  }

  parts <- list()
  for (i in seq_len(nrow(pages))) {
    page_html <- pages[i, 2]
    matches <- str_match_all(
      page_html,
      "<p[^>]*style=\"[^\"]*position:absolute;[^\"']*top:([0-9.]+)px;left:([0-9.]+)px;[^\"]*\"[^>]*>(.*?)</p>"
    )[[1]]
    if (nrow(matches) > 0) {
      texts <- matches[, 4]
      texts <- str_replace_all(texts, "(?i)<br\\s*/?>", " ")
      texts <- str_replace_all(texts, "<[^>]+>", " ")
      texts <- str_replace_all(texts, "&#160;|&nbsp;", " ")
      texts <- str_replace_all(texts, "\\s+", " ")
      parts[[length(parts) + 1]] <- data.frame(
        page = i,
        top = as.numeric(matches[, 2]),
        left = as.numeric(matches[, 3]),
        text = texts,
        stringsAsFactors = FALSE
      )
    }
  }

  if (length(parts) == 0) {
    return(data.frame(page = 1, top = 0, left = 0, text = strip_html(html), stringsAsFactors = FALSE))
  }
  df <- do.call(rbind, parts)
  df[order(df$page, df$left, df$top), ]
}

blocks_to_text <- function(blocks) {
  if (is.null(blocks) || nrow(blocks) == 0) return("")
  text <- paste(blocks$text, collapse = " ")
  str_replace_all(text, "\\s+", " ")
}

fallback_text <- function(text_affichage, text_brut) {
  if (is.na(text_affichage)) text_affichage <- ""
  if (is.na(text_brut)) text_brut <- ""
  text_affichage <- str_replace_all(text_affichage, "\\s+", " ")
  if (text_affichage != "" &&
      !str_detect(text_affichage, "^\\s*/data/ehop/5_tmp/html/\\d+\\s*$")) {
    return(text_affichage)
  }
  text_brut <- str_replace_all(text_brut, "\\s+", " ")
  text_brut
}

clean_text <- function(text) {
  text %>%
    tolower() %>%
    stri_trans_general("Latin-ASCII") %>%
    str_replace_all("[\\u2000-\\u200B\\u202F\\u205F\\u3000]", " ") %>% # Normaliser espaces Unicode
    str_replace_all("[\\u2010-\\u2015\\u2212]", "-") %>% # Normaliser les tirets Unicode
    str_replace_all("\u00ad", "") %>% # Supprimer les traits d'union conditionnels
    str_replace_all("([[:alpha:]])-\\s+([[:alpha:]])", "\\1\\2") %>% # Recoller les mots coupés en fin de ligne
    str_replace_all("\u00a0", " ") %>% # Normaliser les espaces insécables
    str_replace_all("\\bpneumopathies\\b", "pneumopathie") %>% # Normaliser pluriels
    str_replace_all("\\bpneumonies\\b", "pneumonie") %>%
    str_replace_all("\\bradiques\\b", "radique") %>%
    str_replace_all("[[:punct:]]+", " ") %>% # Normaliser la ponctuation
    str_replace_all("[\n\r]", " ") %>%
    str_replace_all("\\s+", " ") %>%
    trimws()
}

prepare_keywords <- function(keywords) {
  lapply(keywords, function(k) {
    tokens <- unlist(strsplit(clean_text(k), "\\s+"))
    tokens[nzchar(tokens)]
  })
}

extract_context <- function(text, key_tokens_list, window_size = 25, token_gap = 5) {
  if (is.na(text) || text == "") return(NA)
  text_original <- str_replace_all(text, "\\s+", " ")
  words_original <- unlist(strsplit(text_original, "\\s+"))
  if (length(words_original) == 0) return(NA)

  # Aligner les tokens nettoyes avec les tokens originaux
  clean_word_tokens <- lapply(clean_text(words_original), function(w) {
    t <- unlist(strsplit(w, "\\s+"))
    t[nzchar(t)]
  })
  token_lengths <- vapply(clean_word_tokens, length, integer(1))
  clean_tokens <- unlist(clean_word_tokens, use.names = FALSE)
  orig_index_map <- rep(seq_along(words_original), token_lengths)
  if (length(clean_tokens) == 0) return(NA)

  find_centers <- function(tokens, key_tokens, max_gap) {
    key_len <- length(key_tokens)
    if (key_len == 0) return(integer(0))
    start_positions <- which(tokens == key_tokens[1])
    if (key_len == 1) return(start_positions)

    centers <- integer(0)
    for (start in start_positions) {
      pos <- start
      match_positions <- c(pos)
      ok <- TRUE
      for (k in key_tokens[-1]) {
        next_start <- pos + 1
        next_end <- min(length(tokens), pos + max_gap + 1)
        if (next_start > next_end) {
          ok <- FALSE
          break
        }
        next_range <- next_start:next_end
        next_idx <- next_range[which(tokens[next_range] == k)[1]]
        if (is.na(next_idx)) {
          ok <- FALSE
          break
        }
        pos <- next_idx
        match_positions <- c(match_positions, pos)
      }
      if (ok) {
        centers <- c(centers, match_positions[ceiling(length(match_positions) / 2)])
      }
    }
    centers
  }

  ranges <- list()

  for (key_tokens in key_tokens_list) {
    if (length(key_tokens) == 0 || length(clean_tokens) == 0) next
    centers <- find_centers(clean_tokens, key_tokens, token_gap)
    if (length(centers) == 0) next
    for (center_idx in centers) {
      clean_start <- max(1, center_idx - window_size)
      clean_end <- min(length(clean_tokens), center_idx + window_size)
      orig_start <- orig_index_map[clean_start]
      orig_end <- orig_index_map[clean_end]
      ranges[[length(ranges) + 1]] <- c(orig_start, orig_end)
    }
  }

  if (length(ranges) == 0) return(NA)
  ranges <- do.call(rbind, ranges)
  ranges <- ranges[order(ranges[, 1], ranges[, 2]), , drop = FALSE]

  merged <- list()
  current <- ranges[1, ]
  if (nrow(ranges) > 1) {
    for (i in 2:nrow(ranges)) {
      r <- ranges[i, ]
      if (r[1] <= current[2]) {
        current[2] <- max(current[2], r[2])
      } else {
        merged[[length(merged) + 1]] <- current
        current <- r
      }
    }
  }
  merged[[length(merged) + 1]] <- current

  snippets <- vapply(merged, function(r) {
    paste(words_original[r[1]:r[2]], collapse = " ")
  }, character(1))

  if (length(snippets) > 0) paste(snippets, collapse = " [...] ") else NA
}

detect_indicators <- function(text, keywords) {
  if (is.na(text) || text == "") return(FALSE)  # Gérer les valeurs vides
  return(any(sapply(keywords, function(word) grepl(paste0("\\b", word, "\\b"), text, ignore.case = TRUE))))
}

detect_pattern <- function(text, patterns) {
  if (length(patterns) == 0) return(rep(FALSE, length(text)))
  tn <- clean_text(text)
  pn <- clean_text(patterns)
  # Construire une regex OR en échappant les patterns pour une recherche "fixed"
  # puis autoriser des espaces multiples/punctuations simples
  # Ici on fait simple: on cherche chaque pattern tel quel (insensible aux accents/casse déjà géré)
  sapply(tn, function(t) any(str_detect(t, fixed(pn))))
}

key_tokens_list <- prepare_keywords(key_words)

doc_ = doc %>%
    mutate(TEXTE_POS = future_map_chr(TEXTE_AFFICHAGE, ~ blocks_to_text(extract_positioned_blocks(.x)))) %>%
    mutate(TEXTE_POS = map2_chr(TEXTE_POS, TEXTE, ~ fallback_text(.x, .y))) %>%
    mutate(EXTRAITS = future_map_chr(TEXTE_POS, ~ extract_context(.x, key_tokens_list, window_size = 25))) %>%
    mutate(DOCUMENT = file.path("doc", paste0(IPP, ", ID - ", ID_ENTREPOT, ", Type - ", TYPE_DOC, ".html"))) 

doc_ %>% distinct(IEP)
doc_ %>% distinct(IPP)

