# Méthode : préremplissage de la grille d'audit RESOMEDIT (enveloppes antibactériennes)

Version de travail du 22/12/2026, à valider par Fabio avant toute modification du moteur.

## Objectif

L'outil ne remplace pas l'auditeur : il **préremplit la grille RESOMEDIT** avec ce qui est sûr, **propose** une réponse
avec sa preuve quand une source existe mais demande un jugement, et **laisse à l'auditeur** ce qui ne peut pas être
automatisé. But : réduire le temps de recueil manuel (environ 5 minutes par dossier dans la grille d'exemple).

Principe : répondre au niveau le plus général qu'on peut affirmer avec certitude ; ne descendre dans le détail que si les
sources concordent ; sinon « à vérifier », avec la raison. Les conformités se calculent à partir des réponses validées.

## Population

Une ligne par **pose** (intervention avec enveloppe). Portes d'entrée :

| Porte | Source | Rôle |
|---|---|---|
| CRO | EDS, recherche plein texte `tyrx`, `tyr-x` (approchée) | Source clinique |
| LPP | CORA `TB_LPP`, code 3412370 | Recoupement facturation (pas la référence : tous les DMI ne sont pas en sus, plus du tout en 2027) |
| Traçabilité bloc (à décider) | HMBloc `GART_LOTS`, articles TYRX | Source structurée de la pose et du lot |

## Sources structurées retenues

| Source | Tables | Contenu utile |
|---|---|---|
| HMBloc : intervention | `BFSI` (+ `PMOUV` pour l'IEP) | `FSI_ACTE` = intervention programmée (« motif de bloc »), septicité, poids/taille, horaires réels |
| HMBloc : traçabilité DMI | `GART_LOTS` + `GARTICLE` (`ART_LIBELLE`) | Articles posés par intervention (`FSI_ID`), lot (`ARTL_NUMLOT`), quantité |
| CORA | `TB_SYNTH_RSS`, `TB_ACTE`, `CCAM_NV`, `TB_LPP` | GHM, DP/DR, DAS (à ajouter), actes CCAM, LPP facturé |
| EDS | `EHOP_PATIENT`, CRO | Âge, sexe ; CRO annoté (preuve) |

Articles TYRX dans `GARTICLE` (rythmologie, comptage du 22/12) :

| ART_ID | Libellé | Taille | Interventions | Période | Lot |
|---|---|---|---|---|---|
| 81414 | #TREILLIS LARGE ANTIBACT ABSORB TYRX CMRM6133INT* | grande 7,4 x 8,5 | 646 | 04/2022 à 11/2026 | 100 % |
| 81864 | #TREILLIS MOYEN ANTIBACT ABSORB TYRX CMRM6122INT* | moyenne 6,3 x 6,9 | 469 | 05/2022 à 11/2026 | 100 % |
| 74988, 74881, 79952, 80564, 74584, 74580 | mêmes références, articles antérieurs | | 2 à 93 | 2021-2022 | 100 % |

Repérage générique : articles dont le libellé contient la référence ou le nom du dispositif (configuration), pas une
liste d'`ART_ID` en dur.

**Confidentialité** : `GART_LOTS` contient nom, prénom, IPP du patient et nom du prescripteur. Ces colonnes ne sont
jamais sélectionnées ; la jointure patient passe par `FSI_ID` puis `PMOUV`.

## Grille : question par question

Niveaux : **P** = prérempli (source structurée), **R** = proposé avec preuve (l'auditeur valide), **A** = auditeur.

| # | Question de la grille | Réponses | Source principale | Contrôle | Niveau |
|---|---|---|---|---|---|
| 1 | Date de pose | date | HMBloc `FSI_DATEDEBUT` de l'intervention tracée | LPP, CRO | P |
| 2 | Âge | < 20 / 20-59 / 60-69 / 70 et + | EDS, âge à la pose | | P |
| 3 | Ciblage PMSI | > 1 enveloppe facturée / GHM 05C14-05C16 / GHM 05C19-05K23 / autre | GHM du RSS + quantité LPP | | P |
| 4 | GHM codé | code + libellé | RSS | | P |
| 5 | Référence de l'enveloppe | moyenne CMRM6122INT / grande CMRM6133INT / sans précision | Article HMBloc | Ligne de traçabilité du CRO | P |
| 6 | DM associé | stim. simple/double/triple ch., déf. simple/double/triple ch., déf. sous-cutané, stim. autre, aucun | Article boîtier HMBloc (libellé : PM SPLE/DBLE CH, DEF. TRIPLE CH, DEF SS CUT, MICRA...) | `FSI_ACTE`, libellé LPP du boîtier | P |
| 7 | Nombre d'enveloppes par opération | nombre | Articles TYRX de l'intervention (quantité) | Lots distincts du CRO | P |
| 8 | Conformité 1 : une seule enveloppe facturée | oui / non | Quantité LPP du séjour pour l'intervention (après dédoublonnage) | Question 7 | P |
| 9 | Indication (situation à haut risque) | remplacement / révision / upgrade / primo CRT-D / autre hors LPPR / non indiqué | `FSI_ACTE` (intervention programmée) | Articles posés (boîtier, sondes), actes CCAM | R |
| 10 | DM concerné par remplacement / révision / upgrade | stim. ou déf. SC/DC/TC | Comme 6 | | P/R |
| 11 | Conformité 2 : indication LPPR | conforme / non | Déduite de 9 validée | | calculé |
| 12 | Justification si hors LPPR | oui / non + texte | Phrases candidates du CRO | | A |
| 13 | CI : lupus (LED) | oui / non / non mentionné | DAS du séjour (M32) | | R |
| 14 | CI : plaie contaminée ou infectée | oui / non | Septicité HMBloc, classe de contamination CORA, DAS (T82.7...) | | R |
| 15 | Conformité 3 | conforme / non | Déduite de 13-14 | | calculé |
| 16 | Facteur de risque | avec / sans / non renseigné | DAS (dénutrition, diabète, démence, infections...) | | R |
| 17 | Données de traçabilité dans le DPI | oui / non | Lot tracé (HMBloc) et lot lu dans le CRO | | P |
| 18 | Traçabilité pour tous les DMI | oui / non | Tous les articles de l'intervention ont un lot | Autres DMI du CRO | P |
| 19 | Remise de la carte d'implant | carte + document / document / carte scannée / aucun | Recherche dans les documents | | R (à construire) |
| 20 | Conformité globale | oui / non | Synthèse | | calculé |

## Décisions du 22/12/2026

1. **HMBloc est la source n° 1** (traçabilité structurée, lot à 100 %). Les CRO du bloc sont vraisemblablement générés
   à partir de HMBloc : ils ne sont donc pas un contrôle indépendant pour le lot. Le LPP reste le contrôle de facturation ;
   une pose vue par le LPP ou le CRO mais absente de HMBloc est un constat (« non tracée au bloc »).
2. **Indication (question 9)** : l'intervention programmée (`FSI_ACTE`) donne la réponse ; les articles posés pendant
   l'intervention servent à la vérifier (ex. programmé « changement de boîtier » mais sonde posée : à vérifier).
3. **Diagnostics (questions 13, 14, 16)** : une liste de diagnostics configurable (libellé + codes CIM-10), importable
   ou sélectionnable dans l'application ; plus un score d'Elixhauser par grandes catégories (correspondance publiée).
4. Connexion HMBloc : `getOracleConnectionCustom("eds", user, mdp)`, identifiants lus dans `.Renviron`.

## État de la table `grille` (22/12/2026, `moteur/R/60_grille.r`)

Remplies : date, âge (classes de la grille), ciblage PMSI, GHM, référence (bloc puis CRO), DM associé, nombre
d'enveloppes, une seule facturée et conformité 1, intervention programmée, indication (programmée, vérifiée par les
articles : sinon « Indication : à vérifier » avec la raison), DM concerné, conformité 2, septicité, traçabilité dans le
DPI, traçabilité pour tous les DMI. Vides en attendant les DAS : LED, plaie contaminée, facteur de risque, conformité 3.
Conformité globale : « Non » si une conformité calculée est non conforme, sinon « A completer ».
Règle de l'indication : changement de boîtier -> remplacement ; reprise / révision -> révision ; upgrade -> upgrade ;
primo-implantation d'un défibrillateur triple chambre -> primo CRT-D ; autre primo-implantation -> hors LPPR.

## Concordance des sources (contrôle qualité)

Par pose : `CONCORDANCE_LOT_BLOC_CRO` (Concordant / Partiel / Discordant / Bloc seul / CRO seul),
`CONCORDANCE_REF_BLOC_CRO` (taille de l'enveloppe), `CONCORDANCE_POSE_FACTURE` (enveloppes posées au bloc et
quantité LPP facturée : Facture = pose / Facture > pose / Facture < pose / Pose au bloc, non facture / Facture, non
trace au bloc). Les écarts alimentent les contrôles « Lot bloc / CRO discordant », « Taille d'enveloppe bloc / CRO
discordante », « Facturation LPP differente de la pose ».

## Relecture des documents du séjour (à venir)

Pour les questions sans source structurée : justification hors LPPR (12), LED (13), plaie contaminée (14), facteur de
risque (16), carte d'implant (19). Étape 1 : recherche de termes configurables dans tous les documents du séjour
(courrier de sortie, consultation de rythmologie, observations, CRO), avec l'extrait autour du terme, le type et la date
du document ; l'auditeur valide. Étape 2 éventuelle : LLM local qui propose une réponse citée, sans jamais remplacer la
validation.

## Points encore ouverts

1. Liste de codes CIM-10 des diagnostics de la grille, à valider.
2. Validation sur les séjours de l'onglet « Patients » de la grille remplie à la main.
