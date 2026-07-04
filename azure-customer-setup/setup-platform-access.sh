#!/bin/bash

set -e

APP_CLIENT_ID="11111111-1111-1111-1111-111111111111"
PLATFORM_TENANT_ID="22222222-2222-2222-2222-222222222222"
RESOURCE_GROUP_NAME="platform-setup-rg"
DEPLOYMENT_NAME="platform-crossplane-setup-$(date +%Y%m%d-%H%M%S)"

check_prerequisites() {
    echo "[단계 0] 사전 요구사항 확인 중..."
    
    if ! command -v az &> /dev/null; then
        echo "✗ Azure CLI가 설치되지 않았습니다. https://docs.microsoft.com/cli/azure/install-azure-cli 에서 설치해주세요."
        exit 1
    fi
    
    if ! az account show &> /dev/null; then
        echo "✗ Azure CLI에 로그인이 필요합니다. 'az login'을 실행해주세요."
        exit 1
    fi
    
    echo "✓ 사전 요구사항 확인 완료"
}

get_tenant_info() {
    echo "[단계 1] 테넌트 정보 확인 중..."
    
    CURRENT_TENANT_ID=$(az account show --query tenantId -o tsv)
    CURRENT_SUBSCRIPTION_ID=$(az account show --query id -o tsv)
    CURRENT_USER=$(az account show --query user.name -o tsv)
    
    echo "현재 테넌트 ID: $CURRENT_TENANT_ID"
    echo "현재 구독 ID: $CURRENT_SUBSCRIPTION_ID"
    echo "현재 사용자: $CURRENT_USER"
    
    echo "✓ 테넌트 정보 확인 완료"
}

admin_consent() {
    echo "[단계 2] 관리자 동의 수행"
    
    ADMIN_CONSENT_URL="https://login.microsoftonline.com/$CURRENT_TENANT_ID/adminconsent?client_id=$APP_CLIENT_ID"
    
    echo "아래 URL을 클릭하여 관리자 동의를 완료해주세요:"
    echo ""
    echo "$ADMIN_CONSENT_URL"
    echo ""
    echo "브라우저에서 다음 작업을 수행해주세요:"
    echo "1. 위 링크를 클릭하거나 복사하여 브라우저에서 열기"
    echo "2. Azure 관리자 계정으로 로그인"
    echo "3. 권한 요청을 검토하고 'Accept' 클릭"
    echo ""
    
    if command -v open &> /dev/null; then
        open "$ADMIN_CONSENT_URL"
    elif command -v xdg-open &> /dev/null; then
        xdg-open "$ADMIN_CONSENT_URL"
    fi
    
    read -p "관리자 동의를 완료했으면 Enter를 눌러 계속하세요..."
    
    echo "✓ 관리자 동의 단계 완료"
}

get_service_principal() {
    echo "[단계 3] 서비스 주체 정보 확인 중..."
    
    echo "서비스 주체 생성 대기 중..."
    sleep 10
    
    for i in {1..5}; do
        if SP_OBJECT_ID=$(az ad sp show --id "$APP_CLIENT_ID" --query id -o tsv 2>/dev/null); then
            echo "서비스 주체 Object ID: $SP_OBJECT_ID"
            echo "✓ 서비스 주체 확인 완료"
            return 0
        else
            echo "⚠ 서비스 주체를 찾을 수 없습니다. ($i/5) 10초 후 재시도..."
            sleep 10
        fi
    done
    
    echo "✗ 서비스 주체를 찾을 수 없습니다. 관리자 동의가 올바르게 완료되었는지 확인해주세요."
    exit 1
}

create_resource_group() {
    echo "[단계 4] 리소스 그룹 생성 중..."
    
    LOCATION="koreacentral"
    
    if az group show --name "$RESOURCE_GROUP_NAME" &> /dev/null; then
        echo "⚠ 리소스 그룹 '$RESOURCE_GROUP_NAME'이 이미 존재합니다."
    else
        az group create --name "$RESOURCE_GROUP_NAME" --location "$LOCATION"
        echo "✓ 리소스 그룹 '$RESOURCE_GROUP_NAME' 생성 완료"
    fi
}

