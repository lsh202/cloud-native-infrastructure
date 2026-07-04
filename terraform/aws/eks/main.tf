data "aws_caller_identity" "current" {}

data "aws_region" "current" {}

resource "aws_eks_cluster" "main" {
  name     = var.cluster_name
  role_arn = aws_iam_role.eks_cluster.arn
  version  = var.kubernetes_version

  vpc_config {
    subnet_ids              = local.subnet_ids
    endpoint_private_access = var.endpoint_private_access
    endpoint_public_access  = var.endpoint_public_access
    security_group_ids      = var.security_group_ids
  }

  enabled_cluster_log_types = var.enabled_cluster_log_types

  depends_on = [
    aws_iam_role_policy_attachment.eks_cluster_policy,
    aws_iam_role_policy_attachment.eks_vpc_resource_controller,
  ]

  tags = var.tags
}

resource "aws_eks_node_group" "main" {
  cluster_name    = aws_eks_cluster.main.name
  node_group_name = var.node_group_name
  node_role_arn   = aws_iam_role.eks_node_group.arn
  subnet_ids      = local.private_subnet_ids
  version         = var.kubernetes_version

  scaling_config {
    desired_size = var.desired_size
    max_size     = var.max_size
    min_size     = var.min_size
  }

  instance_types = var.instance_types

  dynamic "remote_access" {
    for_each = var.ec2_ssh_key == null ? [] : [var.ec2_ssh_key]
    content {
      ec2_ssh_key = remote_access.value
    }
  }

  depends_on = [
    aws_iam_role_policy_attachment.eks_worker_node_policy,
    aws_iam_role_policy_attachment.eks_cni_policy,
    aws_iam_role_policy_attachment.ec2_container_registry_read_only,
  ]

  tags = merge(var.tags, {
    "k8s.io/cluster-autoscaler/enabled" = "true",
    "k8s.io/cluster-autoscaler/${var.cluster_name}" = "owned"
  })
}

resource "aws_iam_role" "eks_cluster" {
  name = "${var.cluster_name}-cluster-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Action = "sts:AssumeRole"
        Effect = "Allow"
        Principal = {
          Service = "eks.amazonaws.com"
        }
      }
    ]
  })

  tags = var.tags
}

resource "aws_iam_role" "eks_node_group" {
  name = "${var.cluster_name}-node-group-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Action = "sts:AssumeRole"
        Effect = "Allow"
        Principal = {
          Service = "ec2.amazonaws.com"
        }
      }
    ]
  })

  tags = var.tags
}

resource "aws_iam_role_policy_attachment" "eks_cluster_policy" {
  policy_arn = "arn:aws:iam::aws:policy/AmazonEKSClusterPolicy"
  role       = aws_iam_role.eks_cluster.name
}

resource "aws_iam_role_policy_attachment" "eks_vpc_resource_controller" {
  policy_arn = "arn:aws:iam::aws:policy/AmazonEKSVPCResourceController"
  role       = aws_iam_role.eks_cluster.name
}

resource "aws_iam_role_policy_attachment" "eks_worker_node_policy" {
  policy_arn = "arn:aws:iam::aws:policy/AmazonEKSWorkerNodePolicy"
  role       = aws_iam_role.eks_node_group.name
}

resource "aws_iam_role_policy_attachment" "eks_cni_policy" {
  policy_arn = "arn:aws:iam::aws:policy/AmazonEKS_CNI_Policy"
  role       = aws_iam_role.eks_node_group.name
}

resource "aws_iam_role_policy_attachment" "ec2_container_registry_read_only" {
  policy_arn = "arn:aws:iam::aws:policy/AmazonEC2ContainerRegistryReadOnly"
  role       = aws_iam_role.eks_node_group.name
}

resource "aws_iam_role_policy_attachment" "ssm_managed_instance_core" {
  policy_arn = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
  role       = aws_iam_role.eks_node_group.name
}

