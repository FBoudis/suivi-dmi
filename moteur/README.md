# Moteur d'extraction « dispositif » (R)

Moteur générique qui, à partir d'une **liste d'IEP**, de **codes LPP** et/ou d'une **recherche dans les CRO**,
reconstitue les **poses** d'un dispositif médical et les enrichit (séjour, RSS, actes, bloc, CRO, lot).
Il est piloté par un fichier JSON écrit par le formulaire de l'application Streamlit ; préréglage TYRX fourni.

## Arborescence

```
moteur/
├── run_extraction.r     point d'entrée unique
├── config/tyrx.json     préréglage TYRX (sert de modèle au formulaire)
├── R/                   fonctions (aucun effet de bord au chargement)
│   ├── 00_utils.r       journal, statut, lecture/validation de la config, helpers SQL
│   ├── 10_entrees.r     portes d'entrée : liste d'IEP, LPP, CRO
│   ├── 20_extraction.r  CORA (séjours/RSS, LPP, bloc, actes, référentiel CCAM) et EDS (patients, CRO)
│   ├── 30_cro.r         lecture des CRO : lignes, rubriques, matériel, lot, HTML annoté
│   ├── 40_poses.r       construction et enrichissement des poses
│   ├── 50_controles.r   anomalies
│   └── 90_export.r      parquet + classeur de relecture
├── sql/                 une requête par fichier, chargée par loadSql()
└── tests/               faux DBConnect2 + données fictives + test de bout en bout
```

## Lancer

Dans RStudio (répertoire de travail = racine du dépôt, `04_STREAMLIT/`) :

```r
source("moteur/run_extraction.r", encoding = "utf-8")
res <- run_extraction("moteur/config/tyrx.json")
View(res$poses)
```

En ligne de commande (c'est ce que fera l'application) :

```
Rscript moteur/run_extraction.r --config chemin/job.json
```

Code de sortie 0 si succès, 1 si erreur. Pendant l'exécution, `status.json` (étape, progression, message)
et `log.txt` sont mis à jour dans le dossier du job. Si la configuration est invalide, `status.json`
est écrit à côté du fichier de configuration avec la liste des erreurs.

**Prérequis** : DBConnect2, `dplyr tidyr purrr stringr stringi tibble jsonlite readxl readr writexl lubridate`,
et pour les sorties parquet **`nanoparquet`** (léger) ou `arrow`. `furrr` est optionnel (lecture des CRO en parallèle).

## Configuration (contrat avec le formulaire)

