output "app_url" {
  value = "http://${module.app.alb_dns_name}"
}

output "ecr_repository_url" {
  value = aws_ecr_repository.app.repository_url
}

output "ecs_cluster" {
  value = module.app.cluster_name
}

output "ecs_service" {
  value = module.app.service_name
}

output "task_definition_family" {
  value = module.app.task_definition_family
}

output "db_address" {
  value = module.database.address
}
