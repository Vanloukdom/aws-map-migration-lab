variable "region" {
  description = "Région AWS"
  type        = string
  default     = "eu-west-3" # Paris
}

variable "project" {
  description = "Préfixe des ressources"
  type        = string
  default     = "map-lab"
}

variable "github_repository" {
  description = "Dépôt GitHub autorisé à assumer le rôle, au format proprietaire/depot"
  type        = string
}
