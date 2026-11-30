-- A1. Colonnes dont le nom évoque LPP / DMI / lot / dispositif
select owner, table_name, column_name, data_type
from all_tab_columns
where owner in ('EDBM_EDS', 'EDBM_ZPAT')
  and regexp_like(column_name, 'LPP|DMI|LOT|DISPO|IMPLANT|PRODUIT|UCD|FICHCOMP', 'i')
order by owner, table_name, column_name
