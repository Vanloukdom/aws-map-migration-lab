# Amazon RDS for SQL Server : cible « replatform » de la base on-premise

resource "aws_db_subnet_group" "this" {
  name       = "${var.name}-db"
  subnet_ids = var.subnet_ids
}

resource "aws_security_group" "db" {
  name        = "${var.name}-db"
  description = "SQL Server, accessible uniquement depuis l'application"
  vpc_id      = var.vpc_id
}

resource "aws_vpc_security_group_ingress_rule" "from_app" {
  # count plutôt que for_each : les ID de security groups ne sont connus qu'après création
  count                        = length(var.allowed_security_group_ids)
  security_group_id            = aws_security_group.db.id
  referenced_security_group_id = var.allowed_security_group_ids[count.index]
  ip_protocol                  = "tcp"
  from_port                    = 1433
  to_port                      = 1433
  description                  = "SQL Server depuis l'application"
}

resource "aws_kms_key" "db" {
  description         = "${var.name} - chiffrement RDS"
  enable_key_rotation = true
}

resource "aws_db_instance" "this" {
  identifier     = "${var.name}-sqlserver"
  engine         = var.engine # sqlserver-ex (Express) pour le lab, sqlserver-se en production
  license_model  = "license-included"
  instance_class = var.instance_class

  allocated_storage = var.allocated_storage
  storage_type      = "gp3"
  storage_encrypted = true
  kms_key_id        = aws_kms_key.db.arn

  # Mot de passe généré et stocké par RDS dans Secrets Manager (avec rotation)
  username                    = "appadmin"
  manage_master_user_password = true

  db_subnet_group_name   = aws_db_subnet_group.this.name
  vpc_security_group_ids = [aws_security_group.db.id]
  publicly_accessible    = false
  multi_az               = var.multi_az # non supporté par l'édition Express

  # Journal d'erreurs SQL Server envoyé vers CloudWatch (pas de SQL Agent en édition Express)
  enabled_cloudwatch_logs_exports = ["error"]

  backup_retention_period    = var.backup_retention_days
  auto_minor_version_upgrade = true
  copy_tags_to_snapshot      = true
  deletion_protection        = var.deletion_protection
  skip_final_snapshot        = !var.deletion_protection
  final_snapshot_identifier  = var.deletion_protection ? "${var.name}-sqlserver-final" : null
}
