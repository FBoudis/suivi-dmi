# CLAUDE.md

## Projet

Outil de suivi d'un dispositif médical implantable au CHU de Lille (DIM), démarré pour l'enveloppe
antibactérienne **TYRX** (demande DIMA 3849) : facturable en sus jusqu'en 2026, plus en 2027.
**TYRX est un cas test** : le but est un outil générique de **contrôle qualité à partir des documents de
l'entrepôt** (tout dispositif, tout motif). Rien de spécifique à TYRX dans le code : tout passe par la configuration.
Objectif : un **moteur R générique** (ce dépôt, `moteur/`) appelé par une **application Streamlit** (à construire, `app/`).

L'application doit permettre :
1. un **formulaire** qui écrit la configuration JSON (dispositif, portes d'entrée, période, règles, motifs) et des préréglages ;
2. le lancement du moteur et le suivi (`status.json`, `log.txt`) ;
3. un **rapport population** : poses dans le temps, âge/sexe, GHM et racines, DP/DR, actes et acte classant,
   motifs d'intervention, UF/services, concordance des sources (LPP / CRO / liste), complétude du lot, contrôles ;
4. un **détail par IEP et par pose** : séjour (parcours UF, RSS, GHM, DP/DR), frise des poses, indicateurs,
   et **ouverture du CRO** (`documents.HTML_ANNOTE`, à afficher avec `st.components.v1.html`).

## Emplacement

Le dépôt est le dossier `04_STREAMLIT/` de la demande DIMA 3849 (`01_SOURCES/`, `02_TRAVAIL/`, `03_LIVRABLES/`
sont à côté, **hors dépôt**). Répertoire de travail = racine du dépôt ; les sorties vont dans
`../03_LIVRABLES/moteur/<job_id>/` (`technique.dossier_sortie`). `../02_TRAVAIL/` contient les scripts
d'origine (copie dans `reference/`).

## Architecture

- `moteur/run_extraction.r` : point d'entrée unique. `Rscript moteur/run_extraction.r --config job.json`
  (code retour 0 / 1). Ne contient aucun paramètre en dur : tout vient du JSON.
- Contrat avec l'application : voir `moteur/README.md` (clés de configuration, tables parquet produites, contrôles).
- L'application écrit `job.json` dans `<dossier_sortie>/<job_id>/`, lance le moteur, lit `status.json` puis les `.parquet`.
- Données : CORA (Oracle, schémas `CORA_REC`, `CORA_CCAM`) et EDS eHop (Oracle, `EDBM_EDS`, `EDBM_ZPAT`).
  Synthèse des sources et des choix : `docs/exploration.md`.
- `reference/premiere_iteration/` : scripts de la première analyse descriptive (lecture des CRO reprise dans `moteur/R/30_cro.r`).
- `exploration/` : requêtes et scripts des 4 passes d'exploration.

## Conventions de travail

- **Toutes les requêtes passent par R** avec le package maison **DBConnect2** (hors dépôt, `D:/PackagesR/DBConnect2/main.r`) :
  `getOracleConnection("cora" | "eds")`, `loadSql(chemin)`, `extractData(con, sql, ":PARAM:", list(valeurs))`
  (découpe les longues listes), `currentDbDisconnect(con)`. **Ne pas utiliser `extractData2`** (consigne de Fabio) :
  les CLOB passent aussi par `extractData`, en petits paquets (`requete(..., chunk = n)`).
- Une requête par fichier `.sql`, paramètres de liste `:IEP:`, `:CODE_LPP:`, `:IPP:` ; paramètres scalaires
  (`:DATE_DEBUT:`, `:TYPE_DOC_REGEX:`...) remplacés côté R par `charger_sql()`.
- Colonnes en MAJUSCULES, R tidyverse, pipe natif `|>`, scripts encodés UTF-8 (`source(..., encoding = "utf-8")`).
- Poste Windows aujourd'hui, serveur plus tard : aucun chemin absolu en dur hors configuration.
- Pas d'em dash (—) dans les documents rédigés.

## Données et confidentialité

- **Aucune donnée patient dans le dépôt** : pas de sorties de job, pas d'extraits, pas de captures. `.gitignore` exclut
  `03_LIVRABLES/`, `*.parquet`, `*.xlsx`, `*.rds`, `exploration/resultats/`.
- Fabio ne peut pas partager de données identifiantes : pour diagnostiquer, lui demander des **comptages ou des
  colonnes non identifiantes** (ou `log.txt`, onglet Controles).
- Les tests utilisent des données **fictives** (`moteur/tests/mock_dbconnect.r`, IEP 9000xx).

## Tester

```
Rscript moteur/tests/test_moteur.r          # 54 vérifications, sans base
```

Sous Linux, lancer avec `LANG=C.UTF-8`. Sans `arrow` ni `nanoparquet`, le test écrit des `.rds`.

## État au 21/12/2026 et suite

- [x] Exploration des sources (LPP, bloc, actes, CDAM, CRO)
- [x] Moteur R + test de bout en bout sur données fictives
- [x] Premier lancement réel (21/12) : ORA-01795 (listes découpées par 900 dans `requete()`), violations de protocole
      JDBC (CRO lus en deux temps, reconnexion automatique), barre de progression cli
- [x] Lot TYRX : **R220525 est un lot, pas une référence**. Références réelles CMRM6133INT (large) / CMRM6122INT (moyen) ;
      3 formats de ligne réels (voir README, section Dispositif et lot) ; `CONFIANCE_LOT`, `LOT_SUIVI`
- [x] Modèle de CRO du bloc (771 docs) : rubriques D.M.I./D.M.S./D.M.U. utilisés, scopie, médicaments... reconnues ;
      **pas de rubrique Indication** dans ce modèle -> `TYPE_INTERVENTION_CRO` (rubrique Actes)
- [x] Poses : autres DMI du CRO, antibiotiques cités, temps de scopie ; table `completude`
- [x] Résultats propres (run du 22/12) : référentiel des actes = `CORA_CCAM.CCAM_NV` (acte classant et libellé 96 %) ;
      colonnes vides de CORA retirées ; lot Fiable 742 / A vérifier 2 / Absent 110 (79 traçabilité sans lot, 31 récit
      seul) / sans CRO 164 ; variantes tyrex (64), tryx (15), tirx (1) ; recherche approchée : 1482 CRO, 848 séjours
- [ ] Constats qualité à exploiter : 146 CRO sans ligne LPP, 164 LPP sans CRO citant le dispositif (dont 154 séjours
      sans aucun CRO dans l'entrepôt), 147 doublons LPP (2024) ; indication absente du modèle de CRO du bloc (36 %)
- [x] 22/12 : **HMBloc source n° 1** (méthode : `docs/grille_audit.md`) : porte d'entrée BLOC, poses ancrées sur
      l'intervention où le dispositif est tracé (`GART_LOTS` + `GARTICLE`), LPP rattaché, référence / lot / DM associé /
      sondes depuis les articles ; connexion `getOracleConnectionCustom` avec identifiants en variables d'environnement
- [x] Table `grille` (RESOMEDIT) : indication programmée vérifiée par les articles, conformités 1 et 2 (`60_grille.r`)
- [ ] Suite immédiate : DAS + liste de diagnostics (LED, plaie, facteurs de risque) + Elixhauser -> conformité 3
- [ ] Plus tard : module **risque infectieux** (Elixhauser à partir des DAS, indicateurs configurables) ; reprise /
      infection après la pose (T82.7, poses suivantes) ; motif clinique depuis d'autres documents (courriers)
- [ ] Application Streamlit (`app/`) **après** des résultats propres : formulaire + préréglages, lancement / suivi,
      rapport population, détail IEP / pose, CRO
- [ ] Déploiement serveur (chemins, accès Oracle, authentification : l'application affiche des CRO nominatifs)
