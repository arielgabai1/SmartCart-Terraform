variable "project_name" {
  type        = string
  description = "Used as a prefix for resource names"
}

variable "frontend_domain" {
  type        = string
  description = "Public domain for the CloudFront distribution (e.g. arielgabai.com)"
}

variable "api_origin_domain" {
  type        = string
  description = "Internal origin domain for /api/* traffic (e.g. origin.arielgabai.com, managed by External-DNS)"
}

variable "cloudflare_zone_id" {
  type        = string
  description = "Cloudflare zone where ACM validation records and the frontend CNAME are created"
}
