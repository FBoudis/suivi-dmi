-- C3. Structure du catalogue articles LPP (schéma CORA_CCAM)
select table_name, column_name, data_type, column_id
from all_tab_columns
where owner = 'CORA_CCAM'
  and table_name like 'LPP%'
order by table_name, column_id
