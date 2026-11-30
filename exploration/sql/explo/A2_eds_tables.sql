-- A2. Tables de l'entrepôt (pour repérer des tables de type data / thésaurus)
select owner, table_name, num_rows
from all_tables
where owner in ('EDBM_EDS', 'EDBM_ZPAT')
order by owner, table_name
