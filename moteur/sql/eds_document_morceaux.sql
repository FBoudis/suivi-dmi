-- @id: eds_document_morceaux
-- Secours pour un document dont le CLOB ne passe pas d'un bloc (violation de protocole JDBC) :
-- le texte est renvoyé en morceaux de 1000 caractères (VARCHAR2), une ligne par morceau.
-- :COLONNE: = et.texte ou ee.texte_affichage (remplacé côté R)
select
    x.id_entrepot,
    level num_morceau,
    dbms_lob.substr(x.c, 1000, 1 + 1000 * (level - 1)) morceau
from (
    select ee.id_entrepot, :COLONNE: c
    from EDBM_EDS.EHOP_ENTREPOT ee
        inner join EDBM_EDS.EHOP_TEXTE et
            on ee.id_entrepot = et.id_entrepot
    where ee.id_entrepot in (:ID_DOC:)
      and et.contexte = 'texte'
      and et.certitude = '1'
      and et.rang_contexte = '1'
      and rownum = 1
) x
connect by level <= ceil(nvl(dbms_lob.getlength(x.c), 0) / 1000)
