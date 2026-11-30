-- A8. Libellés du thésaurus évoquant un dispositif
select code_thesaurus, code, code_libelle, nb_doc
from EDBM_EDS.EHOP_THESAURUS
where regexp_like(code_libelle, 'LPP|DMI|dispositif|implant|tyrx|enveloppe', 'i')
order by nb_doc desc nulls last
