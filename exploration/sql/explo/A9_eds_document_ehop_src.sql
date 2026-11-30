-- A9. Colonnes de la table des dates de documents
--     (le dictionnaire indique qu'il faut la joindre pour les dates de réalisation)
select table_name, column_name, data_type
from all_tab_columns
where owner = 'DATA_EDS'
  and table_name = 'DOCUMENT_EHOP_SRC'
order by column_id
