-- @id: hmbloc_articles
-- Traçabilité des articles posés (HMBloc GART_LOTS + catalogue GARTICLE) pour les interventions de la période
-- où un article du dispositif a été tracé (dispositif et articles associés), avec lot et quantité.
-- ATTENTION : GART_LOTS contient nom, prénom, IPP du patient et nom du prescripteur. Ces colonnes ne sont
-- JAMAIS sélectionnées ici ; le lien au séjour passe par FSI_ID (table des interventions).
select
    a.fsi_id,
    a.artl_oid,
    a.art_id,
    g.art_libelle,
    g.art_fablib,
    a.artl_numlot,
    a.artl_numser,
    a.artl_qte
from gart_lots@hmbloc a
    inner join garticle@hmbloc g
        on g.art_id = a.art_id
    inner join bfsi@hmbloc b
        on b.fsi_id = a.fsi_id
where b.fsi_datedebut >= :DATE_DEBUT:
  and b.fsi_datedebut <  :DATE_FIN: + 1
  and a.fsi_id in (select a2.fsi_id
                   from gart_lots@hmbloc a2
                       inner join garticle@hmbloc g2 on g2.art_id = a2.art_id
                   where regexp_like(upper(g2.art_libelle), :REGEX_ARTICLE:))