resource "aws_iam_policy" "cluster_autoscaler" {
  name        = "${var.cluster_name}-cluster-autoscaler-policy"
  description = "Permissions for Cluster Autoscaler to scale node groups"

  policy = jsonencode({
    Version = "2012-10-17",
    Statement = [
      {
        Effect = "Allow",
        Action = [
          "autoscaling:DescribeAutoScalingGroups",
          "autoscaling:DescribeAutoScalingInstances",
          "autoscaling:DescribeLaunchConfigurations",
          "autoscaling:DescribeTags",
          "autoscaling:SetDesiredCapacity",
          "autoscaling:TerminateInstanceInAutoScalingGroup",
          "ec2:DescribeLaunchTemplateVersions"
        ],
        Resource = "*"
      }
    ]
  })
}

resource "aws_iam_role_policy_attachment" "cluster_autoscaler" {
  policy_arn = aws_iam_policy.cluster_autoscaler.arn
  role       = aws_iam_role.eks_node_group.name
}

resource "time_sleep" "wait_for_cluster" {
  depends_on = [aws_eks_cluster.main, aws_eks_node_group.main]
  create_duration = "30s"
}

resource "null_resource" "setup_and_deploy_helm" {
  count = var.enable_helm_deployment ? 1 : 0
  
  depends_on = [
    aws_eks_cluster.main,
    aws_eks_node_group.main,
    time_sleep.wait_for_cluster
  ]

  triggers = {
    cluster_name     = aws_eks_cluster.main.name
    cluster_endpoint = aws_eks_cluster.main.endpoint
    helm_charts      = jsonencode(var.helm_charts)
  }

  provisioner "local-exec" {
    command = <<-EOT
      aws eks update-kubeconfig --region ${data.aws_region.current.name} --name ${aws_eks_cluster.main.name}
      
      kubectl wait --for=condition=Ready nodes --all --timeout=300s
      
      if ! command -v helm &> /dev/null; then
        echo "Error: Helm is not installed. Please install Helm first:"
        echo "  curl https://raw.githubusercontent.com/helm/helm/main/scripts/get-helm-3 | bash"
        echo "  or brew install helm"
        exit 1
      fi
      
      echo "Using Helm version: $(helm version --short)"
      
      helm repo add stable https://charts.helm.sh/stable || true
      helm repo add bitnami https://charts.bitnami.com/bitnami || true
      helm repo add crossplane-stable https://charts.crossplane.io/stable || true
      helm repo add upbound https://charts.upbound.io/stable || true
      helm repo update
      
      kubectl create namespace crossplane-system --dry-run=client -o yaml | kubectl apply -f -
      kubectl create namespace monitoring --dry-run=client -o yaml | kubectl apply -f -
      kubectl create namespace backend --dry-run=client -o yaml | kubectl apply -f -
      kubectl create namespace istio-system --dry-run=client -o yaml | kubectl apply -f -
    EOT
  }
}

