-- A11. Libellés des types de documents opératoires
select code, code_libelle, nb_doc
from EDBM_EDS.EHOP_THESAURUS
where code_thesaurus = 'NOMENT_TYPE_DOC'
  and regexp_like(code || ' ' || code_libelle, 'CRO|op[eé]ra|bloc|interv', 'i')
order by nb_doc desc nulls last
