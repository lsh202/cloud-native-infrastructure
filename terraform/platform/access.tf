resource "aws_security_group" "link" {
  name_prefix = "api-link-"
  vpc_id      = aws_vpc.platform.id
}

resource "aws_security_group" "alb" {
  name_prefix = "backend-alb-"
  vpc_id      = aws_vpc.platform.id
}

resource "aws_vpc_security_group_egress_rule" "link_to_alb" {
  security_group_id            = aws_security_group.link.id
  referenced_security_group_id = aws_security_group.alb.id
  ip_protocol                  = "tcp"
  from_port                    = 80
  to_port                      = 80
}

resource "aws_vpc_security_group_ingress_rule" "alb_from_link" {
  security_group_id            = aws_security_group.alb.id
  referenced_security_group_id = aws_security_group.link.id
  ip_protocol                  = "tcp"
  from_port                    = 80
  to_port                      = 80
}

resource "aws_vpc_security_group_egress_rule" "alb_to_pods" {
  security_group_id = aws_security_group.alb.id
  cidr_ipv4         = aws_vpc.platform.cidr_block
  ip_protocol       = "tcp"
  from_port         = 8080
  to_port           = 8080
}
