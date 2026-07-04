# AWS-GCP VPN 연결 설정 파일

# AWS EKS 클러스터 정보 자동 가져오기
data "aws_eks_cluster" "eks_cluster" {
  name = "eks-multinode"
}

data "aws_eks_cluster_auth" "eks_cluster" {
  name = "eks-multinode"
}

# AWS VPC 정보 자동 가져오기
data "aws_vpc" "eks_vpc" {
  id = data.aws_eks_cluster.eks_cluster.vpc_config[0].vpc_id
}

# AWS 라우팅 테이블 정보 자동 가져오기
data "aws_route_table" "eks_route_table" {
  vpc_id = data.aws_vpc.eks_vpc.id
  filter {
    name   = "tag:Name"
    values = ["eks-rt"]
  }
}

# AWS 보안 그룹 정보 자동 가져오기
data "aws_security_group" "eks_cluster_sg" {
  id = data.aws_eks_cluster.eks_cluster.vpc_config[0].cluster_security_group_id
}

# GCP VPC 정보 자동 가져오기
data "google_compute_network" "gcp_vpc" {
  name    = "multicloud-gcp-vpc"
  project = var.gcp_project_id
}

# GCP 서브넷 정보 자동 가져오기
data "google_compute_subnetwork" "gcp_subnet" {
  name    = "multicloud-gcp-subnet"
  region  = var.gcp_region
  project = var.gcp_project_id
}

# AWS Customer Gateway 생성
resource "aws_customer_gateway" "aws_to_gcp" {
  bgp_asn    = 65000
  ip_address = "34.64.0.0" # GCP 외부 IP (실제로는 동적 IP 사용)
  type       = "ipsec.1"

  tags = {
    Name        = "aws-to-gcp-customer-gateway"
    Environment = var.environment
  }
}

# AWS VPN Gateway 생성
resource "aws_vpn_gateway" "aws_vpn_gw" {
  vpc_id = data.aws_vpc.eks_vpc.id

  tags = {
    Name        = "aws-vpn-gateway"
    Environment = var.environment
  }
}

# AWS VPN Gateway를 라우팅 테이블에 연결
resource "aws_vpn_gateway_route_propagation" "aws_vpn_propagation" {
  vpn_gateway_id = aws_vpn_gateway.aws_vpn_gw.id
  route_table_id = data.aws_route_table.eks_route_table.id
}

# AWS VPN Connection 생성
resource "aws_vpn_connection" "aws_to_gcp" {
  vpn_gateway_id      = aws_vpn_gateway.aws_vpn_gw.id
  customer_gateway_id = aws_customer_gateway.aws_to_gcp.id
  type                = "ipsec.1"
  static_routes_only  = true

  tags = {
    Name        = "aws-to-gcp-vpn-connection"
    Environment = var.environment
  }
}

# AWS에서 GCP로의 정적 라우트 추가
resource "aws_vpn_connection_route" "aws_to_gcp" {
  destination_cidr_block = data.google_compute_subnetwork.gcp_subnet.ip_cidr_range
  vpn_connection_id      = aws_vpn_connection.aws_to_gcp.id
}

# GCP 방화벽 규칙 (AWS에서의 접근 허용)
resource "google_compute_firewall" "allow_aws_access" {
  name    = "allow-aws-access"
  network = data.google_compute_network.gcp_vpc.name
  project = var.gcp_project_id

  allow {
    protocol = "tcp"
    ports    = ["80", "443", "8080", "30000-32767"]
  }

  source_ranges = [data.aws_vpc.eks_vpc.cidr_block]
  target_tags   = ["gke-node"]
}

# VPN 연결 상태 확인을 위한 로컬 값
locals {
  vpn_status = {
    aws_vpn_connection_id = aws_vpn_connection.aws_to_gcp.id
    aws_customer_gateway  = aws_customer_gateway.aws_to_gcp.id
    aws_vpn_gateway       = aws_vpn_gateway.aws_vpn_gw.id
  }
}

# VPN 연결 상태 출력
output "vpn_status" {
  description = "VPN 연결 상태"
  value       = local.vpn_status
}

# 네트워크 연결 테스트를 위한 출력
output "network_connectivity" {
  description = "네트워크 연결 정보"
  value = {
    aws_vpc_cidr = data.aws_vpc.eks_vpc.cidr_block
    gcp_vpc_cidr = data.google_compute_subnetwork.gcp_subnet.ip_cidr_range
    vpn_id       = aws_vpn_connection.aws_to_gcp.id
  }
}

