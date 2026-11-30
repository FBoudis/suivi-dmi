-- A6. Nomenclatures présentes dans le thésaurus (un 'LPP' ou 'DMI' existe-t-il ?)
select code_thesaurus, libelle_thesaurus, count(*) nb_codes
from EDBM_EDS.EHOP_THESAURUS
group by code_thesaurus, libelle_thesaurus
order by code_thesaurus
