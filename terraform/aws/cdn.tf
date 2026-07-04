resource "aws_route53_record" "www" {
  zone_id = aws_route53_zone.main.zone_id
  name    = "kmkhm.shop"
  type    = "A"

  alias {
    name                   = "dsqizjzkwfh7x.cloudfront.net"
    zone_id                = "Z2FDTNDATAQYW2"
    evaluate_target_health = false
  }
}

resource "aws_route53_record" "acm_validation" {
  zone_id = aws_route53_zone.main.zone_id
  name    = "_c6adec74047307f513a1dd8421be4b94.kmkhm.shop"
  type    = "CNAME"
  ttl     = 300
  records = ["_7f49d35b902d399dae6f40e6b6e1ca76.xlfgrmvvlj.acm-validations.aws."]
}
