resource "aws_iam_openid_connect_provider" "eks" {
  url            = aws_eks_cluster.platform.identity[0].oidc[0].issuer
  client_id_list = ["sts.amazonaws.com"]
}

locals {
  accounts = {
    alb        = "aws-load-balancer-controller"
    autoscaler = "cluster-autoscaler"
    storage    = "ebs-csi-controller-sa"
  }
  issuer = trimprefix(aws_iam_openid_connect_provider.eks.url, "https://")
}

resource "aws_iam_role" "controller" {
  for_each = local.accounts
  name     = "${var.cluster_name}-${each.key}"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Federated = aws_iam_openid_connect_provider.eks.arn }
      Action    = "sts:AssumeRoleWithWebIdentity"
      Condition = { StringEquals = {
        "${local.issuer}:sub" = "system:serviceaccount:kube-system:${each.value}"
        "${local.issuer}:aud" = "sts.amazonaws.com"
      } }
    }]
  })
}

resource "aws_iam_role_policy" "alb" {
  role   = aws_iam_role.controller["alb"].id
  policy = file("${path.module}/policies/load-balancer-controller.json")
}

resource "aws_iam_role_policy_attachment" "storage" {
  role       = aws_iam_role.controller["storage"].name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AmazonEBSCSIDriverPolicy"
}

resource "aws_eks_addon" "storage" {
  cluster_name             = aws_eks_cluster.platform.name
  addon_name               = "aws-ebs-csi-driver"
  service_account_role_arn = aws_iam_role.controller["storage"].arn
  depends_on               = [aws_eks_node_group.workers, aws_iam_role_policy_attachment.storage]
}

resource "aws_iam_role_policy" "autoscaler" {
  role = aws_iam_role.controller["autoscaler"].id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect   = "Allow"
        Action   = ["autoscaling:Describe*", "ec2:DescribeImages", "ec2:DescribeInstanceTypes", "ec2:DescribeLaunchTemplateVersions", "ec2:GetInstanceTypesFromInstanceRequirements", "eks:DescribeNodegroup"]
        Resource = "*"
      },
      {
        Effect   = "Allow"
        Action   = ["autoscaling:SetDesiredCapacity", "autoscaling:TerminateInstanceInAutoScalingGroup"]
        Resource = "*"
        Condition = { StringEquals = {
          "aws:ResourceTag/k8s.io/cluster-autoscaler/${var.cluster_name}" = "owned"
        } }
      }
    ]
  })
}
