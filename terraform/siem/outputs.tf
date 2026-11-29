output "wazuh_instance_id" {
  description = "SSM target: aws ssm start-session --target <id>"
  value       = aws_instance.wazuh.id
}

output "wazuh_private_ip" {
  description = "Falcosidekick syslog target (use <ip>:514)"
  value       = aws_instance.wazuh.private_ip
}

output "wazuh_security_group_id" {
  value = aws_security_group.wazuh.id
}

output "findings_bucket" {
  description = "GuardDuty/CloudTrail export target; Wazuh AWS module reads this bucket"
  value       = aws_s3_bucket.findings.bucket
}

output "findings_queue_url" {
  description = "SQS queue Wazuh's AWS module polls"
  value       = aws_sqs_queue.findings.id
}
