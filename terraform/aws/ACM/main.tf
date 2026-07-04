# 04-acm/main.tf

# Terraform 및 기본 AWS Provider 설정 (서울 리전)
terraform {
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }
}

provider "aws" {
  region = "ap-northeast-2"
}

# CloudFront 전용
provider "aws" {
  alias  = "us-east-1"
  region = "us-east-1"
}

# CloudFront 전용
resource "aws_acm_certificate" "main" {
  provider = aws.us-east-1

  domain_name       = "kmkhm.shop"
  validation_method = "DNS"

  tags = {
    Name = "kmkhm-shop-cert"
  }
}