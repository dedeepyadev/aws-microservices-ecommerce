# 1. Unique suffix for globally unique S3 bucket name
resource "random_id" "bucket_suffix" {
  byte_length = 4
}

# 2. Dead-Letter Queue (Catches failed order messages after 3 retries)
resource "aws_sqs_queue" "order_dlq" {
  name                      = "aws-ecommerce-order-dlq"
  message_retention_seconds = 1209600 # 14 days

  tags = {
    Name = "aws-ecommerce-order-dlq"
  }
}

# 3. Main Order Queue (Receives checkout events from Order API)
resource "aws_sqs_queue" "order_queue" {
  name                       = "aws-ecommerce-order-queue"
  visibility_timeout_seconds = 60
  message_retention_seconds  = 345600 # 4 days

  redrive_policy = jsonencode({
    deadLetterTargetArn = aws_sqs_queue.order_dlq.arn
    maxReceiveCount     = 3
  })

  tags = {
    Name = "aws-ecommerce-order-queue"
  }
}

# 4. Private S3 Bucket to store generated Order Invoices
resource "aws_s3_bucket" "invoices" {
  bucket        = "aws-ecommerce-invoices-${random_id.bucket_suffix.hex}"
  force_destroy = true

  tags = {
    Name = "aws-ecommerce-invoices"
  }
}

resource "aws_s3_bucket_public_access_block" "invoices_block" {
  bucket                  = aws_s3_bucket.invoices.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

# 5. SNS Topic for Order Confirmation Emails
resource "aws_sns_topic" "order_notifications" {
  name = "aws-ecommerce-order-notifications"

  tags = {
    Name = "aws-ecommerce-order-notifications"
  }
}
