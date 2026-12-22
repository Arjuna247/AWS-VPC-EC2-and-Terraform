variable "aws_region" {
  description = "Region to deploy into. ap-south-1 is Mumbai, the closest Region to Chennai."
  type        = string
  default     = "ap-south-1"
}

variable "project_name" {
  description = "Prefix for resource names and the Project tag."
  type        = string
  default     = "ccp-web-tier"
}

variable "owner" {
  description = "Your name or handle, written to the Owner tag."
  type        = string
}

variable "vpc_cidr" {
  description = "CIDR block for the whole VPC."
  type        = string
  default     = "10.0.0.0/16"
}

variable "public_subnet_cidr" {
  description = "CIDR block for the public subnet (first AZ)."
  type        = string
  default     = "10.0.1.0/24"
}

variable "private_subnet_cidr" {
  description = "CIDR block for the private subnet (second AZ)."
  type        = string
  default     = "10.0.2.0/24"
}

variable "instance_type" {
  description = "EC2 instance type. t3.micro is Free Tier eligible on both old and new accounts; t2.micro only on accounts created before 15 July 2025."
  type        = string
  default     = "t3.micro"

  validation {
    condition     = contains(["t2.micro", "t3.micro"], var.instance_type)
    error_message = "Cost guardrail: instance_type must be t2.micro or t3.micro."
  }
}

variable "allowed_http_cidr" {
  description = "Who may reach the website on port 80. Use your own IP as x.x.x.x/32 to lock it down."
  type        = string
  default     = "0.0.0.0/0"
}
