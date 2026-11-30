patient_omedit = pop_info %>%
    distinct(IPP) %>%
    mutate(PATIENT_OMEDIT = 1)

sejour_omedit = pop_info %>%
    distinct(IPP, IEP) %>%
    mutate(SEJOUR_OMEDIT = 1) %>%
    inner_join(data_omedit) %>%
    select(-DATE_ENTREE, -DATE_SORTIE)

omedit_doc = doc_ %>%
    full_join(sejour_omedit)

omedit_not_in_doc = data_omedit %>%
    filter(! IEP %in% doc_$IEP) %>%
    select(-DATE_ENTREE, -DATE_SORTIE) %>%
    inner_join(pop_info) 

omedit_doc_not_in_data = doc_ %>%
    filter(! IEP %in% data_omedit$IEP)

parcours_uf <- function(uf, debut) {
    uf <- as.character(uf[order(debut)])
    paste(rle(uf)$values, collapse = " > ")
}


pop_sejour = pop_info %>%
  mutate(across(any_of(c("DATE_ENTREE", "DATE_SORTIE", "DATE_DEBUT_RSS", "DATE_FIN_RSS",
                         "DATE_DEBUT_MVT", "DATE_FIN_MVT")),
                \(x) as.Date(x, tz = "")))
 
sejour_cora = pop_sejour %>%
  group_by(IEP) %>%
  summarise(
    IPP_CORA          = first(IPP),
    DATE_ENTREE_CORA  = min(DATE_ENTREE, na.rm = TRUE),
    DATE_SORTIE_CORA  = max(DATE_SORTIE, na.rm = TRUE),
    NB_RSS            = n_distinct(RSS),
    NB_RUM            = n_distinct(RUM),
    NB_UF             = n_distinct(CODE_UNITE),
    PARCOURS_UF       = parcours_uf(CODE_UNITE, DATE_DEBUT_MVT),
    .groups = "drop"
  ) %>%
  mutate(DUREE_SEJOUR_CORA = as.numeric(DATE_SORTIE_CORA - DATE_ENTREE_CORA))



# UF traversées par séjour : sert à vérifier que l'UF du document
# appartient bien au parcours du séjour auquel il est rattaché
uf_sejour = pop_sejour %>%
  distinct(IEP, CODE_UF = as.character(CODE_UNITE)) %>%
  mutate(UF_DOC_DANS_SEJOUR = 1)
 
omedit_doc = omedit_doc %>%
  left_join(sejour_cora, by = "IEP") %>%
  mutate(CODE_UF = as.character(CODE_UF)) %>%
  left_join(uf_sejour, by = c("IEP", "CODE_UF")) %>%
  mutate(
    UF_DOC_DANS_SEJOUR = if_else(is.na(ID_ENTREPOT), NA_real_, coalesce(UF_DOC_DANS_SEJOUR, 0)),
    # Contrôle de cohérence des dates EDS / CORA
    ECART_DATE_ENTREE  = as.numeric(as.Date(DATE_ENTREE, tz = "") - DATE_ENTREE_CORA)
  )