deploy_arm_template() {
    echo "[단계 5] ARM 템플릿 배포 중..."
    
    TEMP_PARAMS_FILE=$(mktemp)
    cat > "$TEMP_PARAMS_FILE" << EOF
{
  "\$schema": "https://schema.management.azure.com/schemas/2019-04-01/deploymentParameters.json#",
  "contentVersion": "1.0.0.0",
  "parameters": {
    "servicePrincipalObjectId": {
      "value": "$SP_OBJECT_ID"
    },
    "applicationClientId": {
      "value": "$APP_CLIENT_ID"
    },
    "resourceGroupName": {
      "value": "$RESOURCE_GROUP_NAME"
    },
    "location": {
      "value": "koreacentral"
    }
  }
}
EOF

    TEMPLATE_FILE="./azuredeploy.json"
    echo "ARM 템플릿 배포 시작..."
    echo "배포 이름: $DEPLOYMENT_NAME"
    
    if az deployment sub create \
        --location "koreacentral" \
        --name "$DEPLOYMENT_NAME" \
        --template-file "$TEMPLATE_FILE" \
        --parameters "@$TEMP_PARAMS_FILE" \
        --output table; then
        
        echo "✓ ARM 템플릿 배포 완료"
    else
        echo "✗ ARM 템플릿 배포 실패"
        rm -f "$TEMP_PARAMS_FILE"
        exit 1
    fi
    
    rm -f "$TEMP_PARAMS_FILE"
}

verify_deployment() {
    echo "[단계 6] 배포 결과 검증 중..."
    
    echo "역할 할당 확인 중..."
    if az role assignment list \
        --assignee "$SP_OBJECT_ID" \
        --role "Contributor" \
        --scope "/subscriptions/$CURRENT_SUBSCRIPTION_ID" \
        --query "[].{Role:roleDefinitionName, Scope:scope}" \
        --output table | grep -q "Contributor"; then
        echo "✓ Contributor 역할 할당 확인됨"
    else
        echo "⚠ Contributor 역할 할당을 확인할 수 없습니다"
    fi
    
    echo "리소스 공급자 등록 상태 확인 중..."
    NETWORK_STATUS=$(az provider show --namespace Microsoft.Network --query registrationState -o tsv)
    CONTAINER_STATUS=$(az provider show --namespace Microsoft.ContainerService --query registrationState -o tsv)
    
    echo "Microsoft.Network: $NETWORK_STATUS"
    echo "Microsoft.ContainerService: $CONTAINER_STATUS"
    
    if [[ "$NETWORK_STATUS" == "Registered" && "$CONTAINER_STATUS" == "Registered" ]]; then
        echo "✓ 모든 리소스 공급자가 등록됨"
    else
        echo "⚠ 일부 리소스 공급자가 아직 등록 중일 수 있습니다"
    fi
}

generate_summary() {
    echo "[단계 7] 설정 요약 생성 중..."
    
    echo ""
    echo "=================================="
    echo "  플랫폼 설정 완료 요약"
    echo "=================================="
    echo "구독 ID: $CURRENT_SUBSCRIPTION_ID"
    echo "테넌트 ID: $CURRENT_TENANT_ID"
    echo "애플리케이션 Client ID: $APP_CLIENT_ID"
    echo "서비스 주체 Object ID: $SP_OBJECT_ID"
    echo "배포 이름: $DEPLOYMENT_NAME"
    echo "리소스 그룹: $RESOURCE_GROUP_NAME"
    echo ""
    echo "할당된 권한:"
    echo "- Contributor 역할 (구독 범위)"
    echo ""
    echo "등록된 리소스 공급자:"
    echo "- Microsoft.Network"
    echo "- Microsoft.ContainerService"
    echo "=================================="
    echo ""
    
    echo "✓ 플랫폼 팀 Crossplane 설정이 완료되었습니다!"
    echo "이제 플랫폼 팀이 귀하의 구독에서 리소스를 관리할 수 있습니다."
}

main() {
    echo "=================================="
    echo "  Platform Team Crossplane Setup"
    echo "=================================="
    echo ""
    
    check_prerequisites
    get_tenant_info
    admin_consent
    get_service_principal
    deploy_arm_template
    verify_deployment
    generate_summary
}

main "$@"
