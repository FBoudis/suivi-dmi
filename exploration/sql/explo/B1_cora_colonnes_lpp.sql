-- B1. Colonnes LPP / DMI / FICHCOMP
select owner, table_name, column_name, data_type
from all_tab_columns
where owner = 'CORA_REC'
  and regexp_like(column_name || ' ' || table_name, 'LPP|DMI|FICHCOMP|FICH_COMP|DISPO', 'i')
order by table_name, column_name
