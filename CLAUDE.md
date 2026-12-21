# CLAUDE.md

## Projet

Outil de suivi d'un dispositif médical implantable au CHU de Lille (DIM), démarré pour l'enveloppe
antibactérienne **TYRX** (demande DIMA 3849) : facturable en sus jusqu'en 2026, plus en 2027.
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
Rscript moteur/tests/test_moteur.r          # 29 vérifications, sans base
```

Sous Linux, lancer avec `LANG=C.UTF-8`. Sans `arrow` ni `nanoparquet`, le test écrit des `.rds`.

## État au 30/11/2026 et suite

- [x] Exploration des sources (LPP, bloc, actes, CDAM, CRO)
- [x] Moteur R + test de bout en bout sur données fictives
- [ ] **Premier lancement réel** (`config/tyrx.json`) : vérifier la jointure CDAM (contrôle « Jointure actes / CDAM faible »),
      les jointures `tb_unite` (`id_unite_exec`, `id_uf_executante`), la recherche plein texte (`CONTAINS` avec accolades),
      le format réel des lignes de matériel et du lot dans les CRO
- [ ] Ajuster le dictionnaire des rubriques et des motifs à partir des contrôles « Libellés de rubrique non reconnus »
- [ ] Application Streamlit (`app/`) : formulaire + préréglages, lancement / suivi, rapport population, détail IEP / pose, CRO
- [ ] Déploiement serveur (chemins, accès Oracle, authentification : l'application affiche des CRO nominatifs)
