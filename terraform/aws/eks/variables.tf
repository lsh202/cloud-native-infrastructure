variable "cluster_name" {
  description = "Name of the EKS cluster"
  type        = string
}

variable "kubernetes_version" {
  description = "Kubernetes version for the EKS cluster"
  type        = string
  default     = "1.32"
}

variable "subnet_ids" {
  description = "List of subnet IDs for the EKS cluster (required if create_vpc is false)"
  type        = list(string)
  default     = []
}

variable "security_group_ids" {
  description = "List of security group IDs for the EKS cluster"
  type        = list(string)
  default     = []
}

variable "endpoint_private_access" {
  description = "Enable private access to the EKS cluster"
  type        = bool
  default     = true
}

variable "endpoint_public_access" {
  description = "Enable public access to the EKS cluster"
  type        = bool
  default     = true
}

variable "enabled_cluster_log_types" {
  description = "List of cluster log types to enable"
  type        = list(string)
  default     = ["api", "audit", "authenticator", "controllerManager", "scheduler"]
}

variable "node_group_name" {
  description = "Name of the EKS node group"
  type        = string
  default     = "default"
}

variable "desired_size" {
  description = "Desired number of worker nodes"
  type        = number
  default     = 2
}

variable "max_size" {
  description = "Maximum number of worker nodes"
  type        = number
  default     = 4
}

variable "min_size" {
  description = "Minimum number of worker nodes"
  type        = number
  default     = 1
}

variable "instance_types" {
  description = "List of instance types for the worker nodes"
  type        = list(string)
  default     = ["t3.medium"]
}

variable "ec2_ssh_key" {
  description = "EC2 SSH key name for remote access"
  type        = string
  default     = null
}

variable "tags" {
  description = "Tags to apply to all resources"
  type        = map(string)
  default     = {}
}

# Helm deployment variables
variable "enable_helm_deployment" {
  description = "Enable Helm chart deployment after EKS cluster creation"
  type        = bool
  default     = true
}

variable "helm_charts" {
  description = "List of Helm charts to deploy (redis, mysql, postgresql, argocd, and backend enabled)"
  type        = list(string)
  default     = ["redis", "mysql", "postgresql", "argocd", "backend"]
}

variable "helm_charts_path" {
  description = "Path to the Helm charts directory"
  type        = string
  default     = "../../aws/helm"
}

variable "helm_timeout" {
  description = "Timeout for Helm operations in seconds"
  type        = number
  default     = 600
}

variable "create_namespaces" {
  description = "Additional namespaces to create"
  type        = list(string)
  default     = []
}

variable "helm_repository_config" {
  description = "Additional Helm repositories to add"
  type = map(object({
    url      = string
    username = optional(string)
    password = optional(string)
  }))
  default = {}
}

# Infrastructure integration variables
variable "create_vpc" {
  description = "Whether to create a new VPC or use existing one"
  type        = bool
  default     = false
}

variable "vpc_id" {
  description = "VPC ID to use (if create_vpc is false)"
  type        = string
  default     = ""
}

variable "vpc_cidr" {
  description = "CIDR block for VPC (if create_vpc is true)"
  type        = string
  default     = "10.0.0.0/16"
}

variable "enable_alb" {
  description = "Enable AWS Load Balancer Controller and ALB"
  type        = bool
  default     = true
}

variable "enable_api_gateway" {
  description = "Enable API Gateway with VPC Link"
  type        = bool
  default     = true
}

variable "enable_route53" {
  description = "Enable Route53 hosted zone and records"
  type        = bool
  default     = true
}

variable "domain_name" {
  description = "Domain name for the infrastructure"
  type        = string
  default     = "david.store"
}

variable "api_subdomain" {
  description = "API subdomain"
  type        = string
  default     = "api"
}

variable "enable_cloudfront" {
  description = "Enable CloudFront distribution"
  type        = bool
  default     = true
}

variable "cloudfront_domain" {
  description = "CloudFront distribution domain (if using existing)"
  type        = string
  default     = ""
}

variable "enable_keycloak_dns" {
  description = "Enable Keycloak DNS record"
  type        = bool
  default     = true
}

variable "keycloak_subdomain" {
  description = "Keycloak subdomain"
  type        = string
  default     = "keycloak"
}
