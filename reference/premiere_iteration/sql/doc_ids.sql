select
    ee.id_entrepot,
    ee.type_doc
from EDBM_EDS.EHOP_ENTREPOT ee
    INNER JOIN EDBM_EDS.EHOP_TEXTE et
        on ee.id_entrepot=et.id_entrepot
where
    contains(et.texte, q'[
        tyrx OR tyr-x
    ]')>0
    and et.CONTEXTE = 'texte'
    AND et.CERTITUDE = '1'
    AND et.RANG_CONTEXTE = '1'
