# 멀티클러스터 Istio 서비스 메시

이 프로젝트는 AWS EKS와 GCP GKE 클러스터 간에 Istio를 사용하여 서비스 메시를 구성하고, 트래픽을 분산하는 멀티클러스터 환경을 제공합니다.

## 🏗️ 아키텍처

```
Internet
    │
    ▼
Istio Ingress Gateway (AWS EKS)
    │
    ├── AWS EKS Backend (50%)
    └── GCP GKE Backend (50%)
```

## 📁 파일 구조

```
infra/helm/istio/
├── Chart.yaml                 # 통합된 Helm Chart 메타데이터
├── values/                    # Values 파일들
│   ├── README.md             # Values 파일 설명
│   ├── values.yaml           # 기본 설정값 (통합)
│   ├── values-aws.yaml       # AWS EKS 전용 설정
│   └── values-gcp.yaml       # GCP GKE 전용 설정
├── test-app/                  # 테스트 애플리케이션 템플릿
│   └── templates/            # Kubernetes 리소스 템플릿
│       ├── namespace.yaml    # 네임스페이스
│       ├── aws-backend.yaml # AWS 백엔드
│       ├── gcp-backend.yaml # GCP 백엔드
│       ├── istio-config.yaml # Istio 설정
│       └── _helpers.tpl      # Helm 헬퍼 함수
├── deploy.sh                  # 통합 배포 스크립트
├── test-traffic.sh           # 트래픽 테스트 스크립트
└── README.md                 # 이 파일
```

## 🚀 빠른 시작

### 1. 사전 요구사항

- AWS EKS 클러스터가 실행 중
- GCP GKE 클러스터가 실행 중
- `kubectl`이 설치되어 있고 두 클러스터에 연결됨
- `helm`이 설치됨
- AWS CLI와 GCP CLI가 설정됨

### 2. 배포

```bash
# 스크립트 실행 권한 부여
chmod +x deploy.sh test-traffic.sh

# Istio와 테스트 애플리케이션 배포 (AWS + GCP)
./deploy.sh
```

### 3. 상태 확인

```bash
# AWS EKS 상태 확인
kubectl config use-context arn:aws:eks:ap-northeast-2:$(aws sts get-caller-identity --query Account --output text):cluster/eks-multinode
kubectl get pods -n istio-system
kubectl get pods -n test-app

# GCP GKE 상태 확인
kubectl config use-context gke_gcp-k8s-kluster_asia-northeast3_gke-multinode
kubectl get pods -n istio-system
kubectl get pods -n test-app
```

### 4. 트래픽 분산 테스트

```bash
# 트래픽 분산 테스트 실행
./test-traffic.sh
```

## ⚙️ 설정

### Values 파일 구조

- **`values/values.yaml`**: 기본 설정값 (통합)
- **`values/values-aws.yaml`**: AWS EKS 전용 설정
  - 네트워크: `aws-eks-cluster`
  - AWS LoadBalancer 어노테이션 포함
  - AWS 백엔드만 활성화
- **`values/values-gcp.yaml`**: GCP GKE 전용 설정
  - 네트워크: `gcp-gke-cluster`
  - GCP 백엔드만 활성화

### 주요 설정 옵션

```yaml
# Istio 설정
istio:
  istiod:
    global:
      multiCluster:
        enabled: true
      network: "aws-eks-cluster"  # 또는 "gcp-gke-cluster"
  
  gateway:
    service:
      type: LoadBalancer
      annotations: {}  # AWS 전용 어노테이션

# 테스트 애플리케이션 설정
testApp:
  awsBackend:
    enabled: true   # AWS에서만 true
    replicas: 2
  gcpBackend:
    enabled: true   # GCP에서만 true
    replicas: 2
```

## 🔧 수동 배포

### AWS EKS에만 배포

```bash
kubectl config use-context arn:aws:eks:ap-northeast-2:$(aws sts get-caller-identity --query Account --output text):cluster/eks-multinode

helm upgrade --install istio-multicluster . \
    --namespace istio-system \
    --create-namespace \
    --values values/values-aws.yaml \
    --wait
```

### GCP GKE에만 배포

```bash
kubectl config use-context gke_gcp-k8s-kluster_asia-northeast3_gke-multinode

helm upgrade --install istio-multicluster . \
    --namespace istio-system \
    --create-namespace \
    --values values/values-gcp.yaml \
    --wait
```

### 통합 배포 (권장)

```bash
# AWS와 GCP 모두에 배포
./deploy.sh
```

## 📊 모니터링

### Kiali 대시보드

```bash
# AWS EKS에서 Kiali 포트포워딩
kubectl config use-context arn:aws:eks:ap-northeast-2:$(aws sts get-caller-identity --query Account --output text):cluster/eks-multinode
kubectl port-forward svc/kiali 20001:20001 -n istio-system

# 브라우저에서 http://localhost:20001 접속
```

### Grafana 대시보드

```bash
# Grafana 포트포워딩
kubectl port-forward svc/grafana 3000:3000 -n istio-system

# 브라우저에서 http://localhost:3000 접속
```

## 🧹 정리

### 특정 클러스터에서 제거

```bash
# AWS EKS에서 제거
kubectl config use-context arn:aws:eks:ap-northeast-2:$(aws sts get-caller-identity --query Account --output text):cluster/eks-multinode
helm uninstall istio-multicluster -n istio-system

# GCP GKE에서 제거
kubectl config use-context gke_gcp-k8s-kluster_asia-northeast3_gke-multinode
helm uninstall istio-multicluster -n istio-system
```

## 🔍 문제 해결

### 일반적인 문제들

1. **Ingress Gateway IP가 할당되지 않음**
   - LoadBalancer 서비스가 준비될 때까지 기다리세요
   - `kubectl get svc -n istio-system istio-ingressgateway`로 상태 확인

2. **트래픽이 한 클러스터로만 라우팅됨**
   - VirtualService 설정 확인
   - 두 클러스터의 백엔드 서비스가 모두 실행 중인지 확인

3. **Istio 설치 실패**
   - 클러스터 리소스 확인
   - Helm 차트 버전 호환성 확인

4. **Values 파일 불일치**
   - `values/values-aws.yaml`과 `values/values-gcp.yaml`의 설정 확인
   - 네트워크 이름이 올바르게 설정되었는지 확인

## 🌟 장점

### 통합된 Helm Chart의 이점

1. **일관성**: 하나의 Chart로 모든 리소스 관리
2. **유지보수**: 설정 변경 시 한 곳에서만 수정
3. **재사용성**: 다른 환경에도 쉽게 적용 가능
4. **버전 관리**: Chart 버전으로 전체 시스템 버전 관리
5. **Values 분리**: 환경별 설정을 values 폴더로 체계적 관리

## 📚 참고 자료

- [Istio 공식 문서](https://istio.io/docs/)
- [Helm 공식 문서](https://helm.sh/docs/)
- [Kubernetes 멀티클러스터 가이드](https://kubernetes.io/docs/concepts/cluster-administration/multicluster/)
- [Istio 멀티클러스터 설치](https://istio.io/latest/docs/setup/install/multicluster/)
