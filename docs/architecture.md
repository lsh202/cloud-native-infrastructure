# 플랫폼 설계와 검토 순서

## 누가 무엇을 만드는가

Terraform의 platform 구성은 서울 리전에 새 VPC를 만든다. 두 가용 영역에 공용·사설 서브넷을 하나씩 두며 워커 노드는 사설 서브넷에 배치한다. 사설 서브넷의 인터넷 아웃바운드는 공용 서브넷의 NAT Gateway 하나를 공유한다. NAT 비용을 한 대로 제한한 대신 해당 가용 영역 장애의 영향을 함께 받는다. 기본 노드 그룹은 t3.medium 두 대, 최소 한 대, 최대 네 대다. 고객 Provider와 모니터링을 활성화하면 실제 메모리 요청량을 기준으로 노드 사양과 상한을 정해야 한다.

EKS API는 배포 담당자의 kubectl·Helm 요청을 받는다. 공개 API 접근은 admin_cidrs로 제한하고 클러스터 내부에서는 사설 엔드포인트를 사용한다. Autoscaler, AWS Load Balancer Controller, EBS CSI에는 각각 전용 ServiceAccount와 IRSA 역할을 연결한다. ALB 컨트롤러 정책 원본은 [컨트롤러 v2.13.4](https://github.com/kubernetes-sigs/aws-load-balancer-controller/blob/v2.13.4/docs/install/iam_policy.json)이다.

## 사용자 요청

1. 브라우저가 CloudFront에서 정적 파일을 받는다. CloudFront는 OAC로 S3 요청을 서명하고, 버킷 정책은 이 배포의 ARN에만 객체 읽기를 허용한다.
2. 프론트가 API URL로 요청하면 API Gateway가 VPC Link를 통해 내부 ALB의 HTTP 80 리스너로 보낸다. ALB 전면 보안 그룹은 VPC Link의 보안 그룹만 허용한다. 브라우저에서 API Gateway까지는 HTTPS, VPC 내부 HTTP는 이 설계의 선택이다.
3. Argo CD가 backend 네임스페이스에 Ingress와 ClusterIP Service를 적용한다. AWS Load Balancer Controller는 Ingress에 맞춰 내부 ALB와 IP 대상 그룹을 구성한다. Service가 선택한 준비 상태의 백엔드 Pod IP와 포트 8080이 대상이다. 컨트롤러와 EKS API 서버는 요청을 전달하는 프록시가 아니다.
4. API 단계는 클러스터 태그와 `backend/backend` Ingress 스택 태그로 ALB를 조회한 뒤 리스너 ARN을 참조한다. ALB 소유자는 컨트롤러 하나다. Ingress를 다시 만들어 ALB가 교체되면 api 단계의 plan과 apply로 새 리스너를 반영해야 한다.

과거 저장소에는 공개 NLB 기반 ingress-nginx와 별도 ALB 예제가 공존했다. 이번 제출본에서는 내부 ALB를 선택했다. GKE·VPN·Istio 실험과 Keycloak은 플랫폼 실행 경로에서 제외했다. 고객의 GKE를 만드는 XRD·Composition과 고객 온보딩 코드는 별도의 기능으로 보존했다.

## 코드 검토

프로젝트 루트에서 실행한다. 세 디렉터리는 각각 독립적인 Terraform root다.

```sh
terraform fmt -check -recursive terraform
for root in platform bootstrap api; do
  terraform -chdir=terraform/$root init -backend=false
  terraform -chdir=terraform/$root validate
done
```

validate는 구문·참조·공급자 스키마를 확인한다. AWS 권한, 이미지 가용성, Pod 기동, ALB 헬스체크, 고객 자원 생성을 검증하려면 별도 실행 환경이 필요하다.

## 실제로 재구성할 때

1. 실행할 AWS 계정·리전에서 EKS 1.34, 사용하려는 Helm 차트·이미지와 노드 사양을 확인한다. `terraform/platform/terraform.tfvars.example`을 같은 디렉터리의 `terraform.tfvars`로 복사하고 예시 CIDR을 배포 담당자의 실제 공인 IP 대역으로 바꾼다. 기본 URL은 AWS 제공 도메인이다. 자체 도메인은 platform 입력 `dns = { zone_id = "...", frontend = "app.example.org", api = "api.example.org" }`로 설정한다. 위임된 기존 공개 Route 53 영역이 필요하다.
2. platform에서 init → plan → apply 순으로 실행한다. bootstrap과 api는 같은 체크아웃에서 이 단계의 로컬 state 출력을 읽는다. state는 Git에 올리지 않는다. 팀 환경에서 원격 백엔드를 사용하려면 두 소비자의 remote_state 경로도 함께 바꾼다.
3. 클러스터 생성 권한으로 kubeconfig를 준비한다. backend 네임스페이스의 `backend-runtime` Secret에는 `SPRING_DATASOURCE_USERNAME`, `SPRING_DATASOURCE_PASSWORD`, `SPRING_DATA_REDIS_PASSWORD`, `JWT_ACCESS_TOKEN_SECRET`, `JWT_REFRESH_TOKEN_SECRET` 등 앱 이미지가 요구하는 키를 넣는다. 기존 앱의 kubeconfig 마운트 계약에 맞춰 `my-kubeconfig-secret`의 `config` 키에는 고객 리소스 요청에 필요한 권한만 있는 kubeconfig를 공급한다. database 네임스페이스의 `postgres-auth`에는 `postgres-password`, `password`를, redis 네임스페이스의 `redis-auth`에는 `redis-password`를 넣는다. DB 앱 사용자 app의 password와 Redis 비밀번호는 backend-runtime에 각각 일치시킨다. 프론트 빌드와 백엔드 이미지는 별도 산출물이다. helm/backend/values.yaml에서 실제 이미지 태그와 인증 없이 200을 반환하는 헬스체크 경로를 확인한다.
4. bootstrap에서 init → plan → apply. Terraform의 Helm provider는 AWS CLI의 eks get-token으로 접속한다. Argo CD가 Git 브랜치의 gitops 차트를 읽고 컨트롤러·스토리지·백엔드·DB·관측 도구·Crossplane 코어를 동기화한다. 리포지토리를 포크하거나 병합하면 bootstrap의 repo_url과 revision을 변경한다. 기본 리비전은 제출 브랜치다.
5. `kubectl -n argocd get applications`, `kubectl -n backend get ingress,svc,endpointslices`로 동기화와 실제 엔드포인트를 확인한다. Ingress 주소, HTTP 리스너, 대상 그룹의 healthy 상태가 확인되면 api에서 init → plan → apply. 먼저 실행하면 리스너 조회가 실패한다. api_url을 프론트 빌드 설정에 넣고 정적 파일을 frontend_bucket에 업로드한다. API의 CORS 허용 출처는 해당 프론트 도메인이다. CORS는 인증이 아니며 고객 리소스 요청에 대한 권한 검사는 백엔드의 책임이다.
6. 고객 Provider·Function·XRD·Composition은 helm/crossplane에서 제공한다. 각 클라우드의 고객 인증을 준비한 후 gitops/values.yaml의 customerDefinitions에서 사용할 클라우드만 true로 바꾼다. Argo CD가 지정된 파일만 읽어 Provider·Function·XRD·Composition을 동기화한다. 고객별 ProviderConfig와 실제 XR 생성은 별도다. AWS EKS Composition 두 파일은 동일한 이름이므로 GitOps는 v2 파일 하나를 선택한다. 샘플 XR을 동기화하면 실제 고객 자원이 생성될 수 있어 예제·고객별 ProviderConfig는 기본 Application에 포함하지 않았다. AWS 옵션은 기존 Provider 목록에서 S3 패키지도 함께 선택해 S3 Composition의 관리 리소스 타입을 제공한다. 기존 예제의 계정·도메인·자원명·Secret 참조는 실제 고객 설정에 맞춰야 한다.
7. 종료 시 고객 리소스와 XR의 정리·보존 정책을 먼저 확인한다. API 통합을 제거한 뒤 GitOps 동기화를 중단하고 자식 앱의 Ingress와 PVC를 의도에 맞게 정리한다. ALB 컨트롤러가 ALB·대상 그룹을 지운 뒤 컨트롤러와 bootstrap을 제거한다. 버킷 객체와 잔여 EBS 볼륨을 확인한 다음 platform을 제거한다.

선택 배포인 Harbor·MySQL은 gitops 차트의 harborEnabled·mysqlEnabled로 관리한다. 활성화 전에 전용 Secret, 저장소 이미지, DNS와 PVC 요건을 확인한다. 고객 인증 값이나 앱 비밀 값은 Terraform 코드와 GitOps values에 넣지 않는다.
