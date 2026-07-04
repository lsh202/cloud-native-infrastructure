terraform {
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }
}

provider "aws" {
  region = "ap-northeast-2"
}

# -----------------------------------------------------

resource "aws_iam_role" "k8s_worker" {
  name = "ec2-k8s-worker-bedrock-role"

  assume_role_policy = jsonencode({
    Version   = "2012-10-17",
    Statement = [
      {
        Action    = "sts:AssumeRole",
        Effect    = "Allow",
        Principal = {
          Service = "ec2.amazonaws.com"
        }
      },
    ]
  })

  tags = {
    Name = "k8s-worker-role"
  }
}

# 2. 위에서 만든 역할에 Bedrock 사용 권한 정책을 연결합니다.
resource "aws_iam_role_policy_attachment" "bedrock_access" {
  role       = aws_iam_role.k8s_worker.name
  # AWS에서 미리 만들어 둔 Bedrock 전체 접근 권한 정책을 사용합니다.
  policy_arn = "arn:aws:iam::aws:policy/AmazonBedrockFullAccess"
}

# 3. 생성된 IAM 역할을 EC2 인스턴스에 연결하기 위한 인스턴스 프로파일을 생성합니다.
resource "aws_iam_instance_profile" "k8s_worker" {
  name = "ec2-k8s-worker-bedrock-profile"
  role = aws_iam_role.k8s_worker.name
}

# 생성된 인스턴스 프로파일의 ARN을 출력합니다.
output "instance_profile_arn" {
  value = aws_iam_instance_profile.k8s_worker.arn
}