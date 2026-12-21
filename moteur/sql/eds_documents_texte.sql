-- @id: eds_documents_texte
-- Texte brut et HTML d'affichage (CLOB) d'une liste de documents
select
    ee.id_entrepot,
    et.texte,
    ee.texte_affichage
from EDBM_EDS.EHOP_ENTREPOT ee
    inner join EDBM_EDS.EHOP_TEXTE et
        on ee.id_entrepot = et.id_entrepot
where ee.id_entrepot in (:ID_DOC:)
  and et.contexte = 'texte'
  and et.certitude = '1'
  and et.rang_contexte = '1'
