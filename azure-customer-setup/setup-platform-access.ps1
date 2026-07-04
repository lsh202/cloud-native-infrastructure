param(
    [string]$AppClientId = "11111111-1111-1111-1111-111111111111",
    [string]$PlatformTenantId = "22222222-2222-2222-2222-222222222222",
    [string]$ResourceGroupName = "platform-setup-rg",
    [string]$Location = "Korea Central"
)

$ErrorActionPreference = "Stop"

function Test-Prerequisites {
    Write-Host "[단계 0] 사전 요구사항 확인 중..."
    
    if (-not (Get-Module -ListAvailable -Name Az)) {
        Write-Host "✗ Azure PowerShell 모듈이 설치되지 않았습니다. 'Install-Module -Name Az'를 실행해주세요."
        exit 1
    }
    
    try {
        $context = Get-AzContext
        if (-not $context) {
            Write-Host "✗ Azure PowerShell에 로그인이 필요합니다. 'Connect-AzAccount'를 실행해주세요."
            exit 1
        }
    }
    catch {
        Write-Host "✗ Azure PowerShell에 로그인이 필요합니다. 'Connect-AzAccount'를 실행해주세요."
        exit 1
    }
    
    Write-Host "✓ 사전 요구사항 확인 완료"
}

function Get-TenantInfo {
    Write-Host "[단계 1] 테넌트 정보 확인 중..."
    
    $context = Get-AzContext
    $script:CurrentTenantId = $context.Tenant.Id
    $script:CurrentSubscriptionId = $context.Subscription.Id
    $script:CurrentUser = $context.Account.Id
    
    Write-Host "현재 테넌트 ID: $script:CurrentTenantId"
    Write-Host "현재 구독 ID: $script:CurrentSubscriptionId"
    Write-Host "현재 사용자: $script:CurrentUser"
    
    Write-Host "✓ 테넌트 정보 확인 완료"
}

function Invoke-AdminConsent {
    Write-Host "[단계 2] 관리자 동의 수행"
    
    $AdminConsentUrl = "https://login.microsoftonline.com/$script:CurrentTenantId/adminconsent?client_id=$AppClientId"
    
    Write-Host ""
    Write-Host "아래 URL을 클릭하여 관리자 동의를 완료해주세요:"
    Write-Host ""
    Write-Host $AdminConsentUrl
    Write-Host ""
    Write-Host "브라우저에서 다음 작업을 수행해주세요:"
    Write-Host "1. 위 링크를 클릭하거나 복사하여 브라우저에서 열기"
    Write-Host "2. Azure 관리자 계정으로 로그인"
    Write-Host "3. 권한 요청을 검토하고 'Accept' 클릭"
    Write-Host ""
    
    Start-Process $AdminConsentUrl
    
    Read-Host "관리자 동의를 완료했으면 Enter를 눌러 계속하세요"
    
    Write-Host "✓ 관리자 동의 단계 완료"
}

function Get-ServicePrincipalInfo {
    Write-Host "[단계 3] 서비스 주체 정보 확인 중..."
    
    Write-Host "서비스 주체 생성 대기 중..."
    Start-Sleep -Seconds 10
    
    for ($i = 1; $i -le 5; $i++) {
        try {
            $sp = Get-AzADServicePrincipal -ApplicationId $AppClientId -ErrorAction Stop
            $script:ServicePrincipalObjectId = $sp.Id
            Write-Host "서비스 주체 Object ID: $script:ServicePrincipalObjectId"
            Write-Host "✓ 서비스 주체 확인 완료"
            return
        }
        catch {
            Write-Host "⚠ 서비스 주체를 찾을 수 없습니다. ($i/5) 10초 후 재시도..."
            Start-Sleep -Seconds 10
        }
    }
    
    Write-Host "✗ 서비스 주체를 찾을 수 없습니다. 관리자 동의가 올바르게 완료되었는지 확인해주세요."
    exit 1
}

function New-PlatformResourceGroup {
    Write-Host "[단계 4] 리소스 그룹 생성 중..."
    
    $existingRg = Get-AzResourceGroup -Name $ResourceGroupName -ErrorAction SilentlyContinue
    if ($existingRg) {
        Write-Host "⚠ 리소스 그룹 '$ResourceGroupName'이 이미 존재합니다."
    }
    else {
        New-AzResourceGroup -Name $ResourceGroupName -Location $Location
        Write-Host "✓ 리소스 그룹 '$ResourceGroupName' 생성 완료"
    }
}