resource "null_resource" "deploy_cluster_autoscaler" {
  count = var.enable_helm_deployment ? 1 : 0

  depends_on = [
    null_resource.setup_and_deploy_helm,
    aws_iam_role_policy_attachment.cluster_autoscaler
  ]

  triggers = {
    cluster_name    = aws_eks_cluster.main.name
    node_group_name = var.node_group_name
    min_size        = tostring(var.min_size)
    max_size        = tostring(var.max_size)
    region          = data.aws_region.current.name
    irsa_version    = "3"
  }

  provisioner "local-exec" {
    command = <<-EOT
      helm repo add autoscaler https://kubernetes.github.io/autoscaler || true
      helm repo update

      SA_NAME=cluster-autoscaler-aws-cluster-autoscaler
      SA_NS=kube-system
      kubectl create serviceaccount $SA_NAME --namespace $SA_NS --dry-run=client -o yaml | kubectl apply -f -

      OIDC_ISSUER=$(aws eks describe-cluster --name ${aws_eks_cluster.main.name} --query 'cluster.identity.oidc.issuer' --output text | sed 's#https://##')
      aws iam list-open-id-connect-providers --query 'OpenIDConnectProviderList[].Arn' --output text | grep $OIDC_ISSUER || \
        aws iam create-open-id-connect-provider --url https://$OIDC_ISSUER --client-id-list sts.amazonaws.com --thumbprint-list 9e99a48a9960b14926bb7f3b02e22da0afd10df6

      cat > ca-policy.json <<'POLICY'
      {
        "Version": "2012-10-17",
        "Statement": [
          {
            "Effect": "Allow",
            "Action": [
              "autoscaling:DescribeAutoScalingGroups",
              "autoscaling:DescribeAutoScalingInstances",
              "autoscaling:DescribeLaunchConfigurations",
              "autoscaling:DescribeTags",
              "autoscaling:SetDesiredCapacity",
              "autoscaling:TerminateInstanceInAutoScalingGroup",
              "ec2:DescribeLaunchTemplateVersions"
            ],
            "Resource": "*"
          }
        ]
      }
POLICY
      aws iam create-policy --policy-name ${var.cluster_name}-cluster-autoscaler-irsa --policy-document file://ca-policy.json 2>/dev/null || true
      POLICY_ARN=$(aws iam list-policies --query 'Policies[?PolicyName==`'${var.cluster_name}'-cluster-autoscaler-irsa`].Arn' --output text)

      cat > trust-policy.json <<TRUST
      {
        "Version": "2012-10-17",
        "Statement": [
          {
            "Effect": "Allow",
            "Principal": {"Federated": "arn:aws:iam::${data.aws_caller_identity.current.account_id}:oidc-provider/$OIDC_ISSUER"},
            "Action": "sts:AssumeRoleWithWebIdentity",
            "Condition": {
              "StringEquals": {
                "$OIDC_ISSUER:sub": "system:serviceaccount:$SA_NS:$SA_NAME",
                "$OIDC_ISSUER:aud": "sts.amazonaws.com"
              }
            }
          }
        ]
      }
TRUST
      ROLE_NAME=${var.cluster_name}-cluster-autoscaler-irsa
      aws iam create-role --role-name $ROLE_NAME --assume-role-policy-document file://trust-policy.json 2>/dev/null || true
      aws iam attach-role-policy --role-name $ROLE_NAME --policy-arn $POLICY_ARN 2>/dev/null || true
      ROLE_ARN=$(aws iam get-role --role-name $ROLE_NAME --query 'Role.Arn' --output text)

      kubectl annotate serviceaccount $SA_NAME -n $SA_NS eks.amazonaws.com/role-arn=$ROLE_ARN --overwrite

      helm upgrade --install cluster-autoscaler autoscaler/cluster-autoscaler \
        --namespace kube-system \
        --create-namespace \
        --set autoDiscovery.clusterName=${aws_eks_cluster.main.name} \
        --set cloudProvider=aws \
        --set awsRegion=${data.aws_region.current.name} \
        --set serviceAccount.create=false \
        --set serviceAccount.name=$SA_NAME \
        --set extraArgs.balance-similar-node-groups=true \
        --set extraArgs.skip-nodes-with-system-pods=false \
        --set extraArgs.skip-nodes-with-local-storage=false

      echo "Cluster Autoscaler deployed/updated with IRSA."
    EOT
  }
}

# resource "null_resource" "deploy_crossplane" {
#   count = var.enable_helm_deployment && contains(var.helm_charts, "crossplane") ? 1 : 0
#   
#   depends_on = [null_resource.setup_and_deploy_helm]
#   
#   triggers = {
#     cluster_name = aws_eks_cluster.main.name
#     values_hash  = md5(file("${var.helm_charts_path}/crossplane/values.yaml"))
#   }

#   provisioner "local-exec" {
#     command = <<-EOT
#       helm upgrade --install crossplane crossplane-stable/crossplane \
#         --namespace crossplane-system \
#         --create-namespace \
#         --values ${var.helm_charts_path}/crossplane/values.yaml \
#         --wait \
#         --timeout 600s
#       
#       kubectl wait --for=condition=Available deployment/crossplane --namespace crossplane-system --timeout=300s
#     EOT
#   }
# }

# resource "null_resource" "deploy_backend" {
#   count = var.enable_helm_deployment && contains(var.helm_charts, "backend") ? 1 : 0
#   
#   depends_on = [null_resource.setup_and_deploy_helm]
#   
#   triggers = {
#     cluster_name = aws_eks_cluster.main.name
#     values_hash  = md5(file("${var.helm_charts_path}/backend/values.yaml"))
#   }

