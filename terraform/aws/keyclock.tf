# # /aws/keycloak.tf
#
# resource "aws_route53_record" "keycloak" {
#   zone_id = aws_route53_zone.main.id
#   name    = "keycloak.kmkhm.shop"
#   type    = "A"
#
#   alias {
#     name                   = "k8s-ingressn-ingressn-6c650842da-363e26caccd10d50.elb.ap-northeast-2.amazonaws.com" # 전체 ELB 주소
#     zone_id                = "Z3W03O7B5YMIYP"
#     evaluate_target_health = true
#   }
# }