# 1. Generate a secure 16-character database password automatically
resource "random_password" "db_password" {
  length  = 16
  special = false
}

# 2. Store the password encrypted in SSM Parameter Store (100% Always Free)
resource "aws_ssm_parameter" "db_password" {
  name        = "/ecommerce/dev/db-password"
  description = "Master password for Ecommerce PostgreSQL RDS"
  type        = "SecureString"
  value       = random_password.db_password.result

  tags = {
    Name = "aws-ecommerce-db-password"
  }
}

# 3. Group the two Private Subnets so RDS knows where it is allowed to live
resource "aws_db_subnet_group" "db_subnet_group" {
  name       = "aws-ecommerce-db-subnet-group"
  subnet_ids = [aws_subnet.private_az1.id, aws_subnet.private_az2.id]

  tags = {
    Name = "aws-ecommerce-db-subnet-group"
  }
}

# 4. Free Tier PostgreSQL Database (750 hrs/mo & 20GB gp2 Free Tier eligible)
resource "aws_db_instance" "postgres" {
  identifier             = "aws-ecommerce-db"
  engine                 = "postgres"
  engine_version         = "16"
  instance_class         = "db.t3.micro"
  allocated_storage      = 20
  storage_type           = "gp2"
  db_name                = "ecommercedb"
  username               = "dbadmin"
  password               = random_password.db_password.result
  db_subnet_group_name   = aws_db_subnet_group.db_subnet_group.name
  vpc_security_group_ids = [aws_security_group.db_sg.id]
  multi_az               = false
  publicly_accessible    = false
  skip_final_snapshot    = true

  tags = {
    Name = "aws-ecommerce-postgres"
  }
}
