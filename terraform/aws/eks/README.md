# EKS Module with Complete Infrastructure Stack

이 EKS 모듈은 AWS EKS 클러스터와 통합된 클라우드 인프라 스택을 배포합니다.

## 특징

- EKS 클러스터 및 노드 그룹 생성
- VPC 및 네트워킹 (신규 또는 기존)
- Application Load Balancer (ALB)
- API Gateway with VPC Link
- Route53 호스팅 존 및 DNS 레코드
- CloudFront CDN 배포
- Helm 차트 배포 및 관리
- AWS Load Balancer Controller 설치

## 지원 Helm 차트

- crossplane
- backend
- prometheus
- istio
- harbor
- keycloak
- redis
- postgresql
- mysql

## 사용법

### 기존 VPC 사용
```hcl
module "eks" {
  source = "./modules/eks"
  
  cluster_name         = "my-eks-cluster"
  kubernetes_version   = "1.28"
  subnet_ids          = ["subnet-12345", "subnet-67890"]
  vpc_id              = "vpc-abcdef123"
  
  node_group_name = "default"
  desired_size    = 3
  max_size        = 5
  min_size        = 1
  instance_types  = ["t3.medium"]
  
  domain_name          = "my-domain.com"
  enable_alb           = true
  enable_api_gateway   = true
  enable_route53       = true
  enable_cloudfront    = true
  
  enable_helm_deployment = true
  helm_charts = [
    "crossplane",
    "backend", 
    "prometheus"
  ]
  helm_charts_path = "../../helm"
  
  tags = {
    Environment = "development"
    Project     = "crossplane-terraform"
  }
}
```

### 새 VPC 생성
```hcl
module "eks" {
  source = "./modules/eks"
  
  create_vpc = true
  vpc_cidr   = "10.0.0.0/16"
  
  cluster_name         = "my-eks-cluster"
  kubernetes_version   = "1.28"
  
  node_group_name = "default"
  desired_size    = 2
  max_size        = 4
  min_size        = 1
  instance_types  = ["t3.medium"]
  
  domain_name          = "kmkhm.shop"
  enable_alb           = true
  enable_api_gateway   = true
  enable_route53       = true
  enable_cloudfront    = true
  enable_keycloak_dns  = true
  
  enable_helm_deployment = true
  helm_charts = [
    "crossplane",
    "backend"
  ]
  
  tags = {
    Environment = "production"
    Project     = "crossplane-terraform"
  }
}
```

## 변수 설명

### 기본 EKS 변수
- `cluster_name`: EKS 클러스터 이름
- `kubernetes_version`: Kubernetes 버전 (기본값: "1.28")
- `subnet_ids`: 서브넷 ID 목록
- `security_group_ids`: 보안 그룹 ID 목록

### Helm 배포 변수
- `enable_helm_deployment`: Helm 차트 배포 활성화 여부 (기본값: true)
- `helm_charts`: 배포할 Helm 차트 목록
- `helm_charts_path`: Helm 차트 디렉토리 경로 (기본값: "../../helm")
- `helm_timeout`: Helm 작업 타임아웃 (초, 기본값: 600)

## 출력값

- `cluster_endpoint`: EKS 클러스터 엔드포인트
- `cluster_certificate_authority_data`: 클러스터 인증서 데이터
- `deployed_helm_charts`: 배포된 Helm 차트 목록
- `cluster_token`: kubectl 인증 토큰 (민감 정보)

## 사전 요구사항

배포 전 다음 도구들을 설치해야 합니다:

### 필수 설치
```bash
# AWS CLI
brew install awscli
aws configure

# kubectl
brew install kubectl

# Helm
brew install helm
# 또는
curl https://raw.githubusercontent.com/helm/helm/main/scripts/get-helm-3 | bash
```

### 설치 확인
```bash
aws --version
kubectl version --client
helm version
```

## 주의사항

1. AWS CLI 설정: 로컬 환경에 AWS CLI가 설정되어 있어야 합니다.
2. kubectl 및 Helm: 사전에 설치되어 있어야 합니다.
3. 권한: EKS 클러스터 생성 및 관리 권한이 필요합니다.
4. 네트워크: 퍼블릭 엔드포인트가 활성화되어야 Helm 배포가 가능합니다.

## 배포 순서

1. EKS 클러스터 생성
2. 노드 그룹 생성
3. kubeconfig 업데이트
4. kubectl 및 Helm 설치
5. 네임스페이스 생성
6. Helm 차트 순차 배포

## 트러블슈팅

### Helm 배포 실패 시
```bash
# 클러스터 상태 확인
kubectl get nodes
kubectl get pods --all-namespaces

# Helm 릴리스 확인
helm list --all-namespaces
```

### 로그 확인
```bash
# EKS 클러스터 로그 확인
aws logs describe-log-groups --log-group-name-prefix /aws/eks/my-eks-cluster
```
