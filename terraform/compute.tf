data "aws_ami" "al2023" {
  most_recent = true
  owners      = ["amazon"]

  filter {
    name   = "name"
    values = ["al2023-ami-2023.*-x86_64"]
  }
}

resource "aws_iam_role" "ec2_app_role" {
  name = "aws-ecommerce-ec2-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Action = "sts:AssumeRole"
      Effect = "Allow"
      Principal = {
        Service = join(".", ["ec2", "amazonaws", "com"])
      }
    }]
  })
}

resource "aws_iam_role_policy" "ec2_app_policy" {
  name = "aws-ecommerce-ec2-policy"
  role = aws_iam_role.ec2_app_role.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect   = "Allow"
        Action   = ["ssm:GetParameter"]
        Resource = aws_ssm_parameter.db_password.arn
      },
      {
        Effect   = "Allow"
        Action   = ["sqs:SendMessage", "sqs:GetQueueUrl"]
        Resource = aws_sqs_queue.order_queue.arn
      }
    ]
  })
}

resource "aws_iam_instance_profile" "ec2_profile" {
  name = "aws-ecommerce-ec2-profile"
  role = aws_iam_role.ec2_app_role.name
}

resource "aws_instance" "app_server" {
  ami                         = data.aws_ami.al2023.id
  instance_type               = "t3.micro"
  subnet_id                   = aws_subnet.public_az1.id
  associate_public_ip_address = true
  vpc_security_group_ids      = [aws_security_group.app_sg.id]
  iam_instance_profile        = aws_iam_instance_profile.ec2_profile.name

  user_data = base64encode(<<-EOF
#!/bin/bash
dnf update -y
dnf install -y python3-pip
pip3 install fastapi uvicorn boto3 psycopg2-binary

mkdir -p /opt/ecommerce
cat << 'PYEOF' > /opt/ecommerce/app.py
import os, json, boto3, psycopg2
from fastapi import FastAPI, HTTPException
from fastapi.responses import HTMLResponse
from pydantic import BaseModel

app = FastAPI(title="AWS Cloud E-Commerce Store")

REGION = "${var.aws_region}"
DB_HOST = "${aws_db_instance.postgres.address}"
DB_NAME = "ecommercedb"
DB_USER = "dbadmin"
SSM_PARAM = "${aws_ssm_parameter.db_password.name}"
SQS_URL = "${aws_sqs_queue.order_queue.url}"

ssm = boto3.client("ssm", region_name=REGION)
sqs = boto3.client("sqs", region_name=REGION)

def get_db_conn():
    pwd = ssm.get_parameter(Name=SSM_PARAM, WithDecryption=True)["Parameter"]["Value"]
    return psycopg2.connect(host=DB_HOST, database=DB_NAME, user=DB_USER, password=pwd, port=5432)

@app.on_event("startup")
def init_db():
    conn = get_db_conn()
    cur = conn.cursor()
    cur.execute("""
        CREATE TABLE IF NOT EXISTS products (
            id SERIAL PRIMARY KEY,
            name VARCHAR(100),
            price NUMERIC(10,2),
            stock INT
        );
        CREATE TABLE IF NOT EXISTS orders (
            id SERIAL PRIMARY KEY,
            product_name VARCHAR(100),
            customer_email VARCHAR(120),
            amount NUMERIC(10,2),
            created_at TIMESTAMP DEFAULT NOW()
        );
    """)
    cur.execute("SELECT COUNT(*) FROM products;")
    if cur.fetchone()[0] == 0:
        cur.executemany(
            "INSERT INTO products (name, price, stock) VALUES (%s, %s, %s);",
            [
                ("AWS Solutions Architect Pro Laptop", 84999.00, 15),
                ("Cloud Engineer Mechanical Keyboard", 6499.00, 40),
                ("DevOps Ultrawide Monitor 34-inch", 32999.00, 10)
            ]
        )
    conn.commit()
    cur.close()
    conn.close()

class OrderRequest(BaseModel):
    product_id: int
    customer_email: str

@app.get("/api/products")
def list_products():
    conn = get_db_conn()
    cur = conn.cursor()
    cur.execute("SELECT id, name, price, stock FROM products ORDER BY id;")
    rows = [{"id": r[0], "name": r[1], "price": float(r[2]), "stock": r[3]} for r in cur.fetchall()]
    cur.close()
    conn.close()
    return {"products": rows}

@app.post("/api/orders")
def place_order(order: OrderRequest):
    conn = get_db_conn()
    cur = conn.cursor()
    cur.execute("SELECT name, price, stock FROM products WHERE id = %s;", (order.product_id,))
    item = cur.fetchone()
    if not item or item[2] <= 0:
        raise HTTPException(status_code=400, detail="Product out of stock")
    cur.execute("UPDATE products SET stock = stock - 1 WHERE id = %s;", (order.product_id,))
    cur.execute(
        "INSERT INTO orders (product_name, customer_email, amount) VALUES (%s, %s, %s) RETURNING id;",
        (item[0], order.customer_email, item[1])
    )
    order_id = cur.fetchone()[0]
    conn.commit()
    cur.close()
    conn.close()

    msg = {
        "order_id": order_id,
        "product": item[0],
        "amount": float(item[1]),
        "customer_email": order.customer_email
    }
    sqs.send_message(QueueUrl=SQS_URL, MessageBody=json.dumps(msg))
    return {"status": "Order Confirmed", "order_id": order_id, "message": "Receipt queued via SQS!"}

@app.get("/", response_class=HTMLResponse)
def homepage():
    return """
    <!DOCTYPE html>
    <html>
    <head>
      <title>AWS Microservices Store</title>
      <style>
        body { font-family: Arial, sans-serif; max-width: 800px; margin: 40px auto; background: #f4f6f9; color: #222; }
        .card { background: white; padding: 20px; margin: 15px 0; border-radius: 8px; box-shadow: 0 2px 5px rgba(0,0,0,0.1); display: flex; justify-content: space-between; align-items: center; }
        button { background: #ff9900; border: none; padding: 10px 18px; color: white; font-weight: bold; border-radius: 5px; cursor: pointer; }
        button:hover { background: #e68a00; }
        input { padding: 10px; width: 280px; border: 1px solid #ccc; border-radius: 5px; margin-bottom: 20px; }
        #status { padding: 12px; background: #e8f5e9; color: #1b5e20; border-radius: 5px; display: none; margin-bottom: 15px; }
      </style>
    </head>
    <body>
      <h1>AWS Cloud E-Commerce Store (ap-south-1)</h1>
      <p>Powered by EC2 + Private RDS PostgreSQL + SSM Parameter Store + SQS Async Pipeline</p>
      <input type="email" id="email" placeholder="Enter your email for receipt" value="dedeepya@example.com" />
      <div id="status"></div>
      <div id="products">Loading catalog from RDS PostgreSQL...</div>
      <script>
        async function loadProducts() {
          const res = await fetch('/api/products');
          const data = await res.json();
          document.getElementById('products').innerHTML = data.products.map(p => `
            <div class="card">
              <div><strong>$${p.name}</strong><br/>Price: INR $${p.price} | Stock: $${p.stock}</div>
              <button onclick="buy($${p.id})">Buy Now</button>
            </div>
          `).join('');
        }
        async function buy(id) {
          const email = document.getElementById('email').value;
          const res = await fetch('/api/orders', {
            method: 'POST',
            headers: {'Content-Type': 'application/json'},
            body: JSON.stringify({product_id: id, customer_email: email})
          });
          const data = await res.json();
          const st = document.getElementById('status');
          st.style.display = 'block';
          st.innerText = 'Order #' + data.order_id + ' Confirmed! Sent to SQS Queue for background PDF invoice & SNS email.';
          loadProducts();
        }
        loadProducts();
      </script>
    </body>
    </html>
    """
PYEOF

nohup uvicorn app:app --app-dir /opt/ecommerce --host 0.0.0.0 --port 80 > /var/log/ecommerce.log 2>&1 &
EOF
  )

  tags = {
    Name = "aws-ecommerce-app-server"
  }
}

output "website_url" {
  description = "Live URL of your E-Commerce Web Application"
  value       = "http://${aws_instance.app_server.public_ip}"
}
