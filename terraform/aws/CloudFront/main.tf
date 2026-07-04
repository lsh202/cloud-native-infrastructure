terraform {
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }
}

# Provider 설정 (서울, 버지니아)
provider "aws" {
  region = "ap-northeast-2"
}
provider "aws" {
  alias  = "us-east-1"
  region = "us-east-1"
}

data "aws_acm_certificate" "cert" {
  provider = aws.us-east-1
  domain   = "kmkhm.shop"
  statuses = ["ISSUED"]
}

# 데이터 소스: AWS 관리형 캐시 정책 ID 가져오기
data "aws_cloudfront_cache_policy" "caching_optimized" {
  name = "Managed-CachingOptimized"
}


# 리소스: CloudFront 배포 정의
resource "aws_cloudfront_distribution" "main" {
  enabled             = true
  is_ipv6_enabled     = true
  comment             = "CloudFront distribution for kmkhm.shop"
  default_root_object = "index.html"
  price_class         = "PriceClass_All" # 최고의 성능 (모든 엣지 로케이션)

  # 1. 오리진(Origin) 설정
  origin {
    domain_name              = "kr-frontpage.s3.ap-northeast-2.amazonaws.com"
    origin_id                = "S3-kr-frontpage-origin"
    origin_access_control_id = aws_cloudfront_origin_access_control.default.id
  }

  # 2. 기본 캐시 동작(Default Behavior) 설정
  default_cache_behavior {
    target_origin_id = "S3-kr-frontpage-origin"

    # AWS 관리형 캐시 정책 사용
    cache_policy_id = data.aws_cloudfront_cache_policy.caching_optimized.id

    viewer_protocol_policy = "redirect-to-https"
    allowed_methods        = ["GET", "HEAD", "OPTIONS"]
    cached_methods         = ["GET", "HEAD"]
  }

  # 3. 추가 동작(Ordered Behavior) 설정 (/index.html)
  ordered_cache_behavior {
    path_pattern     = "/index.html"
    target_origin_id = "S3-kr-frontpage-origin"

    cache_policy_id = data.aws_cloudfront_cache_policy.caching_optimized.id

    viewer_protocol_policy = "redirect-to-https"
    allowed_methods        = ["GET", "HEAD", "OPTIONS"]
    cached_methods         = ["GET", "HEAD"]
  }

  # 4. 뷰어(사용자) 인증서 설정
  viewer_certificate {
    acm_certificate_arn      = data.aws_acm_certificate.cert.arn
    ssl_support_method       = "sni-only"
    minimum_protocol_version = "TLSv1.2_2021"
  }

  # 5. WAF 설정
  web_acl_id = "arn:aws:wafv2:us-east-1:123456789012:global/webacl/CreatedByCloudFront-placeholder/00000000-0000-0000-0000-000000000000"

  # 기타 설정
  restrictions {
    geo_restriction {
      restriction_type = "none"
    }
  }

  aliases = ["kmkhm.shop"]
}

# 6. Origin Access Control (OAC) 리소스 정의
resource "aws_cloudfront_origin_access_control" "default" {
  name                              = "OAC for S3 kr-frontpage"
  origin_access_control_origin_type = "s3"
  signing_behavior                  = "always"
  signing_protocol                  = "sigv4"
}

resource "aws_cloudfront_monitoring_subscription" "main" {

  distribution_id = aws_cloudfront_distribution.main.id

  monitoring_subscription {
    realtime_metrics_subscription_config {
      realtime_metrics_subscription_status = "Enabled"
    }
  }

}