terraform {
  required_version = ">= 1.6, < 2.0"
  required_providers {
    aws  = { source = "hashicorp/aws", version = "~> 5.100.0" }
    helm = { source = "hashicorp/helm", version = "~> 2.17.0" }
  }
}

data "terraform_remote_state" "platform" {
  backend = "local"
  config  = { path = "${path.module}/../platform/terraform.tfstate" }
}

locals {
  platform = data.terraform_remote_state.platform.outputs.platform
}

provider "aws" {
  region = local.platform.region
}

data "aws_eks_cluster" "platform" {
  name = local.platform.name
}

provider "helm" {
  kubernetes {
    host                   = data.aws_eks_cluster.platform.endpoint
    cluster_ca_certificate = base64decode(data.aws_eks_cluster.platform.certificate_authority[0].data)
    exec {
      api_version = "client.authentication.k8s.io/v1beta1"
      command     = "aws"
      args        = ["eks", "get-token", "--cluster-name", local.platform.name, "--region", local.platform.region]
    }
  }
}

variable "repo_url" {
  type    = string
  default = "https://github.com/lsh202/cloud-native-infrastructure.git"
}

variable "revision" {
  type    = string
  default = "submission/eks-internal-alb"
}

resource "helm_release" "argocd" {
  name             = "argocd"
  namespace        = "argocd"
  create_namespace = true
  repository       = "https://argoproj.github.io/argo-helm"
  chart            = "argo-cd"
  version          = "8.3.5"
  timeout          = 600
  values = [yamlencode({
    extraObjects = [{
      apiVersion = "argoproj.io/v1alpha1"
      kind       = "Application"
      metadata   = { name = "platform", namespace = "argocd" }
      spec = {
        project     = "default"
        destination = { server = "https://kubernetes.default.svc", namespace = "argocd" }
        source = {
          repoURL        = var.repo_url
          targetRevision = var.revision
          path           = "gitops"
          helm = { valuesObject = {
            repoURL          = var.repo_url
            revision         = var.revision
            cluster          = local.platform.name
            region           = local.platform.region
            vpcId            = local.platform.vpc_id
            albSecurityGroup = local.platform.alb_sg
            albRole          = local.platform.roles.alb
            autoscalerRole   = local.platform.roles.autoscaler
          } }
        }
        syncPolicy = { automated = { prune = true, selfHeal = true } }
      }
    }]
  })]
}
