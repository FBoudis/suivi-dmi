-- @id: eds_documents
-- Documents opératoires (texte brut + HTML d'affichage) des séjours de la population
select
    ee.id_entrepot,
    esm.iep,
    epm.ipp,
    ee.type_doc,
    ee.titre,
    ee.uf code_uf,
    ee.datesignature,
    et.texte,
    ee.texte_affichage
from EDBM_EDS.EHOP_ENTREPOT ee
    inner join EDBM_EDS.EHOP_TEXTE et
        on ee.id_entrepot = et.id_entrepot
    inner join edbm_zpat.EHOP_SEJOUR_MAPPING esm
        on ee.id_sej = esm.id_sej
    inner join edbm_zpat.EHOP_PATIENT_MAPPING epm
        on ee.id_pat = epm.id_pat
where esm.iep in (:IEP:)
  and regexp_like(ee.type_doc, :TYPE_DOC_REGEX:)
  and epm.retrait = '0'
  and et.contexte = 'texte'
  and et.certitude = '1'
  and et.rang_contexte = '1'
