terraform {
  required_version = ">= 1.10"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.80"
    }
  }
  # Bucket fourni à l'init : terraform init -backend-config=backend.hcl
  backend "s3" {}
}

provider "aws" {
  region = var.region
  default_tags {
    tags = {
      Project     = var.project
      Environment = var.environment
      ManagedBy   = "terraform"
      Migration   = "aws-map" # tag de suivi du programme MAP
    }
  }
}

locals {
  name = "${var.project}-${var.environment}"
}

# ---------- Registre d'images ----------
resource "aws_ecr_repository" "app" {
  name                 = "${local.name}-app"
  image_tag_mutability = "IMMUTABLE"
  force_delete         = true # lab : permet le destroy même avec des images

  image_scanning_configuration {
    scan_on_push = true
  }

  encryption_configuration {
    encryption_type = "KMS"
  }
}

resource "aws_ecr_lifecycle_policy" "app" {
  repository = aws_ecr_repository.app.name
  policy = jsonencode({
    rules = [{
      rulePriority = 1
      description  = "Conserver les 10 dernieres images"
      selection = {
        tagStatus   = "any"
        countType   = "imageCountMoreThan"
        countNumber = 10
      }
      action = { type = "expire" }
    }]
  })
}

# ---------- Socle réseau ----------
module "network" {
  source = "../../modules/network"
  name   = local.name
}

# ---------- Application ----------
module "app" {
  source             = "../../modules/ecs-service"
  name               = local.name
  environment        = var.environment
  vpc_id             = module.network.vpc_id
  public_subnet_ids  = module.network.public_subnet_ids
  private_subnet_ids = module.network.private_subnet_ids
  allowed_cidr       = var.allowed_cidr
  image              = "${aws_ecr_repository.app.repository_url}:${var.initial_image_tag}"
  desired_count      = var.desired_count
  db_host            = module.database.address
  db_port            = module.database.port
  db_secret_arn      = module.database.master_secret_arn
}

# ---------- Base de données ----------
module "database" {
  source                     = "../../modules/database"
  name                       = local.name
  vpc_id                     = module.network.vpc_id
  subnet_ids                 = module.network.private_subnet_ids
  allowed_security_group_ids = [module.app.app_security_group_id]
}
