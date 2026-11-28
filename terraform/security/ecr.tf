resource "aws_ecr_repository" "service" {
    for_each = toset(var.service_names)
    name = "retail-store-sample-${each.key}"
    image_tag_mutability = "IMMUTABLE"
    image_scanning_configuration {
      scan_on_push = true
    }
    encryption_configuration {
      encryption_type = "AES256"
    }
    force_delete = true
    tags = {
      Project = "devsecops-lab"
      Service = each.key
    }
}
resource "aws_ecr_lifecycle_policy" "service" {
    for_each = aws_ecr_repository.service
    repository = each.value.name
    policy = jsonencode({
    rules = [{
      rulePriority = 1
      description  = "Expire untagged images after 14 days"
      selection    = { tagStatus = "untagged", countType = "sinceImagePushed", countUnit = "days", countNumber = 14 }
      action       = { type = "expire" }
    }]
    })
}
output "ecr_repository_urls" {
    description = "Map of service -> ECR repo URL (feed these to CI)"
    value       = { for k, r in aws_ecr_repository.service : k => r.repository_url }
}
