-- A12. Où est DOCUMENT_EHOP_SRC (A9 vide : autre schéma ou droits ?)
select owner, table_name
from all_tables
where table_name like '%EHOP_SRC%' or table_name like '%DOC_SOURCE%'
order by owner, table_name
