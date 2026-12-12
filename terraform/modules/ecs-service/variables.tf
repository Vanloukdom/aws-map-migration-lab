variable "name" {
  type    = string
  default = "ecs-service"
}

variable "environment" {
  type = string
}

variable "vpc_id" {
  type = string
}

variable "public_subnet_ids" {
  type = list(string)
}

variable "private_subnet_ids" {
  type = list(string)
}

variable "allowed_cidr" {
  description = "Plage autorisée à joindre l'ALB (restreindre à son IP pour un lab)"
  type        = string
  default     = "0.0.0.0/0"
}

variable "image" {
  description = "Image initiale ; les suivantes sont déployées par la pipeline"
  type        = string
}

variable "container_port" {
  type    = number
  default = 8000
}

variable "cpu" {
  type    = number
  default = 256
}

variable "memory" {
  type    = number
  default = 512
}

variable "desired_count" {
  type    = number
  default = 2
}

variable "db_host" {
  type = string
}

variable "db_port" {
  type = number
}

variable "db_secret_arn" {
  type = string
}

variable "log_retention_days" {
  type    = number
  default = 30
}
