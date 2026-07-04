#!/bin/bash
# 통합된 Helm Chart로 Istio와 테스트 애플리케이션 배포

set -e

echo "🚀 통합된 Helm Chart로 배포 시작..."

# Istio Helm Repository 추가
helm repo add istio https://istio-release.storage.googleapis.com/charts
helm repo update

# AWS EKS에 배포
echo "=== AWS EKS에 배포 중 ==="
kubectl config use-context arn:aws:eks:ap-northeast-2:$(aws sts get-caller-identity --query Account --output text):cluster/eks-multinode

echo "Installing Istio and test app on AWS EKS..."
helm upgrade --install istio-multicluster . \
    --namespace istio-system \
    --create-namespace \
    --values values/values-aws.yaml \
    --wait

echo "✅ AWS EKS 배포 완료"

# GCP GKE에 배포
echo "=== GCP GKE에 배포 중 ==="
kubectl config use-context gke_gcp-k8s-kluster_asia-northeast3_gke-multinode

echo "Installing Istio and test app on GCP GKE..."
helm upgrade --install istio-multicluster . \
    --namespace istio-system \
    --create-namespace \
    --values values/values-gcp.yaml \
    --wait

echo "✅ GCP GKE 배포 완료"

echo "🎉 모든 배포가 완료되었습니다!"
echo
echo "다음 명령어로 상태를 확인하세요:"
echo "kubectl get pods -n istio-system"
echo "kubectl get pods -n test-app"
echo
echo "트래픽 분산 테스트를 위해 Ingress Gateway IP를 확인하세요:"
echo "kubectl get svc -n istio-system istio-ingressgateway"