#   provisioner "local-exec" {
#     command = <<-EOT
#       helm upgrade --install backend ${var.helm_charts_path}/backend \
#         --namespace backend \
#         --create-namespace \
#         --values ${var.helm_charts_path}/backend/values.yaml \
#         --wait \
#         --timeout 300s
#     EOT
#   }
# }

# resource "null_resource" "deploy_istio" {
#   count = var.enable_helm_deployment && contains(var.helm_charts, "istio") ? 1 : 0
#   
#   depends_on = [null_resource.setup_and_deploy_helm]

#   triggers = {
#     cluster_name = aws_eks_cluster.main.name
#     values_hash  = md5(file("${var.helm_charts_path}/istio/values/values.yaml"))
#   }

#   provisioner "local-exec" {
#     command = <<-EOT
#       helm upgrade --install istio-base istio/base \
#         --namespace istio-system \
#         --create-namespace \
#         --wait

#       helm upgrade --install istiod istio/istiod \
#         --namespace istio-system \
#         --values ${var.helm_charts_path}/istio/values/values.yaml \
#         --wait \
#         --timeout 600s

#       helm upgrade --install istio-gateway istio/gateway \
#         --namespace istio-system \
#         --wait
#     EOT
#   }
# }

# resource "null_resource" "deploy_prometheus" {
#   count = var.enable_helm_deployment && contains(var.helm_charts, "prometheus") ? 1 : 0
#   
#   depends_on = [null_resource.setup_and_deploy_helm]

#   triggers = {
#     cluster_name = aws_eks_cluster.main.name
#     values_hash  = md5(file("${var.helm_charts_path}/prometheus-stack/values.yaml"))
#   }

#   provisioner "local-exec" {
#     command = <<-EOT
#       helm repo add prometheus-community https://prometheus-community.github.io/helm-charts
#       helm repo update
      
#       helm upgrade --install prometheus-stack prometheus-community/kube-prometheus-stack \
#         --namespace monitoring \
#         --create-namespace \
#         --values ${var.helm_charts_path}/prometheus-stack/values.yaml \
#         --wait \
#         --timeout 600s
#     EOT
#   }
# }

resource "null_resource" "deploy_argocd" {
  count = var.enable_helm_deployment && contains(var.helm_charts, "argocd") ? 1 : 0
  
  depends_on = [null_resource.setup_and_deploy_helm]

  triggers = {
    cluster_name = aws_eks_cluster.main.name
  }

  provisioner "local-exec" {
    command = <<-EOT
      # Ensure namespace exists
      kubectl create namespace argocd --dry-run=client -o yaml | kubectl apply -f -

      # Add Argo Helm repo and update
      helm repo add argo https://argoproj.github.io/argo-helm || true
      helm repo update

      # Install/Upgrade ArgoCD via Helm
      helm upgrade --install argo-cd argo/argo-cd \
        --namespace argocd \
        --create-namespace \
        --set server.service.type=NodePort \
        --set server.service.nodePort=30080
      
      # Wait for ArgoCD server to be available
      kubectl wait --for=condition=available --timeout=300s deployment/argocd-server -n argocd
      
      # Apply ArgoCD applications from helm/argocd directory
      find ${var.helm_charts_path}/argocd -name "*.yaml" -type f | while read file; do
        echo "Applying ArgoCD resource: $file"
        kubectl apply -f "$file"
      done
      
      # Get node security group ID and open NodePort range
      NODE_SECURITY_GROUP=$(aws ec2 describe-instances --filters "Name=tag:kubernetes.io/cluster/${aws_eks_cluster.main.name},Values=owned" --query 'Reservations[*].Instances[*].SecurityGroups[0].GroupId' --output text | head -n 1)
      
      # Open NodePort range (30000-32767) in security group
      aws ec2 authorize-security-group-ingress --group-id $NODE_SECURITY_GROUP --protocol tcp --port 30000-32767 --cidr 0.0.0.0/0 2>/dev/null || echo "NodePort range already open or failed to add"
      
      echo "ArgoCD installation and configuration completed!"
      echo "ArgoCD UI accessible at: NodePort 30080"
      echo "Security group $NODE_SECURITY_GROUP updated with NodePort range"
    EOT
  }
}

