-- B2. Tables / colonnes des actes CCAM (date de réalisation, activité, classant ?)
select table_name, column_name, data_type
from all_tab_columns
where owner = 'CORA_REC'
  and (regexp_like(table_name, 'ACTE|CCAM', 'i')
       or regexp_like(column_name, 'CCAM|CLASSANT|DATE_REAL', 'i'))
order by table_name, column_name
