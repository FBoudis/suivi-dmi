-- @id: eds_documents_meta
-- Documents (CRO, ou tous types selon :TYPE_DOC_REGEX:) des séjours de la population : métadonnées seules (sans CLOB)
select distinct
    ee.id_entrepot,
    esm.iep,
    epm.ipp,
    ee.type_doc,
    ee.titre,
    ee.uf code_uf,
    ee.datesignature
from EDBM_EDS.EHOP_ENTREPOT ee
    inner join edbm_zpat.EHOP_SEJOUR_MAPPING esm
        on ee.id_sej = esm.id_sej
    inner join edbm_zpat.EHOP_PATIENT_MAPPING epm
        on ee.id_pat = epm.id_pat
where esm.iep in (:IEP:)
  and regexp_like(ee.type_doc, :TYPE_DOC_REGEX:)
  and epm.retrait = '0'
