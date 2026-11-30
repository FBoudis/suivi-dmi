-- B4. Où est la nomenclature LPP (cible de ID_LPP_NOMENCLATURE / ID_ARTICLE_FOURNISSEUR) ?
select owner, table_name, column_name
from all_tab_columns
where column_name in ('ID_LPP_NOMENCLATURE', 'ID_ARTICLE_FOURNISSEUR', 'ID_ARTICLE_DETAIL')
order by owner, table_name
