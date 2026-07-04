

module "api_gateway" {
  source = "./ApiGateway"

  # --- 기본 정보 (현재 코드에 이미 있음) ---
  project_name    = var.project_name
  domain_name     = "api.kmkhm.shop"
  route53_zone_id = aws_route53_zone.main.id

  vpc_link_id           = aws_apigatewayv2_vpc_link.main.id
  alb_http_listener_arn = module.alb.http_listener_arn
}

# 이 부분은 올바르게 작성되어 있습니다.
resource "aws_route53_record" "api_alias" {
  zone_id = aws_route53_zone.main.id
  name    = "api.kmkhm.shop"
  type    = "A"

  alias {
    name                   = module.api_gateway.target_domain_name
    zone_id                = module.api_gateway.hosted_zone_id
    evaluate_target_health = false
  }
}