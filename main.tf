provider "aws" {
  region = "us-east-1"
}

//crear el security group para el EC2
resource "aws_security_group" "mi-sg-ec2" {
  name        = "mi-security-group-terraform-ec2-examen-ft"
  description = "Security group para instancias EC2"
  vpc_id      = "vpc-0c2502819cb5330b9"
}

//crear el security group del ELB
resource "aws_security_group" "mi-sg-elb" {
  name        = "mi-security-group-terraform-elb-examen-ft"
  description = "Security group para el elb"
  vpc_id      = "vpc-0c2502819cb5330b9"
}

//reglas entrada para el EC2
resource "aws_vpc_security_group_ingress_rule" "http_ingress_ec2" {
  security_group_id            = aws_security_group.mi-sg-ec2.id
  referenced_security_group_id = aws_security_group.mi-sg-elb.id
  ip_protocol                  = "tcp"
  from_port                    = 80
  to_port                      = 80
}

//reglas de salida para el EC2
resource "aws_vpc_security_group_egress_rule" "internet_egress_ec2" {
  security_group_id = aws_security_group.mi-sg-ec2.id
  ip_protocol       = "-1"
  cidr_ipv4         = "0.0.0.0/0"
}

//reglas de entrada para el ELB
resource "aws_vpc_security_group_ingress_rule" "http_ingress_elb" {
  security_group_id = aws_security_group.mi-sg-elb.id
  ip_protocol       = "tcp"
  from_port         = 80
  to_port           = 80
  cidr_ipv4         = "0.0.0.0/0"
}

//reglas de salida para el ELB
resource "aws_vpc_security_group_egress_rule" "http_egress_elb" {
  security_group_id            = aws_security_group.mi-sg-elb.id
  referenced_security_group_id = aws_security_group.mi-sg-ec2.id
  ip_protocol                  = "tcp"
  from_port                    = 80
  to_port                      = 80
}

//creacion de las instancias
resource "aws_instance" "mi-instancia-ec2" {
  count                  = 3
  ami                    = "ami-00be561c77abfcb70"
  instance_type          = "t3.micro"
  key_name               = "mi-primera-llaves-ft"
  subnet_id              = element(["subnet-0e3a50936e64f042d", "subnet-07c64a640710dec06", "subnet-08cf134f00a2fe20c"], count.index)
  vpc_security_group_ids = [aws_security_group.mi-sg-ec2.id]

  user_data = <<-EOF
#!/bin/bash
dnf update -y
dnf install -y httpd git

git clone https://github.com/edison-89/app-web-cloud.git /tmp/aplicacion
rm -rf /var/www/html/*
cp -r /tmp/aplicacion/. /var/www/html/

sed -i "s/HOSTNAME/$(hostname)/g" /var/www/html/index.html

echo "OK" > /var/www/html/health.html

systemctl enable --now httpd
EOF

  tags = {
    Name = "EC2-${count.index + 1}"
  }
}

//Crear el ALB
resource "aws_lb" "mi-alb" {
  name               = "mi-alb-terraform-ft"
  internal           = false
  load_balancer_type = "application"
  ip_address_type    = "ipv4"
  security_groups    = [aws_security_group.mi-sg-elb.id]
  subnets = [
    "subnet-0e3a50936e64f042d",
    "subnet-07c64a640710dec06",
    "subnet-08cf134f00a2fe20c"
  ]

  tags = {
    Name = "mi-alb-terraform-ft"
  }
}

//crear el Target Group
resource "aws_lb_target_group" "mi-target-group" {
  name                            = "mi-target-group-terraform-ft"
  port                            = 80
  protocol                        = "HTTP"
  protocol_version                = "HTTP1"
  target_type                     = "instance"
  vpc_id                          = "vpc-0c2502819cb5330b9"
  load_balancing_algorithm_type = "round_robin"

  health_check {
    enabled             = true
    protocol            = "HTTP"
    port                = 80
    path                = "/health.html"
    interval            = 30
    timeout             = 5
    healthy_threshold   = 2
    unhealthy_threshold = 2
    matcher             = "200"
  }

  tags = {
    Name = "mi-target-group-terraform-ft"
  }
}

//asociar las instancias EC2 al tg
resource "aws_lb_target_group_attachment" "mi-target-group-attachment" {
  count            = 3
  target_group_arn = aws_lb_target_group.mi-target-group.arn
  target_id        = aws_instance.mi-instancia-ec2[count.index].id
  port             = 80
}

//listener del ALB
resource "aws_lb_listener" "mi-listener" {
  load_balancer_arn = aws_lb.mi-alb.arn
  port              = 80
  protocol          = "HTTP"

  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.mi-target-group.arn
  }
}

output "alb_dns_name" {
  value = aws_lb.mi-alb.dns_name
}

output "ec2_public_ips" {
  value = aws_instance.mi-instancia-ec2[*].public_ip
}