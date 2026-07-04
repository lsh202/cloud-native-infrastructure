# 멀티 클라우드 쿠버네티스 인프라

이 프로젝트는 AWS EKS와 GCP GKE를 연동하여 하나의 쿠버네티스 클러스터처럼 작동하는 멀티 클라우드 환경을 구성합니다.

## 📁 폴더 구조

```
infra/
├── terraform/                 # Terraform 인프라 코드
│   ├── aws/                  # AWS EKS 클러스터
│   │   ├── main.tf          # EKS 클러스터 및 노드 그룹
│   │   ├── eks.tf           # EKS 관련 리소스 (VPC, 서브넷, IAM 등)
│   │   ├── variables.tf     # AWS 변수 정의
│   │   ├── outputs.tf       # AWS 출력값
│   │   ├── provider.tf      # AWS 프로바이더 설정
│   │   ├── terraform.tfvars # AWS 변수 값
│   │   └── .gitignore       # Git 무시 파일
│   └── gcp/                  # GCP GKE 클러스터
│       ├── main.tf          # GKE 클러스터
│       ├── variables.tf     # GCP 변수 정의
│       ├── outputs.tf       # GCP 출력값
│       ├── provider.tf      # Google 프로바이더 설정
│       ├── terraform.tfvars # GCP 변수 값
│       └── .gitignore       # Git 무시 파일
├── helm/                      # Helm 차트
├── multicluster-istio.yaml   # 멀티 클러스터 Istio 설정
└── .gitignore                # Git 무시 파일
```

## 🚀 사용 방법

### 1. AWS EKS 클러스터 생성
```bash
cd terraform/aws
terraform init
terraform plan
terraform apply
```

### 2. GCP GKE 클러스터 생성
```bash
cd terraform/gcp
terraform init
terraform plan
terraform apply
```

### 3. 멀티 클러스터 Istio 설정
```bash
kubectl apply -f multicluster-istio.yaml
```

## 🔧 주요 기능

- **AWS EKS**: 서울 리전 (ap-northeast-2)
- **GCP GKE**: 서울 리전 (asia-northeast3)
- **Istio 멀티 클러스터**: 클러스터 간 서비스 디스커버리
- **로드 밸런싱**: 두 클러스터 간 트래픽 분산

## 📋 사전 요구사항

- AWS CLI 및 인증 설정
- Google Cloud CLI 및 인증 설정
- Terraform 설치
- kubectl 설치