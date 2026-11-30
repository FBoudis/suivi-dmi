-- @id: eds_cro_entree
-- Porte d'entrée CRO : documents opératoires mentionnant un des termes (recherche plein texte)
-- Fenêtre sur la date de signature élargie de 31 jours (signature postérieure à l'intervention) ;
-- le filtre définitif se fait sur la date de pose.
select distinct
    ee.id_entrepot,
    esm.iep
from EDBM_EDS.EHOP_ENTREPOT ee
    inner join EDBM_EDS.EHOP_TEXTE et
        on ee.id_entrepot = et.id_entrepot
    inner join edbm_zpat.EHOP_SEJOUR_MAPPING esm
        on ee.id_sej = esm.id_sej
    inner join edbm_zpat.EHOP_PATIENT_MAPPING epm
        on ee.id_pat = epm.id_pat
where contains(et.texte, :TEXT_QUERY:) > 0
  and et.contexte = 'texte'
  and et.certitude = '1'
  and et.rang_contexte = '1'
  and epm.retrait = '0'
  and regexp_like(ee.type_doc, :TYPE_DOC_REGEX:)
  and ee.datesignature >= :DATE_DEBUT:
  and ee.datesignature <  :DATE_FIN: + 31