# Deploy Backend using Helm
resource "null_resource" "deploy_backend" {
  count = var.enable_helm_deployment && contains(var.helm_charts, "backend") ? 1 : 0
  
  depends_on = [null_resource.setup_and_deploy_helm]

  triggers = {
    cluster_name = aws_eks_cluster.main.name
  }

  provisioner "local-exec" {
    command = <<-EOT
      kubectl create namespace backend --dry-run=client -o yaml | kubectl apply -f -
      
      kubectl create secret generic mysql-credentials-v2 \
        --namespace=backend \
        --from-literal=SPRING_DATASOURCE_URL="jdbc:mysql://mysql.mysql.svc.cluster.local:3306/project" \
        --from-literal=SPRING_DATASOURCE_USERNAME=app \
        --from-literal=SPRING_DATASOURCE_PASSWORD=your-db-password \
        --from-literal=SPRING_JPA_HIBERNATE_DDL_AUTO=update \
        --dry-run=client -o yaml | kubectl apply -f -
      
      kubectl create secret generic backend-openai \
        --namespace=backend \
        --from-literal=OPENAI_API_KEY=placeholder-key \
        --dry-run=client -o yaml | kubectl apply -f -
      
      helm upgrade --install backend ${var.helm_charts_path}/backend \
        --namespace backend \
        --create-namespace \
        --values ${var.helm_charts_path}/backend/values.yaml \
        --set existingSecret=mysql-credentials-v2
      
      echo "Backend deployment completed!"
    EOT
  }
}

resource "null_resource" "deploy_additional_charts" {
  for_each = var.enable_helm_deployment ? toset([
    for chart in var.helm_charts : chart 
    if !contains(["crossplane", "istio", "prometheus", "argocd", "backend"], chart)
  ]) : toset([])
  
  depends_on = [
    null_resource.setup_and_deploy_helm,
    null_resource.deploy_aws_load_balancer_controller
  ]

  triggers = {
    cluster_name = aws_eks_cluster.main.name
    chart_name   = each.key
    webhook_wait_version = "1"
  }

  provisioner "local-exec" {
    command = <<-EOT
      echo "Waiting for aws-load-balancer-controller deployment to be available..."
      kubectl -n kube-system rollout status deploy/aws-load-balancer-controller --timeout=300s || true

      echo "Waiting for aws-load-balancer-webhook-service endpoints..."
      for i in $(seq 1 60); do
        EP=$(kubectl -n kube-system get endpoints aws-load-balancer-webhook-service -o jsonpath='{.subsets[*].addresses[*].ip}' 2>/dev/null || true)
        if [ -n "$EP" ]; then echo "ALB webhook endpoints ready: $EP"; break; fi
        echo "Waiting... ($i/60)"; sleep 5;
      done

      case "${each.key}" in
        "redis")
          helm repo add bitnami https://charts.bitnami.com/bitnami
          helm repo update
          helm upgrade --install redis bitnami/redis \
            --namespace redis \
            --create-namespace \
            --values ${var.helm_charts_path}/redis/values.yaml \
          ;;
        "postgresql")
          helm repo add bitnami https://charts.bitnami.com/bitnami
          helm repo update
          helm upgrade --install postgresql bitnami/postgresql \
            --namespace postgresql \
            --create-namespace \
            --values ${var.helm_charts_path}/postgresql/values.yaml
          ;;
        "mysql")
          helm repo add bitnami https://charts.bitnami.com/bitnami
          helm repo update
          helm upgrade --install mysql bitnami/mysql \
            --namespace mysql \
            --create-namespace \
            --values ${var.helm_charts_path}/mysql/values.yaml \
          ;;
      esac
    EOT
  }
}

resource "aws_vpc" "main" {
  count = var.create_vpc ? 1 : 0
  
  cidr_block           = var.vpc_cidr
  enable_dns_hostnames = true
  enable_dns_support   = true
  
  tags = merge(var.tags, {
    Name = "${var.cluster_name}-vpc"
  })
}

