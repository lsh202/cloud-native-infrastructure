# Crossplane UXP 2.0 Infrastructure as Code

이 디렉토리는 **UXP 2.0**과 **새로운 Upjet AWS Provider v2**를 사용하여 클라우드 인프라를 Kubernetes 리소스로 관리하는 Helm Chart입니다.

## 🆕 Crossplane 2.0 주요 변경사항

### ❌ Deprecated (제거됨)
- **Claim 방식**: `AppStackClaim`, `EC2InstanceClaim` 등이 더 이상 지원되지 않음
- **claimNames**: XRD에서 `claimNames` 섹션이 제거됨
- **LegacyCluster scope**: `scope: LegacyCluster`가 `scope: Cluster`로 변경됨
- **XRD API v1**: `apiextensions.crossplane.io/v1` → `v2`로 업그레이드

### ✅ 새로운 방식
- **직접 XR 생성**: Claim 대신 `AppStack`, `EC2Instance` 등을 직접 생성
- **Pipeline 모드**: Composition에서 Pipeline 모드 사용으로 복잡한 리소스 생성 지원
- **새로운 scope**: `scope: Cluster` (클러스터 전체에서 사용 가능)
- **XRD API v2**: `apiextensions.crossplane.io/v2` 사용으로 향상된 기능
- **Default Composition**: `defaultCompositionRef`로 자동 Composition 선택
- **Composition API v1**: `apiextensions.crossplane.io/v1` 유지 (2.0에서도 지원)

## 🏗️ 구성 요소

### 1. Core Components
- **Chart.yaml**: Helm Chart 메타데이터
- **values.yaml**: Crossplane 설정값
- **crossplane-application.yaml**: ArgoCD Application

### 2. Providers
- **providers/aws-provider.yaml**: AWS EC2 Provider v2 + Family Provider v2 설정
- AWS 자격 증명은 별도 Secret으로 관리
- 새로운 Upjet 기반 Provider 사용

### 3. Resource Definitions (XRD) - v2 API
- **xrds/appstack-definition.yaml**: AppStack Composite Resource Definition
- **xrds/ec2-definition.yaml**: EC2 Instance XRD
- **xrds/networkprofile-definition.yaml**: Network Profile XRD
- **xrds/rds-definition.yaml**: RDS Instance XRD
- **xrds/s3-definition.yaml**: S3 Bucket XRD

### 4. Compositions - v1 API (2.0에서도 지원)
- **compositions/appstack-new-composition.yaml**: AppStack을 실제 클라우드 리소스로 매핑
- AWS VPC, Subnet, Security Group, RDS, EC2, S3 등으로 변환
- Pipeline 모드로 복잡한 리소스 생성 지원

### 5. Examples
- **examples/test-appstack.yaml**: AppStack 사용 예시 (Claim 방식 아님)

## 🚀 사용법

### 1. AppStack 생성 (새로운 방식)
```yaml
apiVersion: platform.example.org/v1alpha1
kind: AppStack
metadata:
  name: my-appstack
spec:
  teamName: "team-a"
  provider: "aws"
  providerConfigRef:
    name: "team-a-aws"
  compositionSelector:
    matchLabels:
      stack: "app"
      network: "new"
  parameters:
    mode: "new"
    cidrBlock: "10.110.0.0/16"
    ec2:
      ami: "ami-0bb84b8ffd87024d8"
      instanceType: "t3.micro"
    rds:
      engine: "postgres"
      engineVersion: "14"
      instanceClass: "db.t3.micro"
      storageGB: 20
      dbName: "myappdb"
      username: "admin"
    s3:
      bucketName: "my-appstack-bucket-12345"
      versioning: true
```

### 2. 자동 변환
UXP 2.0과 새로운 Upjet AWS Provider가 위의 간단한 스펙을 복잡한 인프라로 자동 변환:
- VPC, Subnet, Security Group 생성
- RDS 인스턴스 생성
- EC2 인스턴스 생성
- S3 버킷 생성

## 🔧 설정

### 🚀 순서별 안전 설치 (권장)

#### **0단계: 기존 리소스 정리**
```bash
# 기존 Claim 방식 리소스들 정리
chmod +x cleanup-old-resources.sh
./cleanup-old-resources.sh
```

#### **1단계: Helm Repository 등록**
```bash
# UXP 2.0 Helm Repository 추가
helm repo add upbound-stable https://charts.upbound.io/stable

# Repository 업데이트
helm repo update

# 사용 가능한 차트 확인
helm search repo upbound-stable/crossplane
```

