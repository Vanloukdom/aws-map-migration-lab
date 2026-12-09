variable "name" {
  description = "Préfixe des noms de ressources"
  type        = string
}

variable "cidr_block" {
  description = "Plage d'adresses du VPC"
  type        = string
  default     = "10.20.0.0/16"
}

variable "log_retention_days" {
  description = "Durée de conservation des flow logs"
  type        = number
  default     = 30
}
