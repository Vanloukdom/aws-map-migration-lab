output "state_bucket" {
  description = "Bucket à renseigner dans terraform/envs/dev/backend.hcl"
  value       = aws_s3_bucket.tfstate.bucket
}

output "github_actions_role_arn" {
  description = "ARN à enregistrer dans le secret GitHub AWS_ROLE_ARN"
  value       = aws_iam_role.github_actions.arn
}
