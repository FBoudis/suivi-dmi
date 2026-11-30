select
    ee.id_entrepot,
    ee.id_pat,
    ep.datenais,
    epm.ipp,
    esm.iep,
    ee.uf code_uf,
    ee.titre,
    ee.type_doc,
    et.texte,
    ee.texte_affichage,
    es.date_entree,
    es.date_sortie
from EDBM_EDS.EHOP_ENTREPOT ee
    INNER JOIN EDBM_EDS.EHOP_TEXTE et
        on ee.id_entrepot=et.id_entrepot
    INNER JOIN EDBM_EDS.EHOP_SEJOUR es
        on ee.id_sej=es.id_sej
    INNER JOIN EDBM_EDS.EHOP_PATIENT ep
        on ee.id_pat = ep.id_pat
    INNER JOIN edbm_zpat.EHOP_SEJOUR_MAPPING esm
        on es.id_sej=esm.id_sej
    INNER JOIN edbm_zpat.EHOP_PATIENT_MAPPING epm
        on ee.id_pat=epm.id_pat
where
    ee.id_entrepot in (:ID_DOC:)
    and es.date_sortie between '01/01/2024' and '01/06/2024'
    and epm.retrait = '0'
    and ET.CONTEXTE = 'texte'
    AND ET.CERTITUDE = '1'
    AND ET.RANG_CONTEXTE = '1'
    AND ee.type_doc not in ('RSS','RUM','LN:11502-2','SSS','DI','HISTORIQUE')
    
