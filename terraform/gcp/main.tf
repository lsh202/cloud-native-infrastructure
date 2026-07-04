# GCP VPC 생성
resource "google_compute_network" "gcp_vpc" {
  name                    = "multicloud-gcp-vpc"
  auto_create_subnetworks = false
  project                 = var.project_id
}

# GCP 서브넷 생성 (보조 IP 범위 포함)
resource "google_compute_subnetwork" "gcp_subnet" {
  name          = "multicloud-gcp-subnet"
  ip_cidr_range = "10.1.0.0/16"
  region        = var.region
  network       = google_compute_network.gcp_vpc.name
  project       = var.project_id

  # Pod용 보조 IP 범위
  secondary_ip_range {
    range_name    = "pod-range"
    ip_cidr_range = "10.2.0.0/16"
  }

  # Service용 보조 IP 범위
  secondary_ip_range {
    range_name    = "service-range"
    ip_cidr_range = "10.3.0.0/16"
  }

  # VPC Peering을 위한 라우팅
  private_ip_google_access = true
}

# GKE 클러스터
resource "google_container_cluster" "primary" {
  name     = var.cluster_name
  location = var.region
  project  = var.project_id

  # Kubernetes 버전 명시 (GCP에서 지원하는 버전)
  min_master_version = "1.31.12-gke.1014000"
  node_version       = "1.31.12-gke.1014000"

  # VPC 설정
  network    = google_compute_network.gcp_vpc.name
  subnetwork = google_compute_subnetwork.gcp_subnet.name

  initial_node_count = var.node_count
  deletion_protection = false

  node_config {
    machine_type = "e2-medium"
    disk_size_gb = 20
    disk_type    = "pd-standard"

    oauth_scopes = [
      "https://www.googleapis.com/auth/cloud-platform"
    ]
  }

  # 네트워킹 설정
  ip_allocation_policy {
    cluster_secondary_range_name  = "pod-range"
    services_secondary_range_name = "service-range"
  }

  # 보안 설정
  master_auth {
    client_certificate_config {
      issue_client_certificate = false
    }
  }

  # 워크로드 아이덴티티 활성화
  workload_identity_config {
    workload_pool = "${var.project_id}.svc.id.goog"
  }

  # 네트워크 정책 활성화
  network_policy {
    enabled = true
  }

  addons_config {
    network_policy_config {
      disabled = false
    }
  }

  logging_config {
    enable_components = ["SYSTEM_COMPONENTS", "WORKLOADS", "APISERVER"]
  }

  monitoring_config {
    enable_components = ["SYSTEM_COMPONENTS"]
  }

  resource_labels = {
    environment = "prod"
    cluster-type = "gke-cluster"
  }
}