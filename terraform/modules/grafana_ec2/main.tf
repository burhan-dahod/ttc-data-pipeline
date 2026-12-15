data "aws_caller_identity" "current" {}

data "aws_ami" "al2023_arm64" {
  most_recent = true
  owners      = ["amazon"]

  filter {
    name   = "name"
    values = ["al2023-ami-2023.*-arm64"]
  }

  filter {
    name   = "virtualization-type"
    values = ["hvm"]
  }
}

resource "aws_iam_role" "grafana_ec2_role" {
  name = "ttc-grafana-ec2-readonly-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "ec2.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })
}



resource "aws_iam_role_policy" "grafana_athena_readonly" {
  name = "ttc-grafana-athena-readonly-policy"
  role = aws_iam_role.grafana_ec2_role.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "AthenaQueryExecution"
        Effect = "Allow"
        Action = [
          "athena:StartQueryExecution",
          "athena:StopQueryExecution",
          "athena:GetQueryExecution",
          "athena:GetQueryResults",
          "athena:GetWorkGroup",
          "athena:ListWorkGroups"
        ]
        Resource = "*"
      },
      {
        Sid    = "GlueCatalogReadOnly"
        Effect = "Allow"
        Action = [
          "glue:GetDatabase",
          "glue:GetDatabases",
          "glue:GetTable",
          "glue:GetTables",
          "glue:GetTableVersion",
          "glue:GetTableVersions",
          "glue:GetPartition",
          "glue:GetPartitions",
          "glue:BatchGetPartition"
        ]
        Resource = [
          "arn:aws:glue:${var.aws_region}:${data.aws_caller_identity.current.account_id}:catalog",
          "arn:aws:glue:${var.aws_region}:${data.aws_caller_identity.current.account_id}:database/${var.glue_gold_database_name}",
          "arn:aws:glue:${var.aws_region}:${data.aws_caller_identity.current.account_id}:table/${var.glue_gold_database_name}/*",
          "arn:aws:glue:${var.aws_region}:${data.aws_caller_identity.current.account_id}:database/${var.glue_silver_database_name}",
          "arn:aws:glue:${var.aws_region}:${data.aws_caller_identity.current.account_id}:table/${var.glue_silver_database_name}/*"
        ]
      },
      {
        Sid    = "S3GoldReadData"
        Effect = "Allow"
        Action = [
          "s3:GetObject",
          "s3:ListBucket",
          "s3:GetBucketLocation"
        ]
        Resource = [
          var.gold_bucket_arn,
          "${var.gold_bucket_arn}/*"
        ]
      },
      {
        Sid    = "S3AthenaStagingWrite"
        Effect = "Allow"
        Action = [
          "s3:GetObject",
          "s3:PutObject",
          "s3:DeleteObject"
        ]
        Resource = [
          "${var.gold_bucket_arn}/athena-staging/*"
        ]
      }
    ]
  })
}

resource "aws_iam_instance_profile" "grafana_ec2_profile" {
  name = "ttc-grafana-ec2-profile"
  role = aws_iam_role.grafana_ec2_role.name
}

resource "aws_security_group" "grafana_sg" {
  name        = "ttc-grafana-ec2-sg"
  description = "Allow HTTP/HTTPS and SSH access to Grafana"

  ingress {
    description = "HTTP for ACME challenge and redirect"
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  ingress {
    description = "HTTPS for Caddy reverse proxy"
    from_port   = 443
    to_port     = 443
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  ingress {
    description = "SSH access"
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = [var.allowed_ssh_cidr]
  }

  egress {
    description = "Allow all outbound traffic"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Project = "TTC-Data-Pipeline"
    Service = "Grafana"
  }
}

resource "aws_instance" "grafana" {
  ami                         = data.aws_ami.al2023_arm64.id
  instance_type               = "t4g.micro"
  iam_instance_profile        = aws_iam_instance_profile.grafana_ec2_profile.name
  vpc_security_group_ids      = [aws_security_group.grafana_sg.id]
  user_data_replace_on_change = false

  lifecycle {
    ignore_changes = [ami]
  }

  user_data = <<-EOF
              #!/bin/bash
              set -euxo pipefail
              dnf update -y
              dnf install -y docker
              systemctl enable --now docker
              docker volume create grafana-storage || true
              docker volume create caddy-data || true

              docker run -d --restart unless-stopped \
                --name grafana \
                --network host \
                -v grafana-storage:/var/lib/grafana \
                -e GF_SERVER_HTTP_ADDR=127.0.0.1 \
                -e GF_SERVER_ROOT_URL="https://ttc-data-dashboard.duckdns.org" \
                -e GF_AUTH_ANONYMOUS_ENABLED=true \
                -e GF_AUTH_ANONYMOUS_ORG_ROLE=Viewer \
                -e GF_AUTH_ANONYMOUS_ORG_NAME="Main Org." \
                -e GF_SECURITY_VIEWERS_CAN_EDIT=false \
                -e GF_PLUGINS_ALLOW_LOADING_UNSIGNED_PLUGINS="grafana-athena-datasource" \
                grafana/grafana

              docker run -d --restart unless-stopped \
                --name caddy \
                --network host \
                -v caddy-data:/data \
                caddy:alpine \
                caddy reverse-proxy --from ttc-data-dashboard.duckdns.org --to 127.0.0.1:3000
              EOF

  tags = {
    Name    = "ttc-grafana-ec2"
    Project = "TTC-Data-Pipeline"
    Service = "Grafana"
  }
}