| Clé | Rôle | TYRX |
|---|---|---|
| `job_id` | nom du dossier de sortie (généré par l'application ; sinon horodatage) | |
| `dispositif.nom` | libellé | `TYRX` |
| `dispositif.codes_lpp` | codes LPP (7 chiffres) | `3412370` |
| `dispositif.codes_produit` | références produit : repèrent la ligne du dispositif dans un CRO (pas utilisées pour trouver les CRO) | `CMRM6133INT`, `CMRM6122INT` |
| `dispositif.mots_cles` | **seuls termes de la recherche des CRO** (porte d'entrée), aussi utilisés dans les lignes de matériel | `tyrx`, `tyr-x` |
| `dispositif.tolerance_orthographe` | lecture des CRO : un mot-clé d'un seul mot (4 lettres et plus) est reconnu à cette distance d'édition près, inversion de 2 lettres comprise (`tyrex`, `tryx`). Variantes dans `VARIANTES_CRO` et dans le log | `1` |
| `dispositif.recherche_approchee` | recherche des CRO : `fuzzy` Oracle Text sur les mots-clés d'un seul mot (exact pour `tyr-x`) | `true` |
| `dispositif.lots_suivis` | lots d'intérêt, signalés par `LOT_SUIVI` (pas utilisés pour trouver les CRO) | `R220525` |
| `dispositif.marqueurs_ligne` | regex sur le libellé (minuscules sans accents) qui repèrent aussi la ligne du dispositif | `treillis.*antibact`, `envelop.*antibact` |
| `dispositif.regex_lot` | format attendu du lot (sert à lire un lot sans le mot « lot » et au niveau de confiance) | `R\d{6}` |
| `dispositif.regex_code_produit` | format générique des références des autres produits (reste du matériel) | `\b[A-Z]{2,6}\d[A-Z0-9]{2,}\b` |
| `entree.iep` / `entree.fichier_iep` | porte 1 : IEP saisis et/ou fichier xlsx/csv (colonne `IEP` ou 1re colonne) | |
| `entree.lpp` | porte 2 : séjours ayant consommé un code LPP sur la période | `true` |
| `entree.cro` | porte 3 : CRO mentionnant un code produit ou un mot-clé | `true` |
| `perimetre.date_debut` / `date_fin` | période (date de pose) | 2023-01-01 / 2026-12-31 |
| `perimetre.type_doc_regex` | types de documents lus | `^CRO` (CRO et CRO_ASIP) |
| `perimetre.exclure_opposition` | exclut les patients de `noyau_eds.patients_opposition` | `false` |
| `regles.tolerance_jours` | écart maximal pose / intervention bloc / CRO | `3` |
| `regles.dedoublonner_lpp` | une ligne par séjour x code x date (doublons 2024) | `true` |
| `types_intervention` | tableau `categorie` / `regex` appliqué à la rubrique « Actes » du CRO (et à l'indication) -> `TYPE_INTERVENTION_CRO` | 5 catégories |
| `types_dispositif` | tableau `categorie` / `regex` appliqué au libellé du bloc -> `TYPE_DISPOSITIF_BLOC` | stimulateur, DAI, CRT... |
| `bloc.actif`, `bloc.secteurs` | **source n° 1** (HMBloc) : interventions des secteurs (facultatifs) et interventions où le dispositif est tracé ; demande `technique.connexions.bloc` | `false`, `RYTHMOLOGIE` |
| `bloc.regex_article` | libellé (catalogue `GARTICLE`) des articles du dispositif suivi ; par défaut, les références et mots-clés du dispositif | `TYRX\|TREILLIS.*ANTIBAC` |
| `bloc.references` | `categorie` / `regex` sur le libellé de l'article du dispositif -> `REFERENCE_BLOC` et `REFERENCE_CRO` (mêmes règles des deux côtés) ; par défaut une catégorie par code produit | grande CMRM6133INT, moyenne CMRM6122INT |
| `bloc.articles_associes` | autres articles de la même intervention : `categorie` / `regex` / `groupe` (facultatif) sur le libellé, première ligne reconnue retenue -> `ARTICLES_ASSOCIES_BLOC`. Remplace `bloc.regex_sonde` et `bloc.dm_associe` | groupes `Sonde` et `Boitier` (utilisés par la grille) |
| `documents.mode` | autres documents du séjour : `aucun`, `comptage` (types et nombres, aucun texte lu) ou `complet` (texte et HTML annoté) | `comptage` |
| `documents.type_doc_regex` | types à prendre ; distinct de `perimetre.type_doc_regex`, qui trouve les poses. Les CRO déjà lus sont exclus | `.` (tous) |
| `documents.categories` | `categorie` / `regex` sur type et titre, pour ranger l'explorateur ; sinon le type de l'entrepôt | |
| `grille` | grille d'audit facultative ; aucune par défaut | `resomedit_tyrx` |
| `technique.connexions.<nom>` | un nom pour `getOracleConnection()`, ou `{"fonction": ..., "arguments": [...]}` ; un argument `env:NOM` est lu dans la variable d'environnement `NOM` (`.Renviron`), **jamais d'identifiant ni de mot de passe dans le JSON** | bloc : `getOracleConnectionCustom("eds", env:HMBLOC_USER, env:HMBLOC_MDP)` |
| `antibiotiques` | molécules cherchées dans le CRO -> `ANTIBIOTIQUES_CRO` (antibioprophylaxie) | cefazoline, vancomycine... |
| `motifs` | tableau `categorie` / `regex` appliqué à l'indication (texte en minuscules sans accents) | 6 catégories |
| `rubriques_cro` | optionnel : tableau `CONCEPT` / `REGEX` des rubriques du CRO (défaut : dictionnaire de 09_parametre_audit.r) | |
| `technique.*` | chemin DBConnect2, dossier de sortie, noms des connexions, taille des paquets de documents, `workers` | |

## Ajouter un dispositif

Copier `config/prothese_hanche.json` (préréglage à compléter : codes LPP et références du CHU) et renseigner au minimum
le nom et un moyen de trouver les poses (codes LPP, mots-clés ou bloc). Le code ne change pas.
Les colonnes à proposer dans l'interface sont décrites dans `catalogue.json` (colonne de `poses.parquet`, source, libellé).

## Règles de construction

1. **Pose** = séjour x date. Sources : lignes `TB_LPP` du code (date de consommation, dédoublonnées) et
   CRO mentionnant le dispositif. Un CRO à moins de `tolerance_jours` d'une pose LPP y est rattaché ;
   sinon il crée une pose « CRO sans LPP » datée par la rubrique *Date de l'intervention* du CRO
   (à défaut, la date de signature). Les IEP de la liste sans pose apparaissent en « Séjour sans pose repérée ».
2. **Intervention bloc** (`TB_INTERVENTION`) : la plus proche de la date de pose dans la tolérance ;
   à écart égal, celle qui porte des actes classants.
3. **Actes** : ceux de l'intervention (`NO_INTERVENTION_CCAM`), sinon ceux du séjour réalisés le jour de la pose.
   Classant et libellé via `CORA_CCAM.CCAM_NV` (et non `CORA_REC.CDAM`, ancien catalogue des actes), joint sur une clé normalisée (7 caractères alphanumériques en majuscules).
4. **RSS** : celui qui couvre la date de pose (GHM, DP, DR), sinon le RSS unique du séjour. **UF** du mouvement à la date de pose.
5. **CRO de la pose** : le CRO mentionnant le dispositif le plus proche, sinon le CRO du séjour le plus proche.
   Indication = rubrique *Indication / Motif*, catégorisée par `motifs`.
6. **Dispositif et lot** : une ligne du CRO est celle du dispositif si elle contient une référence, un mot-clé
   ou un marqueur de libellé. Lot : après le mot « lot », sinon un identifiant au format `regex_lot` sur la ligne,
   sinon « lot » sur l'une des 2 lignes suivantes. `CONFIANCE_LOT` : **Fiable** (format attendu, même ligne,
   un seul lot), **A verifier** (format inattendu, ligne suivante ou plusieurs lots), **Absent**, ou sans CRO.
   Formats réels rencontrés : `1 | 81414 | #TREILLIS LARGE ANTIBACT ABSORB TYRX CMRM6133INT* | CMRM6133INT Lot : R220525`,
   `10/01/2024 | 11:01 | TYRX 7.4CM X 8.5CM - lot R220525`, `05/01/2024 | 09:08 | ENVELOPPE ANTIBACTERIENNE - R220525`,
   `Enveloppe tyrex - r123456`, `NoR123456`, `LotR123456`, code-barres `]C...R123456` (lot lu sans tenir compte de la casse,
   rendu en majuscules). Un lot n'est jamais emprunté à une ligne suivante qui décrit elle-même le dispositif.
   « Absent » distingue une ligne de traçabilité sans lot d'une simple mention du dispositif dans le récit opératoire.
   Le reste du matériel (autres produits) est extrait avec `regex_code_produit` (`CIBLE = FALSE`).
7. **Âge** à la date de pose (date de naissance EDS).

## Sorties (dossier `technique.dossier_sortie/job_id/`, par défaut `../03_LIVRABLES/moteur/` hors dépôt)

| Fichier | Grain | Contenu principal |
|---|---|---|
| `bloc_articles.parquet`, `bloc_interventions.parquet` | article, intervention | traçabilité HMBloc (articles posés : rôle, catégorie, lot, quantité ; sans nom ni prénom ni IPP), onglet « Articles_bloc » |
| `grille.parquet` | pose | seulement si `grille` est renseigné. **Grille RESOMEDIT préremplie** : colonnes et libellés de la grille, sources, raison des « à vérifier » (onglet « Grille » du classeur) ; méthode `docs/grille_audit.md` |
| `poses.parquet` | pose | statut, `TRACE_BLOC`, sources (BLOC, LPP, CRO), traçabilité HMBloc (`REFERENCE_BLOC`, `NB_DISPOSITIF_BLOC`, `LOT_BLOC`, `ARTICLES_ASSOCIES_BLOC`, `AUTRES_ARTICLES_BLOC`, `TOUS_ARTICLES_AVEC_LOT_BLOC`), type d'intervention retenu (`TYPE_INTERVENTION_POSE`, `SOURCE_TYPE_INTERVENTION` : bloc puis CRO), bloc (`ACTE_BLOC`, `TYPE_DISPOSITIF_BLOC`, `SEPTICITE_BLOC`, `IMC_BLOC`, `DUREE_BLOC_MIN`), lot et `CONFIANCE_LOT`, `LOT_SUIVI`, type d intervention (CRO), autres DMI facturés (`AUTRES_DMI_LPP`, libellé LPP) et tracés au CRO (`AUTRES_DMI_CRO`), antibiotiques, temps de scopie, âge, sexe, GHM/racine/DP/DR, actes et acte classant, intervention (heures, salle, ASA, contamination), CRO, indication, motif, produit, lot, prix LPP |
| `actes_pose.parquet` | pose x acte | code, libellé, classant, lien (intervention / même jour) |
| `sejours.parquet` | IEP | portes d'entrée, dates, parcours UF, nb poses, nb CRO, autres DMI en sus |
| `rss.parquet` | RSS | GHM, DP, DR, dates |
| `lpp.parquet` | ligne LPP | tous les DMI en sus des séjours |
| `interventions.parquet`, `actes.parquet` | | données brutes CORA de la population |
| `documents.parquet` | CRO | métadonnées, texte reconstruit pour la lecture (accents gardés), rubriques clés, **`HTML_ANNOTE`** (affichage du CRO avec dispositif, codes produit et lot surlignés) |
| `autres_documents.parquet` | document | `documents.mode = complet` : autres documents du séjour, `CATEGORIE_DOC`, texte et `HTML_ANNOTE`, sans interprétation |
| `types_documents.parquet` | type de document | nombre de documents et de séjours, aucune donnée patient (aussi dans `log.txt`) |
| `materiel.parquet` | ligne de matériel | code produit, libellé, lot, ligne source |
| `rubriques.parquet` | rubrique de CRO | concept, libellé, valeur |
| `liens_cro.parquet` | pose x CRO | CRO mentionnant le dispositif rattachés à chaque pose |
| `controles.parquet` | constat | anomalies (voir ci-dessous) |
| `inclusion.parquet` | IEP | porte(s) d'entrée |
| `<Dispositif> - extraction AAAAMMJJ.xlsx` | | classeur de relecture (sans HTML) |
| `job.json`, `meta.json`, `status.json`, `log.txt` | | paramètres, volumétrie, suivi |

## Contrôles produits

Lignes LPP en double ; dispositif cité au CRO sans ligne LPP ; LPP sans CRO mentionnant le dispositif ;
lot non retrouvé ; aucune intervention bloc ; écart pose / intervention ; RSS non rattaché ; aucun acte ;
aucun acte classant ; IEP introuvable dans CORA ; séjour sans CRO ; erreur d'analyse de CRO ;
libellés de rubrique non reconnus (pour enrichir le dictionnaire) ; jointure référentiel CCAM faible ; patients opposés exclus.

## Tests sans base

```
Rscript moteur/tests/test_moteur.r
Rscript moteur/tests/test_generique.r
```

Faux DBConnect2 et 4 séjours fictifs couvrant les cas : LPP + CRO (HTML positionné), doublon LPP,
lot sur la ligne suivante (texte brut), CRO sans LPP, IEP introuvable. 58 vérifications.
Le second test lance le même moteur sur une prothèse de hanche fictive (27 vérifications) et contrôle
qu'aucun terme propre à TYRX ne reste dans le code.

## Points à vérifier au premier lancement réel

- **Référentiel CCAM** : `CORA_CCAM.CCAM_NV` (`CODE`, `CLASSANT`, `LIBELLE_LONG`). `CORA_REC.CDAM` est l ancien Catalogue des actes médicaux (codes `N032`...), inutilisable pour la CCAM.
- **Unités** : `tb_unite` est jointe sur `id_unite_exec` (actes) et `id_uf_executante` (bloc) ; à confirmer.
- **Recherche plein texte** : les termes sont passés entre accolades à `CONTAINS` (`{tyr-x}`), ce qui neutralise le tiret.
- **Volumétrie CRO** : `technique.chunk_documents` règle la taille des paquets (CLOB) ; `workers` > 1 pour paralléliser la lecture.
