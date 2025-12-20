# Règles & Indexes (mappage 1..7) — prêt à déployer

Ce paquet contient :
- `firestore.rules` — baseline: accès si `request.auth != null` pour les collections `1..7` et la sous-collection `items`
- `storage.rules`   — baseline: accès si `request.auth != null`, avec `match /b/{bucket}/o`
- `firestore.indexes.json` — indexes composites pour `items` et pour `1..7` :
    - (archived, deleted, createdAt, __name__)
    - (deleted, createdAt, __name__)

## Déploiement (sur votre nouveau projet `notes-agenda-budget`)
```powershell
firebase use nab   # si vous avez créé l'alias 'nab' plus tôt
# ou: firebase use notes-agenda-budget

# Sauvegarde des règles actuelles (optionnel)
firebase firestore:rules:get --project notes-agenda-budget > backup_firestore.rules
firebase storage:rules:get   --project notes-agenda-budget > backup_storage.rules

# Déploiement règles + indexes
firebase deploy --only firestore:rules,storage:rules,firestore:indexes --project notes-agenda-budget
```

## Adapter si vos anciennes règles étaient plus strictes
- Si vos anciennes règles utilisaient d'autres conditions (ownership par `request.auth.uid`, champs spécifiques, etc.),
  copiez-les dans `firestore.rules` en **remplaçant** simplement les chemins des collections d'origine par `1..7`.
- Les sous-collections supplémentaires (ex: `agenda`, `priorities`, `tasks`, `bloc_note_archives`) peuvent être ajoutées sur le même modèle :
  ```
  match /{topLevel=1|2|3|4|5|6|7}/{docId}/agenda/{aid} { allow read, write: if request.auth != null; }
  ```

## Vérifications après déploiement
- Console → Firestore → Rules: présence des `match /1` .. `/7` et du bloc `items`.
- Console → Firestore → Indexes: les entrées pour `items` et `1..7` doivent apparaître et s'activer.
- Console → Storage → Rules: racine `match /b/{bucket}/o { ... }`.
- Dans l'app: lecture/écriture OK. Si "PERMISSION_DENIED", ajuster les conditions dans `firestore.rules`.