resource "aws_internet_gateway" "main" {
  count = var.create_vpc ? 1 : 0
  
  vpc_id = aws_vpc.main[0].id
  
  tags = merge(var.tags, {
    Name = "${var.cluster_name}-igw"
  })
}

resource "aws_subnet" "public" {
  count = var.create_vpc ? 2 : 0
  
  vpc_id                  = aws_vpc.main[0].id
  cidr_block              = cidrsubnet(var.vpc_cidr, 8, count.index)
  availability_zone       = data.aws_availability_zones.available.names[count.index]
  map_public_ip_on_launch = true
  
  tags = merge(var.tags, {
    Name = "${var.cluster_name}-public-${count.index + 1}"
    "kubernetes.io/role/elb" = "1"
  })
}

resource "aws_subnet" "private" {
  count = var.create_vpc ? 2 : 0
  
  vpc_id                  = aws_vpc.main[0].id
  cidr_block              = cidrsubnet(var.vpc_cidr, 8, count.index + 10)
  availability_zone       = data.aws_availability_zones.available.names[count.index]
  map_public_ip_on_launch = false
  
  tags = merge(var.tags, {
    Name = "${var.cluster_name}-private-${count.index + 1}"
    "kubernetes.io/role/internal-elb" = "1"
  })
}

resource "aws_eip" "nat" {
  count  = var.create_vpc ? 1 : 0
  domain = "vpc"
  tags   = merge(var.tags, { Name = "${var.cluster_name}-nat-eip" })
}

resource "aws_nat_gateway" "main" {
  count = var.create_vpc ? 1 : 0
  allocation_id = aws_eip.nat[0].id
  subnet_id     = aws_subnet.public[0].id
  tags = merge(var.tags, { Name = "${var.cluster_name}-nat" })
  depends_on = [aws_internet_gateway.main]
}

resource "aws_route_table" "private" {
  count = var.create_vpc ? 1 : 0
  vpc_id = aws_vpc.main[0].id
  route {
    cidr_block = "0.0.0.0/0"
    nat_gateway_id = aws_nat_gateway.main[0].id
  }
  tags = merge(var.tags, { Name = "${var.cluster_name}-private-rt" })
}

resource "aws_route_table_association" "private" {
  count = var.create_vpc ? 2 : 0
  subnet_id      = aws_subnet.private[count.index].id
  route_table_id = aws_route_table.private[0].id
}

resource "aws_route_table" "public" {
  count = var.create_vpc ? 1 : 0
  
  vpc_id = aws_vpc.main[0].id
  
  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.main[0].id
  }
  
  tags = merge(var.tags, {
    Name = "${var.cluster_name}-public-rt"
  })
}

resource "aws_route_table_association" "public" {
  count = var.create_vpc ? 2 : 0
  
  subnet_id      = aws_subnet.public[count.index].id
  route_table_id = aws_route_table.public[0].id
}

data "aws_availability_zones" "available" {
  state = "available"
}

locals {
  vpc_id = var.create_vpc ? aws_vpc.main[0].id : var.vpc_id
  public_subnet_ids  = var.create_vpc ? aws_subnet.public[*].id  : []
  private_subnet_ids = var.create_vpc ? aws_subnet.private[*].id : var.subnet_ids
  subnet_ids = var.create_vpc ? concat(aws_subnet.public[*].id, aws_subnet.private[*].id) : var.subnet_ids
  vpc_cidr = var.create_vpc ? aws_vpc.main[0].cidr_block : data.aws_vpc.existing[0].cidr_block
}

data "aws_vpc" "existing" {
  count = var.create_vpc ? 0 : 1
  id    = var.vpc_id
}

resource "aws_route53_zone" "main" {
  count = var.enable_route53 ? 1 : 0
  
  name = var.domain_name
  
  tags = merge(var.tags, {
    Name = "${var.cluster_name}-zone"
  })
}

