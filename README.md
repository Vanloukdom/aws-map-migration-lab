# AWS MAP Migration Lab

Migration d'une application « legacy » (Windows Server + SQL Server) vers AWS, industrialisée de bout
en bout avec Terraform et des pipelines CI/CD DevSecOps.

Ce lab reproduit à petite échelle un projet de migration du programme **AWS MAP** (Migration
Acceleration Program) : stratégie **replatform**, infrastructure 100 % as code, déploiements
automatisés, sécurité intégrée à la chaîne et runbook de bascule.

## Architecture

```mermaid
flowchart LR
    U[Utilisateurs] --> ALB[Application Load Balancer<br/>subnets publics]
    subgraph VPC["VPC 10.20.0.0/16 — 2 zones de disponibilité"]
        ALB --> ECS[ECS Fargate<br/>2 tâches, subnets privés]
        ECS --> RDS[(RDS for SQL Server<br/>chiffré KMS, privé)]
        ECS --> NAT[NAT Gateway]
    end
    SM[Secrets Manager<br/>mot de passe RDS] -.injecté au démarrage.-> ECS
    ECR[ECR<br/>tags immuables, scan] -.image.-> ECS
    GH[GitHub Actions<br/>OIDC, sans clé] -->|Terraform| VPC
    GH -->|build, scan, deploy| ECR
```

| Brique on-premise | Cible AWS | Stratégie (7R) |
| --- | --- | --- |
| Appli sur Windows Server / IIS | Conteneur sur ECS Fargate | Replatform |
| SQL Server | Amazon RDS for SQL Server | Replatform |
| Mot de passe dans un fichier de config | AWS Secrets Manager | — |
| Déploiement manuel | GitHub Actions (ou GitLab CI) | — |

## Ce que le projet démontre

- **Infrastructure as Code** : modules Terraform réutilisables (`network`, `database`, `ecs-service`),
  state distant S3 chiffré et versionné, verrouillage natif S3.
- **CI/CD** : pipeline infra (fmt, validate, tflint, Checkov, plan, apply après approbation) et
  pipeline applicative (tests, build, scan Trivy, push ECR, déploiement ECS).
- **DevSecOps** : authentification **OIDC** sans clé d'accès, moindre privilège IAM, secrets injectés
  depuis Secrets Manager, chiffrement KMS, conteneur non-root en système de fichiers en lecture seule,
  scans IaC et image bloquants, VPC Flow Logs.
- **Fiabilité** : 2 tâches sur 2 AZ, health checks ALB, rollback automatique (circuit breaker ECS).
- **Migration** : [runbook de bascule](docs/runbook-cutover.md) avec go/no-go et plan de retour arrière.

## Arborescence

```
.
├── app/                        # Application FastAPI + Dockerfile + tests
├── terraform/
│   ├── bootstrap/              # Bucket de state + OIDC GitHub (appliqué une fois)
│   ├── modules/
│   │   ├── network/            # VPC, subnets, NAT, flow logs
│   │   ├── database/           # RDS for SQL Server
│   │   └── ecs-service/        # ALB, cluster, task definition, service
│   └── envs/dev/               # Environnement dev : ECR + appel des modules
├── .github/workflows/          # Pipelines infra et appli
├── .gitlab-ci.yml              # Équivalent GitLab CI de la pipeline infra
├── .checkov.yaml               # Exceptions de sécurité justifiées
├── docs/runbook-cutover.md     # Runbook de bascule
└── docker-compose.yml          # Existant « on-premise » simulé en local
```

## Prérequis

- Un compte AWS et l'AWS CLI configurée avec un profil administrateur (`aws sts get-caller-identity` doit répondre)
- Terraform ≥ 1.10
- Docker
- Un dépôt GitHub pour ce projet

