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
provider "aws" {
  alias  = "us-east-1"
  region = "us-east-1"
}

resource "aws_s3_bucket" "website_kr" {
  bucket = "kr-frontpage"

  tags = {
    Name        = "kr-frontpage"
    Description = "Korean version frontpage static files"
  }
}

resource "aws_s3_bucket" "website_us" {
  provider = aws.us-east-1

  bucket = "us-frontpage"

  tags = {
    Name        = "us-frontpage"
    Description = "English version frontpage static files"
  }
}

output "website_bucket_names" {
  value = {
    kr = aws_s3_bucket.website_kr.bucket
    us = aws_s3_bucket.website_us.bucket
  }
}