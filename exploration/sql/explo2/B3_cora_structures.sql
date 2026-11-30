-- B3. Structure complète des tables utiles (intervention, statut LPP, nomenclature CCAM)
select table_name, column_name, data_type, column_id
from all_tab_columns
where owner = 'CORA_REC'
  and table_name in ('TB_LPP_STATUT', 'TB_INTERVENTION', 'CDAM', 'TB_ACTE_MATRICE', 'TB_LPP_MATRICE')
order by table_name, column_id
