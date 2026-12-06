provider "aws" {
  alias  = "edge"
  region = "us-east-1"
}

variable "dns" {
  description = "Existing public Route 53 zone and optional custom hostnames"
  type        = object({ zone_id = string, frontend = string, api = string })
  default     = null
}

module "frontend_certificate" {
  count     = var.dns == null ? 0 : 1
  source    = "../modules/certificate"
  providers = { aws = aws.edge }
  hostname  = var.dns.frontend
  zone_id   = var.dns.zone_id
}

resource "aws_s3_bucket" "frontend" {
  bucket_prefix = "cloudexchange-web-"
}

resource "aws_s3_bucket_public_access_block" "frontend" {
  bucket                  = aws_s3_bucket.frontend.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_cloudfront_origin_access_control" "frontend" {
  name                              = aws_s3_bucket.frontend.id
  origin_access_control_origin_type = "s3"
  signing_behavior                  = "always"
  signing_protocol                  = "sigv4"
}

data "aws_cloudfront_cache_policy" "static" {
  name = "Managed-CachingOptimized"
}

resource "aws_cloudfront_distribution" "frontend" {
  enabled             = true
  default_root_object = "index.html"
  aliases             = var.dns == null ? [] : [var.dns.frontend]
  origin {
    domain_name              = aws_s3_bucket.frontend.bucket_regional_domain_name
    origin_id                = "frontend"
    origin_access_control_id = aws_cloudfront_origin_access_control.frontend.id
  }
  default_cache_behavior {
    target_origin_id       = "frontend"
    viewer_protocol_policy = "redirect-to-https"
    allowed_methods        = ["GET", "HEAD"]
    cached_methods         = ["GET", "HEAD"]
    cache_policy_id        = data.aws_cloudfront_cache_policy.static.id
    compress               = true
  }
  viewer_certificate {
    cloudfront_default_certificate = var.dns == null
    acm_certificate_arn            = one(module.frontend_certificate[*].arn)
    ssl_support_method             = var.dns == null ? null : "sni-only"
    minimum_protocol_version       = var.dns == null ? "TLSv1" : "TLSv1.2_2021"
  }
  restrictions {
    geo_restriction {
      restriction_type = "none"
    }
  }
}

resource "aws_s3_bucket_policy" "frontend" {
  bucket = aws_s3_bucket.frontend.id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "cloudfront.amazonaws.com" }
      Action    = "s3:GetObject"
      Resource  = "${aws_s3_bucket.frontend.arn}/*"
      Condition = { StringEquals = { "AWS:SourceArn" = aws_cloudfront_distribution.frontend.arn } }
    }]
  })
}

resource "aws_route53_record" "frontend" {
  count   = var.dns == null ? 0 : 1
  zone_id = var.dns.zone_id
  name    = var.dns.frontend
  type    = "A"
  alias {
    name                   = aws_cloudfront_distribution.frontend.domain_name
    zone_id                = aws_cloudfront_distribution.frontend.hosted_zone_id
    evaluate_target_health = false
  }
}
