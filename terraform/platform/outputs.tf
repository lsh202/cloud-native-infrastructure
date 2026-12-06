output "platform" {
  value = {
    name            = aws_eks_cluster.platform.name
    region          = var.region
    vpc_id          = aws_vpc.platform.id
    private_subnets = [for subnet in aws_subnet.private : subnet.id]
    alb_sg          = aws_security_group.alb.id
    link_sg         = aws_security_group.link.id
    roles           = { for key, role in aws_iam_role.controller : key => role.arn }
    frontend_host   = var.dns == null ? aws_cloudfront_distribution.frontend.domain_name : var.dns.frontend
    dns             = var.dns
  }
}

output "frontend_bucket" {
  value = aws_s3_bucket.frontend.id
}