resource "aws_security_group" "alb" {
  count = var.enable_alb ? 1 : 0
  
  name_prefix = "${var.cluster_name}-alb-"
  vpc_id      = local.vpc_id
  
  ingress {
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }
  
  ingress {
    from_port   = 443
    to_port     = 443
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }
  
  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }
  
  tags = merge(var.tags, {
    Name = "${var.cluster_name}-alb-sg"
  })
}

resource "aws_lb" "main" {
  count = var.enable_alb ? 1 : 0
  
  name               = "${var.cluster_name}-alb"
  internal           = false
  load_balancer_type = "application"
  security_groups    = [aws_security_group.alb[0].id]
  subnets            = var.create_vpc ? local.public_subnet_ids : local.subnet_ids
  
  enable_deletion_protection = false
  
  tags = merge(var.tags, {
    Name = "${var.cluster_name}-alb"
  })
}

resource "aws_lb_target_group" "backend" {
  count = var.enable_alb ? 1 : 0
  
  name     = substr(replace("${var.cluster_name}-backend-tg", "-", ""), 0, 32)
  port     = 80
  protocol = "HTTP"
  vpc_id   = local.vpc_id
  
  health_check {
    enabled             = true
    healthy_threshold   = 2
    interval            = 30
    matcher             = "200"
    path                = "/"
    port                = "traffic-port"
    protocol            = "HTTP"
    timeout             = 5
    unhealthy_threshold = 2
  }
  
  tags = merge(var.tags, {
    Name = "${var.cluster_name}-backend-tg"
  })
}

resource "aws_lb_listener" "http" {
  count = var.enable_alb ? 1 : 0
  
  load_balancer_arn = aws_lb.main[0].arn
  port              = "80"
  protocol          = "HTTP"
  
  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.backend[0].arn
  }
  
  tags = merge(var.tags, {
    Name = "${var.cluster_name}-http-listener"
  })
}

resource "aws_security_group" "vpc_link" {
  count = var.enable_api_gateway ? 1 : 0
  
  name_prefix = "${var.cluster_name}-vpc-link-"
  vpc_id      = local.vpc_id
  
  ingress {
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = [local.vpc_cidr]
  }
  
  ingress {
    from_port   = 443
    to_port     = 443
    protocol    = "tcp"
    cidr_blocks = [local.vpc_cidr]
  }
  
  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }
  
  tags = merge(var.tags, {
    Name = "${var.cluster_name}-vpc-link-sg"
  })
}

resource "aws_apigatewayv2_vpc_link" "main" {
  count = var.enable_api_gateway ? 1 : 0
  
  name               = "${var.cluster_name}-vpc-link"
  subnet_ids         = local.subnet_ids
  security_group_ids = [aws_security_group.vpc_link[0].id]
  
  tags = merge(var.tags, {
    Name = "${var.cluster_name}-vpc-link"
  })
}

resource "aws_apigatewayv2_api" "main" {
  count = var.enable_api_gateway ? 1 : 0
  
  name          = "${var.cluster_name}-api"
  protocol_type = "HTTP"
  description   = "API Gateway for ${var.cluster_name}"
  
  cors_configuration {
    allow_credentials = false
    allow_headers     = ["content-type", "x-amz-date", "authorization", "x-api-key"]
    allow_methods     = ["*"]
    allow_origins     = ["*"]
    expose_headers    = ["date", "keep-alive"]
    max_age          = 86400
  }
  
  tags = merge(var.tags, {
    Name = "${var.cluster_name}-api"
  })
}

resource "aws_apigatewayv2_integration" "backend" {
  count = var.enable_api_gateway && var.enable_alb ? 1 : 0
  
  api_id             = aws_apigatewayv2_api.main[0].id
  integration_type   = "HTTP_PROXY"
  integration_uri    = aws_lb_listener.http[0].arn
  integration_method = "ANY"
  connection_type    = "VPC_LINK"
  connection_id      = aws_apigatewayv2_vpc_link.main[0].id
}

resource "aws_apigatewayv2_route" "backend" {
  count = var.enable_api_gateway && var.enable_alb ? 1 : 0
  
  api_id    = aws_apigatewayv2_api.main[0].id
  route_key = "ANY /{proxy+}"
  target    = "integrations/${aws_apigatewayv2_integration.backend[0].id}"
}

