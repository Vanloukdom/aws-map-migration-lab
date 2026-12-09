# Runbook de bascule (cutover) — application legacy

Modèle de runbook utilisé pour chaque vague de migration. Il décrit le passage de l'application
on-premise (Windows Server + SQL Server) vers AWS (ECS Fargate + RDS for SQL Server).

## Rôles

| Rôle | Responsabilité |
| --- | --- |
| Responsable de bascule | Pilote le runbook, prend la décision go/no-go |
| DevOps AWS | Infrastructure, pipelines, déploiement, DNS |
| DBA | Sauvegarde, restauration ou réplication DMS, contrôles de données |
| Référent métier | Tests fonctionnels et validation finale |

## J-7 : préparation

1. Infrastructure cible déployée par la pipeline Terraform, plan sans écart (`No changes`).
2. Réplication des données en place : DMS en full load + CDC, ou restauration d'une sauvegarde de test.
3. Test de bout en bout sur l'environnement cible avec des données récentes.
4. TTL DNS abaissé à 60 secondes pour accélérer la bascule.
5. Communication envoyée aux utilisateurs : date, heure, durée d'indisponibilité.

## J-1 : go/no-go

- [ ] Tests fonctionnels validés par le métier
- [ ] Latence de réplication DMS proche de zéro
- [ ] Alarmes CloudWatch et tableaux de bord opérationnels
- [ ] Plan de retour arrière relu par toute l'équipe
- [ ] Équipe disponible pendant la fenêtre et le lendemain matin

## Jour J : bascule

1. Geler les écritures sur l'application source (mode maintenance).
2. Attendre la fin de la réplication, puis comparer le nombre de lignes des tables clés.
3. Arrêter la tâche DMS.
4. Déployer la version cible de l'application et vérifier `/health` puis `/ready`.
5. Basculer le DNS vers l'ALB.
6. Tests de fumée par le référent métier.
7. Décision finale : validation, ou retour arrière.

## Retour arrière

Déclenché si un test bloquant échoue pendant la fenêtre de bascule.

1. Repointer le DNS vers l'environnement on-premise.
2. Rouvrir les écritures sur la source.
3. Si des écritures ont eu lieu côté AWS : les rejouer vers la source (réplication inverse ou script).
4. Analyse post-mortem avant de replanifier la vague.

## J+1 à J+7 : hypercare

- Surveillance renforcée : erreurs 5xx de l'ALB, CPU et mémoire ECS, connexions RDS.
- Environnement source conservé en lecture seule pendant la période convenue.
- Retour d'expérience intégré au runbook de la vague suivante.
