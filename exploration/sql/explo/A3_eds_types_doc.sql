-- A3. Types de documents présents (RSS, RUM, ... sont déjà des types :
--     un FICHCOMP / DMI / LPP pourrait l'être aussi)
select type_doc, count(*) nb
from EDBM_EDS.EHOP_ENTREPOT
group by type_doc
order by nb desc
