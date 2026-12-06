# CloudExchange 인프라

CloudExchange는 AWS EKS에서 실행되는 멀티 클라우드 프로비저닝 플랫폼이다. 이 저장소는 플랫폼 자체를 실행하는 AWS 인프라, 클러스터에 배포하는 앱, 고객 계정의 리소스를 생성하기 위한 Crossplane 정의를 담고 있다.

| 사용자가 하는 일 | 요청 경로 |
| --- | --- |
| 웹 페이지 열기 | 브라우저 → CloudFront → 비공개 S3 버킷 |
| API 호출 | 브라우저 → API Gateway HTTP API → VPC Link → 내부 ALB → EKS 백엔드 Pod |
| 고객 인프라 신청 | 백엔드에서 고객별 인증과 Crossplane 정의를 사용해 대상 클라우드에 요청 |

| 디렉터리 | 담당하는 일 |
| --- | --- |
| `terraform/platform` | 새 VPC, 두 가용 영역의 서브넷, EKS, IAM, CloudFront와 S3 |
| `terraform/bootstrap` | Argo CD 설치 및 루트 Application 등록 |
| `gitops`, `helm`, `manifests` | 컨트롤러, 앱, 스토리지, HTTP 라우팅 선언 |
| `terraform/api` | Ingress가 생성한 내부 ALB의 리스너와 API Gateway 연결 |
| `helm/crossplane`, `*-customer-setup` | 고객용 AWS·Azure·GCP 리소스 정의와 온보딩 도구 |
| `reference/crossplane-earlier` | 기존 중복 디렉터리에만 있던 다른 버전의 고객 프로비저닝 정의. 자동 동기화 범위 밖에 보관 |

[설계와 배포 순서](docs/architecture.md) · [실제 코드로 읽는 Terraform 문법](docs/terraform-guide.md)

제출본에서 내부 ALB 경로를 정리했다. 과거에 어떤 구성이 배포되었는지는 이 브랜치만으로 입증할 수 없다. 기본 범위는 코드·설계 검토이며 실제 적용에는 AWS 계정, 프론트 빌드, 실행 가능한 백엔드 이미지와 고객별 인증 설정이 필요하다.
