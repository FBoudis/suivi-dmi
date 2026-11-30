-- A7. Contenu du thésaurus 'PMSI' (le dictionnaire ne le détaille pas :
--     FICHCOMP / DMI y sont-ils ? DP/DR distingués ?)
select code, code_libelle, niveau, nb_doc
from EDBM_EDS.EHOP_THESAURUS
where code_thesaurus = 'PMSI'
order by nb_doc desc nulls last
