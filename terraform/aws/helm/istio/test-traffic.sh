#!/bin/bash
# 트래픽 분산 테스트

echo "🧪 트래픽 분산 테스트 시작..."

# AWS EKS Ingress Gateway IP 확인
kubectl config use-context arn:aws:eks:ap-northeast-2:$(aws sts get-caller-identity --query Account --output text):cluster/eks-multinode

echo "=== Ingress Gateway 상태 ==="
kubectl get svc -n istio-system istio-ingressgateway

# IP 추출
INGRESS_IP=$(kubectl get svc -n istio-system istio-ingressgateway -o jsonpath='{.status.loadBalancer.ingress[0].ip}' 2>/dev/null)
if [ -z "$INGRESS_IP" ]; then
    echo "❌ Ingress Gateway IP를 찾을 수 없습니다. LoadBalancer가 준비될 때까지 기다려주세요."
    exit 1
fi

echo "✅ Ingress Gateway IP: $INGRESS_IP"
echo

# 트래픽 분산 테스트
echo "=== 트래픽 분산 테스트 (10회 요청) ==="
aws_count=0
gcp_count=0

for i in {1..10}; do
    echo -n "요청 $i: "
    response=$(curl -s "http://$INGRESS_IP/")
    
    if [[ $response == *"AWS EKS"* ]]; then
        echo "🟢 AWS EKS"
        ((aws_count++))
    elif [[ $response == *"GCP GKE"* ]]; then
        echo "🔵 GCP GKE"
        ((gcp_count++))
    else
        echo "❓ UNKNOWN"
    fi
    
    sleep 0.5
done

echo
echo "=== 결과 ==="
echo "총 요청: 10"
echo "AWS EKS: $aws_count (${aws_count}0%)"
echo "GCP GKE: $gcp_count (${gcp_count}0%)"
echo
echo "🎯 트래픽이 50:50으로 분산되는지 확인하세요!"



