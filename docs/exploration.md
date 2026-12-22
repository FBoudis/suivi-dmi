# Exploration des sources (30/11/2026)

Synthèse des 4 passes d'exploration (`exploration/`). Seuls des métadonnées et des comptages
agrégés ont été remontés ; aucune donnée patient.

## Où sont les informations

| Besoin | Source retenue | Remarques |
|---|---|---|
| Codes LPP consommés | `CORA_REC.TB_LPP` (`ID_UNITE` jamais renseigné : pas d'UF de consommation) | Recueil des DMI en sus : `CODE_LPP`, `ID_SEJOUR`, `DATE_CONSOMMATION`, `QTE_LPP`, prix. **Code article, lot, `NO_INTERVENTION_CCAM`, indication et statut vides à 100 %.** |
| Libellé LPP | `CORA_CCAM.LPP` | `LIB_LPP`, `REF_COMMERCIALE`, flags T2A |
| Lot du dispositif | **CRO uniquement** | Extraction texte : code produit, libellé, lot |
| Bloc | `CORA_REC.TB_INTERVENTION` | 70 000 à 80 000 interventions / an ; ~90 % avec `NO_INTERVENTION_CCAM` ; date et entrée en salle, classe de contamination. **Comptage du 21/12 (depuis 2024, 237 686 interventions)** : début 7, fin 9, sortie de salle 1 334, salle 0, ASA 692 : inutilisables |
| Actes | `CORA_REC.TB_ACTE` | `CODE_ACTE`, `DATE_ACTE`, `NO_INTERVENTION_CCAM` ; 88 % des interventions depuis 2024 ont des actes liés |
| Acte classant | `CORA_CCAM.CCAM_NV` | `CODE`, `CLASSANT`, `LIBELLE_COURT`, `LIBELLE_LONG`. **Correction du 21/12** : `CORA_REC.CDAM` est l ancien Catalogue des actes médicaux (codes `N032`...), pas la CCAM, d où l échec de la jointure |
| DP / DR / GHM | CORA (`tb_synth_rss`) | Le thésaurus PMSI de l'EDS a `DP_RSS` / `DR_RSS` vides |
| CRO | EDS `EHOP_ENTREPOT` + `EHOP_TEXTE` | Types `CRO_ASIP` (829 000) et `CRO` (452 000) ; `DATESIGNATURE` disponible |
| Dates de documents | `EDBM_ZDOC.EHOP_DOC_SOURCE` | `DATA_EDS.DOCUMENT_EHOP_SRC` non visible avec le compte actuel |
| Âge, sexe | EDS `EHOP_PATIENT` (`DATENAIS`, `SEXE`) | |
| Oppositions | `noyau_eds.PATIENTS_OPPOSITION` | |
| Pharmacie | `DATA_EDS.ADMIN_MEDICAMENTS` | Aucune trace de TYRX |

Faux ami : `ID_LOT` (toutes les tables EDS) est le lot d'intégration eHop, pas le lot du dispositif.

## TYRX

- Code LPP **3412370** : « ENVELOPPE ANTIBACTERIENNE RESORBABLE, STIMULATEUR, DEFIBRILLATEUR, MEDTRONIC, TYRX ».
- `R220525` n'existe nulle part dans CORA (ni `TB_LPP`, ni catalogue articles) : c'est un motif à chercher
  dans le texte des CRO. Présent dans seulement 12 CRO_ASIP.

| Année | Lignes LPP | Séjours |
|---|---|---|
| 2022 | 1 | 1 |
| 2023 | 201 | 199 |
| 2024 | 485 | 244 |
| 2025 | 221 | 221 |
| 2026 | 205 | 205 |

- 2024 : environ 2 lignes par séjour, cohérent avec le pic global de `TB_LPP` en 2024 (43 000 lignes
  contre ~18 000 les autres années) : probable double import, d'où le dédoublonnage.
- Écart date de consommation / date d'intervention bloc (même séjour) : 0 jour pour 866 séjours,
  1 à 12 séjours entre -3 et +3 jours.
- Actes du jour les plus fréquents : `ZZQK002`, `DEKA001`, `DEKA002`, famille `DELF`, `DEGA003`, `QZQM001`.


## HMBloc (22/12/2026)

Accès par une connexion EDS particulière (lien `@hmbloc`), pas depuis CORA. Table des interventions `BFSI`
(+ `PMOUV` pour l'IEP, `trim(mp_clenipcomp)`). Secteur `RYTHMOLOGIE` : 10 130 interventions depuis 2023.

| Colonne | Remplissage (rythmologie) | Usage |
|---|---|---|
| `FSI_ACTE` | ~100 % | **intervention programmée** (« motif de bloc ») : IMPLANTATION PACE DOUBLE, CHANGEMENT BOITIER DEF... |
| `FSI_SEPTICITE` | 99,5 % | septicité |
| `FSI_POIDS`, `FSI_TAILLE` | 99 % | IMC |
| `FSI_HDEBUTR`, `FSI_HFINR` | 89 % | horaires réels (durée) |
| `FSI_OBS_SERVICE` | 11 % | texte libre |
| `FSI_ACTELIB2` | 5 % | peu utile |
| `FSI_MOTIF`, `PMOUV.MP_PATHOLOGIE` | 0 % | vides |
| `FSI_LIBELLE` | rare | commentaire libre propre au patient (« sous eliquis ») : non repris |

Une liste d'IEP à travers le lien est très lente (`trim` sur la colonne, paquets) : le moteur lit la période et les
secteurs en une requête et rapproche dans R. Tables à explorer plus tard : `FIC_ISO` (fiche infection du site opératoire).
