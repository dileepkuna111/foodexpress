variable "aws_region" {
  type    = string
  default = "ap-south-1"
}
variable "instance_type" {
  type    = string
  default = "t3.small"
}
variable "ssh_key_name" { type = string }
variable "my_ip_cidr" {
  type        = string
  description = "Your current public IPv4 /32, e.g. 203.0.113.4/32"
  validation {
    condition     = can(cidrhost(var.my_ip_cidr, 0)) && endswith(var.my_ip_cidr, "/32")
    error_message = "Supply your single public IPv4 address with /32."
  }
}
