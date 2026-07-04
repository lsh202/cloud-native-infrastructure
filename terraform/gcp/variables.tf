variable "project_id" {
  description = "GCP 프로젝트 ID"
  type        = string
}

variable "region" {
  description = "GCP 리전"
  type        = string
  default     = "asia-northeast3"
}

variable "cluster_name" {
  description = "GKE 클러스터 이름"
  type        = string
  default     = "gke-multinode"
}

variable "node_count" {
  description = "GKE 노드 수"
  type        = number
  default     = 1
}