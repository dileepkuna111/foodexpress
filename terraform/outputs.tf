output "public_ip" { value = aws_instance.lab.public_ip }
output "instance_id" { value = aws_instance.lab.id }
output "ssh_command" { value = "ssh -i YOUR_KEY.pem ubuntu@${aws_instance.lab.public_ip}" }
