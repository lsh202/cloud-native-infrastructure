terraform {
  required_version = ">= 1.6, < 2.0"
  required_providers {
    aws = { source = "hashicorp/aws", version = "~> 5.100.0" }
  }
}

data "terraform_remote_state" "platform" {
  backend = "local"
  config  = { path = "${path.module}/../platform/terraform.tfstate" }
}

locals {
  platform = data.terraform_remote_state.platform.outputs.platform
}

provider "aws" {
  region = local.platform.region
}

data "aws_lb" "backend" {
  tags = {
    "elbv2.k8s.aws/cluster" = local.platform.name
    "ingress.k8s.aws/stack" = "backend/backend"
  }
}

data "aws_lb_listener" "backend" {
  load_balancer_arn = data.aws_lb.backend.arn
  port              = 80
}

resource "aws_apigatewayv2_api" "backend" {
  name          = local.platform.name
  protocol_type = "HTTP"
  cors_configuration {
    allow_origins = ["https://${local.platform.frontend_host}"]
    allow_methods = ["GET", "POST", "PUT", "PATCH", "DELETE", "OPTIONS"]
    allow_headers = ["authorization", "content-type"]
  }
}

resource "aws_apigatewayv2_vpc_link" "backend" {
  name               = local.platform.name
  subnet_ids         = local.platform.private_subnets
  security_group_ids = [local.platform.link_sg]
}

resource "aws_apigatewayv2_integration" "backend" {
  api_id                 = aws_apigatewayv2_api.backend.id
  integration_type       = "HTTP_PROXY"
  integration_method     = "ANY"
  integration_uri        = data.aws_lb_listener.backend.arn
  connection_type        = "VPC_LINK"
  connection_id          = aws_apigatewayv2_vpc_link.backend.id
  payload_format_version = "1.0"
  request_parameters     = { "overwrite:path" = "$request.path" }
}

resource "aws_apigatewayv2_route" "backend" {
  api_id    = aws_apigatewayv2_api.backend.id
  route_key = "$default"
  target    = "integrations/${aws_apigatewayv2_integration.backend.id}"
}

resource "aws_apigatewayv2_stage" "backend" {
  api_id      = aws_apigatewayv2_api.backend.id
  name        = "$default"
  auto_deploy = true
}

module "certificate" {
  count    = local.platform.dns == null ? 0 : 1
  source   = "../modules/certificate"
  hostname = local.platform.dns.api
  zone_id  = local.platform.dns.zone_id
}

resource "aws_apigatewayv2_domain_name" "backend" {
  count       = local.platform.dns == null ? 0 : 1
  domain_name = local.platform.dns.api
  domain_name_configuration {
    certificate_arn = module.certificate[0].arn
    endpoint_type   = "REGIONAL"
    security_policy = "TLS_1_2"
  }
}

resource "aws_apigatewayv2_api_mapping" "backend" {
  count       = length(aws_apigatewayv2_domain_name.backend)
  api_id      = aws_apigatewayv2_api.backend.id
  domain_name = aws_apigatewayv2_domain_name.backend[0].id
  stage       = aws_apigatewayv2_stage.backend.id
}

resource "aws_route53_record" "backend" {
  count   = length(aws_apigatewayv2_domain_name.backend)
  zone_id = local.platform.dns.zone_id
  name    = local.platform.dns.api
  type    = "A"
  alias {
    name                   = aws_apigatewayv2_domain_name.backend[0].domain_name_configuration[0].target_domain_name
    zone_id                = aws_apigatewayv2_domain_name.backend[0].domain_name_configuration[0].hosted_zone_id
    evaluate_target_health = false
  }
}

output "api_url" {
  value = local.platform.dns == null ? aws_apigatewayv2_api.backend.api_endpoint : "https://${local.platform.dns.api}"
}
