variable "name" {
  type = string
}

variable "vpc_id" {
  type = string
}

variable "subnet_ids" {
  description = "Subnets privés de la base"
  type        = list(string)
}

variable "allowed_security_group_ids" {
  description = "Security groups autorisés à joindre SQL Server"
  type        = list(string)
}

variable "engine" {
  type    = string
  default = "sqlserver-ex"
}

variable "instance_class" {
  type    = string
  default = "db.t3.small"
}

variable "allocated_storage" {
  type    = number
  default = 20
}

variable "multi_az" {
  type    = bool
  default = false
}

variable "backup_retention_days" {
  type    = number
  default = 1
}

variable "deletion_protection" {
  description = "true en production : protège la base et impose un snapshot final"
  type        = bool
  default     = false
}