function Deploy-ARMTemplate {
    Write-Host "[단계 5] ARM 템플릿 배포 중..."
    
    $DeploymentName = "platform-crossplane-setup-$(Get-Date -Format 'yyyyMMdd-HHmmss')"
    
    $TemplateFile = "./azuredeploy.json"
    
    $TemplateParameters = @{
        servicePrincipalObjectId = $script:ServicePrincipalObjectId
        applicationClientId = $AppClientId
    }
    
    Write-Host "ARM 템플릿 배포 시작..."
    Write-Host "배포 이름: $DeploymentName"
    
    try {
        $deployment = New-AzResourceGroupDeployment `
            -ResourceGroupName $ResourceGroupName `
            -Name $DeploymentName `
            -TemplateFile $TemplateFile `
            -TemplateParameterObject $TemplateParameters `
            -Verbose
        
        Write-Host "✓ ARM 템플릿 배포 완료"
        $script:DeploymentName = $DeploymentName
    }
    catch {
        Write-Host "✗ ARM 템플릿 배포 실패: $($_.Exception.Message)"
        exit 1
    }
}

function Test-Deployment {
    Write-Host "[단계 6] 배포 결과 검증 중..."
    
    Write-Host "역할 할당 확인 중..."
    $roleAssignments = Get-AzRoleAssignment -ObjectId $script:ServicePrincipalObjectId -RoleDefinitionName "Contributor"
    
    if ($roleAssignments) {
        Write-Host "✓ Contributor 역할 할당 확인됨"
    }
    else {
        Write-Host "⚠ Contributor 역할 할당을 확인할 수 없습니다"
    }
    
    Write-Host "리소스 공급자 등록 상태 확인 중..."
    $networkProvider = Get-AzResourceProvider -ProviderNamespace "Microsoft.Network"
    $containerProvider = Get-AzResourceProvider -ProviderNamespace "Microsoft.ContainerService"
    
    Write-Host "Microsoft.Network: $($networkProvider.RegistrationState)"
    Write-Host "Microsoft.ContainerService: $($containerProvider.RegistrationState)"
    
    if ($networkProvider.RegistrationState -eq "Registered" -and $containerProvider.RegistrationState -eq "Registered") {
        Write-Host "✓ 모든 리소스 공급자가 등록됨"
    }
    else {
        Write-Host "⚠ 일부 리소스 공급자가 아직 등록 중일 수 있습니다"
    }
}

function New-Summary {
    Write-Host "[단계 7] 설정 요약 생성 중..."
    
    Write-Host ""
    Write-Host "=================================="
    Write-Host "  플랫폼 설정 완료 요약"
    Write-Host "=================================="
    Write-Host "구독 ID: $script:CurrentSubscriptionId"
    Write-Host "테넌트 ID: $script:CurrentTenantId"
    Write-Host "애플리케이션 Client ID: $AppClientId"
    Write-Host "서비스 주체 Object ID: $script:ServicePrincipalObjectId"
    Write-Host "배포 이름: $script:DeploymentName"
    Write-Host "리소스 그룹: $ResourceGroupName"
    Write-Host ""
    Write-Host "할당된 권한:"
    Write-Host "- Contributor 역할 (구독 범위)"
    Write-Host ""
    Write-Host "등록된 리소스 공급자:"
    Write-Host "- Microsoft.Network"
    Write-Host "- Microsoft.ContainerService"
    Write-Host "=================================="
    Write-Host ""
    
    Write-Host "✓ 플랫폼 팀 Crossplane 설정이 완료되었습니다!"
    Write-Host "이제 플랫폼 팀이 귀하의 구독에서 리소스를 관리할 수 있습니다."
}

function Main {
    Write-Output "=================================="
    Write-Output "  Platform Team Crossplane Setup"
    Write-Output "=================================="
    Write-Output ""
    
    Test-Prerequisites
    Get-TenantInfo
    Invoke-AdminConsent
    Get-ServicePrincipalInfo
    New-PlatformResourceGroup
    Deploy-ARMTemplate
    Test-Deployment
    New-Summary
}

Main
