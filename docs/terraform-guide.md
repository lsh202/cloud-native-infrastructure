# 이 프로젝트 코드로 Terraform 다시 읽기

## 출발점

Terraform은 한 디렉터리의 .tf 파일들을 하나의 모듈로 해석한다. 파일명의 순서로 실행하지 않는다. platform/network.tf와 platform/eks.tf는 같은 root이므로 EKS가 private subnet을 직접 참조한다. 다른 root인 api는 platform의 output을 읽는다. 이 경계 덕분에 Kubernetes가 ALB를 생성할 시간을 별도 배포 단계로 표현할 수 있다.

| 문법 | 이 코드에서 읽는 법 |
| --- | --- |
| `resource "aws_vpc" "platform"` | AWS에 만들고 state로 관리할 VPC. 코드 내 주소는 aws_vpc.platform이다. |
| `data "aws_lb" "backend"` | Ingress 컨트롤러가 이미 만든 ALB를 태그로 조회한다. 이 선언을 지워도 ALB 자체를 삭제하지 않는다. |
| `var.vpc_cidr` | variables.tf에 선언한 입력. 기본값은 10.0.0.0/16이고 tfvars로 덮어쓸 수 있다. |
| `local.zones` | 사용 가능한 앞의 두 AZ를 키로, 0과 1을 값으로 만든 맵이다. |
| `for_each = local.zones` | AZ마다 서브넷 하나를 만든다. each.key는 AZ, each.value는 CIDR 계산에 쓸 번호다. |
| `cidrsubnet(var.vpc_cidr, 8, each.value + 10)` | /16을 /24로 세분화하고 사설망에 10번과 11번 네트워크를 할당한다. 기본 설정이면 10.0.10.0/24와 10.0.11.0/24이다. |
| `[for subnet in aws_subnet.private : subnet.id]` | 각 AZ에 만든 private subnet의 ID를 목록으로 모아 노드 그룹에 넘긴다. Terraform이 이 참조를 보고 생성 순서를 결정한다. |
| `count = var.dns == null ? 0 : 1` | 자체 도메인을 입력했을 때만 인증서 구성 하나를 만든다. [0]은 생성된 첫 인스턴스다. |
| `module "frontend_certificate"` | modules/certificate를 호출해 DNS 검증과 인증서 발급을 재사용한다. providers 매핑은 CloudFront 인증서에 us-east-1 공급자를 전달한다. |
| `output "platform"` | 다음 root가 필요로 하는 이름·서브넷·보안 그룹 등을 객체로 묶는다. |
| `jsonencode`, `yamlencode` | Terraform 객체를 IAM 정책 JSON 또는 Helm values YAML로 직렬화한다. |
| `ignore_changes` | 노드 그룹의 최초 desired_size를 설정한 뒤 Autoscaler가 조정한 수치를 다음 apply가 원상복구하지 않게 한다. |

## 의존성을 한 번 따라가기

`aws_subnet.private → aws_eks_node_group.workers`는 노드 그룹의 subnet_ids 참조만으로 연결된다. 그러나 노드 역할에 정책이 연결되어야 노드가 부팅을 마칠 수 있다는 조건은 역할 ARN만으로 드러나지 않는다. 이 경우 depends_on에 정책 연결과 라우팅 테이블 연결을 명시했다.

`data.aws_lb.backend → data.aws_lb_listener.backend → aws_apigatewayv2_integration.backend`도 같은 방식으로 읽는다. 첫 조회가 실패하면 조회 조건인 클러스터 이름·Ingress 네임스페이스·이름과 Argo CD 동기화 상태부터 확인한다.

## plan 읽기 연습

platform에서 admin_cidrs를 설정하고 plan을 보면 새 환경의 리소스에는 `+`가 표시된다. 기존 리소스의 속성을 바꾸면 `~`, 교체가 필요하면 `-/+` 등이 표시된다. `(known after apply)`는 AWS가 생성한 후에야 확정되는 ID나 ARN이다. 계획을 파일로 저장하면 같은 변경을 적용할 수 있다.

```sh
terraform -chdir=terraform/platform plan -out=platform.tfplan
terraform -chdir=terraform/platform show platform.tfplan
```

이 프로젝트처럼 state가 없는 제출본의 plan은 새 인프라 생성을 제안한다. validate는 클라우드 자원을 만들지 않으며 plan은 계정과 API 조회 권한을 요구할 수 있다. apply는 비용이 발생하는 리소스를 실제로 생성한다.
