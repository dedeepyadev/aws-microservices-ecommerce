# 1. Compute / App Server Security Group (Lives in Public Subnet)
resource "aws_security_group" "app_sg" {
  name        = "aws-ecommerce-app-sg"
  description = "Allow HTTP/API traffic to compute server"
  vpc_id      = aws_vpc.main.id

  # Allow standard web traffic (Port 80)
  ingress {
    description = "HTTP from internet"
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  # Allow API microservice traffic (Port 8000)
  ingress {
    description = "API port from internet"
    from_port   = 8000
    to_port     = 8000
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  # Allow all outbound traffic (needed to reach RDS, SSM, SQS, and download updates)
  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name = "aws-ecommerce-app-sg"
  }
}

# 2. Database Security Group (Lives in Private Subnet - Chained to app_sg)
resource "aws_security_group" "db_sg" {
  name        = "aws-ecommerce-db-sg"
  description = "Allow PostgreSQL traffic ONLY from app_sg"
  vpc_id      = aws_vpc.main.id

  # Only allow PostgreSQL (Port 5432) from the Compute Server Security Group
  ingress {
    description     = "PostgreSQL from App Server only"
    from_port       = 5432
    to_port         = 5432
    protocol        = "tcp"
    security_groups = [aws_security_group.app_sg.id]
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name = "aws-ecommerce-db-sg"
  }
}
