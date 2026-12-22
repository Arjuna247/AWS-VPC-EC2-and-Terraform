output "website_url" {
  description = "Open this in a browser (http, not https)."
  value       = "http://${aws_instance.web.public_ip}"
}

output "instance_id" {
  value = aws_instance.web.id
}

output "public_ip" {
  value = aws_instance.web.public_ip
}

output "availability_zone" {
  value = aws_instance.web.availability_zone
}

output "vpc_id" {
  value = aws_vpc.main.id
}

output "public_subnet_id" {
  value = aws_subnet.public.id
}

output "private_subnet_id" {
  value = aws_subnet.private.id
}

output "ssm_session_command" {
  description = "Shell into the instance without SSH (needs the Session Manager plugin)."
  value       = "aws ssm start-session --target ${aws_instance.web.id} --region ${var.aws_region}"
}
