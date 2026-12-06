# CloudExchange 인프라

CloudExchange는 사용자가 웹에서 AWS, Azure, GCP 리소스를 신청할 수 있는 플랫폼입니다. 플랫폼은 AWS EKS에서 실행됩니다. 사용자가 GCP 클러스터를 신청하는 경우에도 요청을 받는 백엔드는 EKS에 있고, Crossplane이 클러스터를 만드는 곳은 고객의 GCP 프로젝트입니다.

## 웹에서 리소스를 신청하면

사용자가 웹 페이지를 열면 브라우저는 CloudFront를 통해 비공개 S3 버킷에 저장된 화면 파일을 받아옵니다. 화면에서 리소스를 신청하면 브라우저가 API Gateway로 별도의 API 요청을 보냅니다.

이 브랜치에서는 API Gateway가 VPC Link를 통해 내부 ALB로 요청을 전달하도록 구성했습니다. ALB는 Kubernetes Ingress에 정의한 경로에 따라 요청을 백엔드 Pod로 보냅니다. 이후 Crossplane은 고객 계정의 접근 권한과 리소스 정의를 바탕으로 해당 클라우드에 리소스를 생성합니다.

## 코드 읽는 순서

1. [terraform/platform](terraform/platform)에서 플랫폼이 올라갈 환경을 만듭니다. 두 가용 영역에 걸쳐 VPC의 서브넷을 구성하고, 사설 서브넷에 EKS 워커 노드를 배치합니다. 프론트엔드를 제공하는 S3와 CloudFront 설정도 여기에 있습니다.
2. [terraform/bootstrap](terraform/bootstrap)에서 EKS에 Argo CD를 설치하고 처음 읽을 Git 경로를 알려줍니다. Argo CD가 어떤 앱을 배포하는지는 [gitops](gitops)에서, 각 앱의 배포 설정은 [helm](helm)과 [manifests](manifests)에서 볼 수 있습니다.
3. [terraform/api](terraform/api)에서 API Gateway와 내부 ALB를 연결합니다. 이 단계를 마지막에 둔 이유는 Argo CD가 백엔드 Ingress를 적용하고 AWS Load Balancer Controller가 ALB를 만든 뒤에야 Terraform이 그 리스너를 조회할 수 있기 때문입니다.

고객이 신청할 수 있는 리소스 종류와 생성 방식은 [helm/crossplane](helm/crossplane)에 정의했습니다. 고객 계정의 접근 권한을 준비하는 스크립트는 [AWS](aws-customer-setup), [Azure](azure-customer-setup), [GCP](gcp-customer-setup) 폴더에 나누어 두었습니다. [reference/crossplane-earlier](reference/crossplane-earlier)에는 이전 정의를 비교용으로 보관합니다.

이 브랜치는 기존 프로젝트의 코드를 검토하기 쉽도록 정리한 버전입니다. Terraform 구성 검증과 Helm 차트 렌더링을 확인했으며, 이 구성으로 AWS에 다시 배포하는 단계는 검증하지 않았습니다. 직접 실행하려면 AWS 계정, 프론트엔드 빌드 파일, 백엔드 컨테이너 이미지와 고객별 인증 설정이 필요합니다.
