output "cluster_id" {
  description = "EKS cluster ID"
  value       = aws_eks_cluster.main.id
}

output "cluster_arn" {
  description = "EKS cluster ARN"
  value       = aws_eks_cluster.main.arn
}

output "cluster_endpoint" {
  description = "Endpoint for EKS control plane"
  value       = aws_eks_cluster.main.endpoint
}

output "cluster_version" {
  description = "The Kubernetes version for the cluster"
  value       = aws_eks_cluster.main.version
}

output "cluster_iam_role_name" {
  description = "IAM role name associated with EKS cluster"
  value       = aws_iam_role.eks_cluster.name
}

output "cluster_iam_role_arn" {
  description = "IAM role ARN associated with EKS cluster"
  value       = aws_iam_role.eks_cluster.arn
}

output "node_group_iam_role_name" {
  description = "IAM role name associated with EKS node group"
  value       = aws_iam_role.eks_node_group.name
}

output "node_group_iam_role_arn" {
  description = "IAM role ARN associated with EKS node group"
  value       = aws_iam_role.eks_node_group.arn
}

output "node_group_id" {
  description = "EKS node group ID"
  value       = aws_eks_node_group.main.id
}

output "node_group_arn" {
  description = "EKS node group ARN"
  value       = aws_eks_node_group.main.arn
}

output "node_group_status" {
  description = "EKS node group status"
  value       = aws_eks_node_group.main.status
}

# Helm deployment outputs
output "helm_deployment_enabled" {
  description = "Whether Helm deployment is enabled"
  value       = var.enable_helm_deployment
}

output "deployed_helm_charts" {
  description = "List of deployed Helm charts"
  value       = var.enable_helm_deployment ? var.helm_charts : []
}

output "helm_charts_path" {
  description = "Path to Helm charts directory"
  value       = var.helm_charts_path
}

output "cluster_certificate_authority_data" {
  description = "Base64 encoded certificate data required to communicate with the cluster"
  value       = aws_eks_cluster.main.certificate_authority[0].data
}

output "cluster_token" {
  description = "Token for kubectl authentication (use with caution in production)"
  value       = data.aws_eks_cluster_auth.main.token
  sensitive   = true
}

# EKS cluster authentication data
data "aws_eks_cluster_auth" "main" {
  name = aws_eks_cluster.main.name
}

# Infrastructure outputs
output "vpc_id" {
  description = "VPC ID"
  value       = local.vpc_id
}

output "subnet_ids" {
  description = "Subnet IDs"
  value       = local.subnet_ids
}

output "alb_dns_name" {
  description = "ALB DNS name"
  value       = var.enable_alb ? aws_lb.main[0].dns_name : null
}

output "alb_zone_id" {
  description = "ALB hosted zone ID"
  value       = var.enable_alb ? aws_lb.main[0].zone_id : null
}

output "api_gateway_endpoint" {
  description = "API Gateway endpoint"
  value       = var.enable_api_gateway ? aws_apigatewayv2_api.main[0].api_endpoint : null
}

output "api_gateway_id" {
  description = "API Gateway ID"
  value       = var.enable_api_gateway ? aws_apigatewayv2_api.main[0].id : null
}

output "cloudfront_domain_name" {
  description = "CloudFront distribution domain name"
  value       = var.enable_cloudfront ? aws_cloudfront_distribution.main[0].domain_name : null
}

output "cloudfront_id" {
  description = "CloudFront distribution ID"
  value       = var.enable_cloudfront ? aws_cloudfront_distribution.main[0].id : null
}

output "route53_zone_id" {
  description = "Route53 hosted zone ID"
  value       = var.enable_route53 ? aws_route53_zone.main[0].zone_id : null
}

output "route53_name_servers" {
  description = "Route53 hosted zone name servers"
  value       = var.enable_route53 ? aws_route53_zone.main[0].name_servers : null
}

# DNS Records
output "api_domain" {
  description = "API domain name"
  value       = var.enable_route53 && var.enable_api_gateway ? "${var.api_subdomain}.${var.domain_name}" : null
}

output "keycloak_domain" {
  description = "Keycloak domain name"
  value       = var.enable_route53 && var.enable_keycloak_dns ? "${var.keycloak_subdomain}.${var.domain_name}" : null
}

output "main_domain" {
  description = "Main domain name"
  value       = var.enable_route53 ? var.domain_name : null
}

# ACM Certificate outputs (DISABLED)
# output "api_certificate_arn" {
#   description = "ACM certificate ARN for API domain"
#   value       = var.enable_api_gateway && var.enable_route53 ? aws_acm_certificate.api[0].arn : null
# }

# output "api_custom_domain" {
#   description = "API Gateway custom domain name"
#   value       = var.enable_api_gateway && var.enable_route53 ? aws_apigatewayv2_domain_name.api[0].domain_name : null
# }

# output "api_target_domain_name" {
#   description = "API Gateway target domain name"
#   value       = var.enable_api_gateway && var.enable_route53 ? aws_apigatewayv2_domain_name.api[0].domain_name_configuration[0].target_domain_name : null
# }

# API Gateway default URL outputs
output "api_invoke_url" {
  description = "API Gateway invoke URL"
  value       = var.enable_api_gateway ? aws_apigatewayv2_stage.main[0].invoke_url : null
}

# ALB Target Group output
output "alb_target_group_arn" {
  description = "ALB target group ARN"
  value       = var.enable_alb ? aws_lb_target_group.backend[0].arn : null
}

# VPC Link output
output "vpc_link_id" {
  description = "VPC Link ID"
  value       = var.enable_api_gateway ? aws_apigatewayv2_vpc_link.main[0].id : null
}
