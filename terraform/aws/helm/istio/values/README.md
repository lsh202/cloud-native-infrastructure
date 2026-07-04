# Values 파일 설명

이 폴더에는 Helm Chart 배포 시 사용할 values 파일들이 있습니다.

## 📁 파일 목록

### `values.yaml`
- **용도**: 기본 설정값 (통합)
- **설명**: 모든 환경에서 공통으로 사용되는 기본 설정
- **사용처**: 개발/테스트 환경 또는 기본 설정 참조용

### `values-aws.yaml`
- **용도**: AWS EKS 전용 설정
- **설명**: AWS EKS 클러스터에 배포할 때 사용
- **주요 설정**:
  - 네트워크: `aws-eks-cluster`
  - AWS LoadBalancer 어노테이션 포함
  - AWS 백엔드만 활성화 (replicas: 2)
  - GCP 백엔드 비활성화 (replicas: 0)
  - 트래픽 가중치: AWS 100%, GCP 0%

### `values-gcp.yaml`
- **용도**: GCP GKE 전용 설정
- **설명**: GCP GKE 클러스터에 배포할 때 사용
- **주요 설정**:
  - 네트워크: `gcp-gke-cluster`
  - GCP 백엔드만 활성화 (replicas: 2)
  - AWS 백엔드 비활성화 (replicas: 0)
  - 트래픽 가중치: AWS 0%, GCP 100%

## 🔧 사용 방법

### AWS EKS에 배포
```bash
helm upgrade --install istio-multicluster . \
    --namespace istio-system \
    --create-namespace \
    --values values/values-aws.yaml \
    --wait
```

### GCP GKE에 배포
```bash
helm upgrade --install istio-multicluster . \
    --namespace istio-system \
    --create-namespace \
    --values values/values-gcp.yaml \
    --wait
```

### 자동 배포 (권장)
```bash
./deploy.sh
```

## 📝 설정 커스터마이징

각 values 파일을 수정하여 환경별 설정을 조정할 수 있습니다:

- **리소스 제한**: CPU, 메모리 요청/제한
- **레플리카 수**: 백엔드 서비스 개수
- **이미지**: 컨테이너 이미지 버전
- **포트**: 서비스 포트 설정
- **네트워크**: 멀티클러스터 네트워크 이름

## 🔍 파일 구조

```
values/
├── README.md          # 이 파일
├── values.yaml        # 기본 설정
├── values-aws.yaml    # AWS 전용 설정
└── values-gcp.yaml    # GCP 전용 설정
```



