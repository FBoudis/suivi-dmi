-- @id: hmbloc_interventions
-- Interventions du bloc (HMBloc, lien @hmbloc de la connexion « bloc ») sur la période : celles des secteurs
-- configurés ET toutes celles où un article du dispositif a été tracé (quel que soit le secteur).
-- Pas de liste d'IEP à travers le lien (trop lent) : le rapprochement se fait dans R.
-- Non repris : FSI_MOTIF et PMOUV.MP_PATHOLOGIE (vides), FSI_LIBELLE (commentaire libre propre au patient).
select
    trim(m.mp_clenipcomp) iep,
    b.fsi_id,
    b.fsi_datedebut,
    b.fsi_hdebutr,
    b.fsi_hfinr,
    b.fsi_secteurlib,
    b.fsi_acte,
    b.fsi_septicite,
    b.fsi_reprise,
    b.fsi_poids,
    b.fsi_taille
from bfsi@hmbloc b
    inner join pmouv@hmbloc m
        on b.mp_id = m.mp_id
where b.fsi_datedebut >= :DATE_DEBUT:
  and b.fsi_datedebut <  :DATE_FIN: + 1
  and (b.fsi_secteurlib in (:SECTEURS:)
       or b.fsi_id in (select a.fsi_id
                       from gart_lots@hmbloc a
                           inner join garticle@hmbloc g on g.art_id = a.art_id
                       where regexp_like(upper(g.art_libelle), :REGEX_ARTICLE:)))
