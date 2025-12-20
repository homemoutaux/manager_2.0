Déploiement des index minimal (évite l'erreur 409):
1) Sauvegarde l'ancien firestore.indexes.json (si tu veux).
2) Remplace-le par celui-ci (ne déclare pas les index 1..7, car ils existent déjà côté projet).
3) Déploie:
   firebase deploy --only firestore:indexes --project notes-agenda-budget
4) Attends que les nouveaux index passent en "Ready" dans la console.