#### **2단계: Crossplane Core 설치**
```bash
# Helm으로 Crossplane Core 설치
helm install crossplane upbound-stable/crossplane \
  --namespace crossplane-system \
  --create-namespace \
  --devel \
  --values values.yaml

# 설치 완료 확인
kubectl get pods -n crossplane-system
```

#### **3단계: AWS Provider 설치**
```bash
# Provider 설치
kubectl apply -f providers/aws-provider.yaml

# Provider 상태 확인 (Healthy 상태까지 대기)
kubectl wait --for=condition=Healthy providers/provider-aws-ec2 --timeout=300s
kubectl wait --for=condition=Healthy providers/provider-family-aws --timeout=300s
```

#### **4단계: 새로운 XRD 등록 (v2 API)**
```bash
# XRD 등록
kubectl apply -f xrds/

# XRD 등록 확인
kubectl wait --for=condition=Established crd/appstacks.platform.example.org --timeout=60s
kubectl wait --for=condition=Established crd/ec2instances.platform.example.org --timeout=60s
kubectl wait --for=condition=Established crd/networkprofiles.platform.example.org --timeout=60s
kubectl wait --for=condition=Established crd/rdsinstances.platform.example.org --timeout=60s
kubectl wait --for=condition=Established crd/s3buckets.platform.example.org --timeout=60s
```

#### **5단계: Composition 등록 (v1 API)**
```bash
# Composition 등록
kubectl apply -f compositions/

# Composition 상태 확인
kubectl get composition
```

#### **6단계: 테스트**
```bash
# 테스트 AppStack 생성
kubectl apply -f examples/test-appstack.yaml

# 상태 확인
kubectl get appstack test-appstack
kubectl describe appstack test-appstack
```

## 🔄 마이그레이션 가이드

### 기존 Claim 방식에서 새로운 방식으로 전환

1. **기존 리소스 정리**
   ```bash
   ./cleanup-old-resources.sh
   ```

2. **새로운 리소스 적용**
   ```bash
   ./apply-new-resources.sh
   ```

3. **기존 Claim YAML 수정**
   - `kind: AppStackClaim` → `kind: AppStack`
   - `namespace` 필드 제거
   - 나머지 스펙은 동일하게 유지

## 📋 지원하는 리소스

### AWS
- **Compute**: EC2 Instance
- **Database**: RDS Instance (PostgreSQL, MySQL, MariaDB)
- **Storage**: S3 Bucket
- **Network**: VPC, Subnet, Security Group
- **Database**: RDS Subnet Group

### GCP (향후 지원 예정)
- **Compute**: Compute Instance
- **Database**: Cloud SQL
- **Storage**: Cloud Storage Bucket
- **Network**: VPC, Subnet, Firewall

### Azure (향후 지원 예정)
- **Compute**: Virtual Machine
- **Database**: Azure Database for PostgreSQL/MySQL
- **Storage**: Blob Storage
- **Network**: Virtual Network, Subnet, Network Security Group

## 🚨 주의사항

1. **Claim 방식 제거**: Crossplane 2.0에서는 Claim 방식이 더 이상 지원되지 않습니다.
2. **직접 XR 생성**: 모든 리소스는 직접 XR을 생성하여 관리해야 합니다.
3. **Pipeline 모드**: 복잡한 리소스 생성은 Composition의 Pipeline 모드를 사용합니다.
4. **ProviderConfig**: 각 팀별로 적절한 ProviderConfig가 설정되어 있어야 합니다.
5. **Scope 변경**: `LegacyCluster` → `Cluster`로 변경되었습니다.
6. **API 버전**: XRD는 v2, Composition은 v1 사용

## 🔧 2.0 개선사항

### XRD 개선
- **API v2**: `apiextensions.crossplane.io/v2` 사용
- **Default Composition**: `defaultCompositionRef`로 자동 선택
- **Enhanced Schema**: 더 나은 타입 정의와 검증

### Composition 개선
- **API v1**: `apiextensions.crossplane.io/v1` 유지 (2.0 호환)
- **Pipeline 모드**: 복잡한 리소스 생성 지원
- **Function 기반**: `upbound-function-patch-and-transform` 사용

## 📚 참고 자료

- [Crossplane 2.0 Migration Guide](https://docs.crossplane.io/v2.0/concepts/migration/)
- [Crossplane 2.0 Scope Changes](https://docs.crossplane.io/v2.0/concepts/composite-resources/)
- [Crossplane 2.0 API Reference](https://docs.crossplane.io/v2.0/concepts/composite-resource-definitions/)
- [UXP 2.0 Documentation](https://docs.upbound.io/uxp/)
- [Upjet AWS Provider v2](https://marketplace.upbound.io/providers/upbound/provider-aws-ec2)
