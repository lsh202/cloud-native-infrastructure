# VPN 연결 모듈 출력값

output "aws_vpn_connection_id" {
  description = "AWS VPN Connection ID"
  value       = aws_vpn_connection.aws_to_gcp.id
}

output "aws_customer_gateway_id" {
  description = "AWS Customer Gateway ID"
  value       = aws_customer_gateway.aws_to_gcp.id
}

output "aws_vpn_gateway_id" {
  description = "AWS VPN Gateway ID"
  value       = aws_vpn_gateway.aws_vpn_gw.id
}

output "aws_route_propagation_id" {
  description = "AWS VPN Gateway 라우팅 전파 ID"
  value       = aws_vpn_gateway_route_propagation.aws_vpn_propagation.id
}

output "vpn_connection_id" {
  description = "VPN Connection ID"
  value       = aws_vpn_connection.aws_to_gcp.id
}