resource "aws_apigatewayv2_stage" "main" {
  count = var.enable_api_gateway ? 1 : 0
  
  api_id      = aws_apigatewayv2_api.main[0].id
  name        = "prod"
  auto_deploy = true
  
  tags = merge(var.tags, {
    Name = "${var.cluster_name}-api-stage"
  })
}

resource "aws_cloudfront_distribution" "main" {
  count = var.enable_cloudfront ? 1 : 0
  
  origin {
    domain_name = var.enable_alb ? aws_lb.main[0].dns_name : var.domain_name
    origin_id   = "${var.cluster_name}-origin"
    
    custom_origin_config {
      http_port              = 80
      https_port             = 443
      origin_protocol_policy = "http-only"
      origin_ssl_protocols   = ["TLSv1.2"]
    }
  }
  
  enabled             = true
  default_root_object = "index.html"
  
  default_cache_behavior {
    allowed_methods        = ["DELETE", "GET", "HEAD", "OPTIONS", "PATCH", "POST", "PUT"]
    cached_methods         = ["GET", "HEAD"]
    target_origin_id       = "${var.cluster_name}-origin"
    compress               = true
    viewer_protocol_policy = "redirect-to-https"
    
    forwarded_values {
      query_string = false
      cookies {
        forward = "none"
      }
    }
  }
  
  restrictions {
    geo_restriction {
      restriction_type = "none"
    }
  }
  
  viewer_certificate {
    cloudfront_default_certificate = true
  }
  
  tags = merge(var.tags, {
    Name = "${var.cluster_name}-cloudfront"
  })
}

resource "aws_route53_record" "api" {
  count = var.enable_route53 && var.enable_api_gateway ? 1 : 0
  
  zone_id = aws_route53_zone.main[0].zone_id
  name    = "${var.api_subdomain}.${var.domain_name}"
  type    = "CNAME"
  ttl     = 300
  records = [replace(aws_apigatewayv2_stage.main[0].invoke_url, "https://", "")]
}

resource "aws_route53_record" "main" {
  count = var.enable_route53 && var.enable_cloudfront ? 1 : 0
  
  zone_id = aws_route53_zone.main[0].zone_id
  name    = var.domain_name
  type    = "A"
  
  alias {
    name                   = aws_cloudfront_distribution.main[0].domain_name
    zone_id                = aws_cloudfront_distribution.main[0].hosted_zone_id
    evaluate_target_health = false
  }
}

resource "aws_route53_record" "keycloak" {
  count = var.enable_route53 && var.enable_keycloak_dns && var.enable_alb ? 1 : 0
  
  zone_id = aws_route53_zone.main[0].zone_id
  name    = "${var.keycloak_subdomain}.${var.domain_name}"
  type    = "A"
  
  alias {
    name                   = aws_lb.main[0].dns_name
    zone_id                = aws_lb.main[0].zone_id
    evaluate_target_health = true
  }
}

resource "null_resource" "deploy_aws_load_balancer_controller" {
  count = var.enable_helm_deployment && var.enable_alb ? 1 : 0
  
  depends_on = [
    null_resource.setup_and_deploy_helm,
    aws_lb.main
  ]

  triggers = {
    cluster_name = aws_eks_cluster.main.name
    alb_arn      = var.enable_alb ? aws_lb.main[0].arn : ""
  }

  provisioner "local-exec" {
    command = <<-EOT
      helm repo add eks https://aws.github.io/eks-charts
      helm repo update
      
      kubectl create serviceaccount aws-load-balancer-controller \
        --namespace kube-system \
        --dry-run=client -o yaml | kubectl apply -f -
      
      helm upgrade --install aws-load-balancer-controller eks/aws-load-balancer-controller \
        --namespace kube-system \
        --set clusterName=${aws_eks_cluster.main.name} \
        --set serviceAccount.create=false \
        --set serviceAccount.name=aws-load-balancer-controller \
        --set region=${data.aws_region.current.name} \
        --set vpcId=${local.vpc_id} \
        --wait \
        --timeout 300s
    EOT
  }
}
