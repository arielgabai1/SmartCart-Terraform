output "karpenter_role_arn" {
  value = aws_iam_role.karpenter_controller.arn
}

output "karpenter_queue_name" {
  value = aws_sqs_queue.karpenter.name
}