> **Coût** : NAT Gateway, ALB, RDS et Fargate sont payants, environ 3 à 5 $ par jour selon la région
> (à vérifier avec l'AWS Pricing Calculator). Lancer l'étape 8 (destruction) après chaque session.

## Pas à pas

### Étape 1 — Lancer l'existant en local

Simule l'application on-premise avec un vrai SQL Server.

```bash
docker compose up --build
curl http://localhost:8000/
curl -X POST http://localhost:8000/visits
curl http://localhost:8000/visits      # {"total": 1}
docker compose down
```

Tests unitaires :

```bash
cd app
python -m venv .venv && source .venv/bin/activate
pip install -r requirements-dev.txt
pytest -q
cd ..
```

### Étape 2 — Créer le socle (bootstrap)

Crée le bucket de state et le rôle IAM que GitHub Actions assumera via OIDC.

```bash
cd terraform/bootstrap
terraform init
terraform apply -var="github_repository=<ton-compte-github>/aws-map-migration-lab"
```

Noter les deux sorties : `state_bucket` et `github_actions_role_arn`.

> Si le compte AWS possède déjà un fournisseur OIDC GitHub, l'importer au lieu de le recréer :
> `terraform import aws_iam_openid_connect_provider.github arn:aws:iam::<compte>:oidc-provider/token.actions.githubusercontent.com`

### Étape 3 — Configurer le backend de l'environnement dev

```bash
cd ../envs/dev
cp backend.hcl.example backend.hcl            # remplacer bucket par la sortie state_bucket
cp terraform.tfvars.example terraform.tfvars  # mettre ton IP en /32 dans allowed_cidr
terraform init -backend-config=backend.hcl
```

Committer le fichier `.terraform.lock.hcl` généré : il fige la version du provider AWS pour la CI.

### Étape 4 — Créer le registre et pousser la première image

Le service ECS a besoin d'une image existante pour démarrer : on crée d'abord le registre ECR seul.

```bash
terraform apply -target=aws_ecr_repository.app

REPO=$(terraform output -raw ecr_repository_url)
aws ecr get-login-password --region eu-west-3 \
  | docker login --username AWS --password-stdin "${REPO%%/*}"
docker build -t "$REPO:bootstrap" ../../../app
docker push "$REPO:bootstrap"
```

### Étape 5 — Déployer toute l'infrastructure

```bash
terraform plan -out=tfplan
terraform apply tfplan          # environ 15 minutes, RDS étant le plus long
terraform output app_url
```

Vérifier l'application migrée :

```bash
URL=$(terraform output -raw app_url)
curl "$URL/"            # le hostname change d'un appel à l'autre : 2 tâches derrière l'ALB
curl "$URL/ready"       # la base RDS répond
curl -X POST "$URL/visits" && curl "$URL/visits"
```

### Étape 6 — Brancher les pipelines GitHub Actions

1. Pousser le projet sur GitHub :
   ```bash
   git add . && git commit -m "Lab de migration AWS MAP"
   git remote add origin git@github.com:<ton-compte-github>/aws-map-migration-lab.git
   git push -u origin main
   ```
2. Dans **Settings → Secrets and variables → Actions** :
   - secret `AWS_ROLE_ARN` = sortie `github_actions_role_arn`
   - variable `TF_STATE_BUCKET` = sortie `state_bucket`
   - variable `AWS_REGION` = `eu-west-3`
3. Dans **Settings → Environments**, créer l'environnement `dev` et cocher **Required reviewers**
   (avec soi-même) : l'apply Terraform et le déploiement attendront une approbation.

### Étape 7 — Tester les pipelines

- **Infra** : modifier `desired_count` dans `terraform/envs/dev/variables.tf` sur une branche, ouvrir
  une pull request : les contrôles et le plan s'exécutent. Après fusion, approuver l'apply.
- **Appli** : modifier le message de `/` dans `app/main.py` et pousser sur `main` : tests, build,
  scan Trivy, push ECR avec le SHA du commit, puis déploiement progressif sur ECS. Le champ `version`
  de `/` affiche le nouveau SHA.
- **Rollback** : pousser une version qui plante au démarrage. Le circuit breaker ECS détecte les
  tâches en échec et revient automatiquement à la version précédente.

### Étape 8 — Tout détruire

```bash
cd terraform/envs/dev
terraform destroy
# optionnel, en dernier : le socle (vider d'abord le bucket de state, versions comprises)
```

## Choix techniques

| Choix | Raison |
| --- | --- |
| Fargate plutôt qu'ECS sur EC2 | Aucun serveur à patcher, facturation à la tâche |
| `manage_master_user_password` | RDS génère le mot de passe et le range dans Secrets Manager : il n'apparaît ni dans le code ni dans le state |
| `ignore_changes = [task_definition]` | La pipeline applicative publie les révisions ; Terraform gère le reste du service |
| Tags d'image immuables (SHA) | Chaque déploiement est traçable et réversible |
| Apply du plan relu (artefact) | Ce qui est appliqué est exactement ce qui a été approuvé |
| Une seule NAT Gateway | Coût du lab ; une par AZ en production |
| SQL Server Express | Coût du lab ; Standard en Multi-AZ en production |

## Pistes d'amélioration

- HTTPS : nom de domaine Route 53, certificat ACM, redirection 80 → 443, WAF sur l'ALB
- Migration des données avec AWS DMS (full load + CDC) depuis le SQL Server local
- Environnement `prod` (`terraform/envs/prod`) dans un compte AWS séparé
- Rôles CI distincts : lecture seule pour les pull requests, écriture pour l'apply
- Autoscaling du service ECS sur le CPU ou le nombre de requêtes de l'ALB
- Alarmes CloudWatch (5xx ALB, CPU RDS) et tableau de bord
