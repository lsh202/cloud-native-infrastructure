output "target_domain_name" {
  description = "Route 53 Alias 레코드가 가리킬 대상 도메인"
  value       = aws_apigatewayv2_domain_name.api.domain_name_configuration[0].target_domain_name
}

output "hosted_zone_id" {
  description = "Route 53 Alias 레코드가 사용할 Hosted Zone ID"
  value       = aws_apigatewayv2_domain_name.api.domain_name_configuration[0].hosted_zone_id
}