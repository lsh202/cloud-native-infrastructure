terraform {
  required_providers {
    aws = { source = "hashicorp/aws" }
  }
}

variable "hostname" {
  type = string
}

variable "zone_id" {
  type = string
}

resource "aws_acm_certificate" "domain" {
  domain_name       = var.hostname
  validation_method = "DNS"
  lifecycle {
    create_before_destroy = true
  }
}

resource "aws_route53_record" "proof" {
  zone_id = var.zone_id
  name    = one(aws_acm_certificate.domain.domain_validation_options).resource_record_name
  type    = one(aws_acm_certificate.domain.domain_validation_options).resource_record_type
  records = [one(aws_acm_certificate.domain.domain_validation_options).resource_record_value]
  ttl     = 60
}

resource "aws_acm_certificate_validation" "domain" {
  certificate_arn         = aws_acm_certificate.domain.arn
  validation_record_fqdns = [aws_route53_record.proof.fqdn]
}

output "arn" {
  value = aws_acm_certificate_validation.domain.certificate_arn
}
