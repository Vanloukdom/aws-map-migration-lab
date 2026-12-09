variable "region" {
  type    = string
  default = "eu-west-3"
}

variable "project" {
  type    = string
  default = "map-lab"
}

variable "environment" {
  type    = string
  default = "dev"
}

variable "allowed_cidr" {
  description = "Plage autorisée à joindre l'ALB, ex. \"203.0.113.10/32\""
  type        = string
  default     = "0.0.0.0/0"
}

variable "initial_image_tag" {
  description = "Tag de la première image poussée dans ECR"
  type        = string
  default     = "bootstrap"
}

variable "desired_count" {
  type    = number
  default = 2
}
