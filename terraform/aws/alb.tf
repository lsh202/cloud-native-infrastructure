resource "aws_security_group" "vpc_link_sg" {
  name        = "${var.project_name}-vpc-link-sg"
  description = "Allow traffic from within the VPC for API Gateway VPC Link"
  vpc_id      = data.aws_vpc.selected.id

  ingress {
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = [data.aws_vpc.selected.cidr_block]
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }
}

resource "aws_apigatewayv2_vpc_link" "main" {
  name               = "${var.project_name}-vpc-link"
  subnet_ids         = data.aws_subnets.public.ids
  security_group_ids = [aws_security_group.vpc_link_sg.id]
}

module "alb" {
  source = "./ALB"

  project_name      = var.project_name
  vpc_id            = data.aws_vpc.selected.id
  public_subnet_ids = data.aws_subnets.public.ids
}