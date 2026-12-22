-- @id: hmbloc_interventions
-- Interventions du bloc (HMBloc, via le lien @hmbloc de la connexion « bloc ») sur la période et les secteurs
-- demandés. Pas de liste d'IEP à travers le lien (trop lent) : le rapprochement avec les poses se fait dans R.
-- Colonnes vides en rythmologie (comptage du 22/12/2026) non reprises : FSI_MOTIF, MP_PATHOLOGIE.
-- FSI_LIBELLE (commentaire libre propre au patient) volontairement non repris.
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
  and b.fsi_secteurlib in (:SECTEURS:)
