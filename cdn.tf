# ACM certificate in us-east-1 (CloudFront requirement)
resource "aws_acm_certificate" "cdn" {
  provider          = aws.us_east_1
  domain_name       = var.frontend_domain
  validation_method = "DNS"

  lifecycle {
    create_before_destroy = true
  }
}

# ACM validation CNAME in Cloudflare
resource "cloudflare_dns_record" "acm_validation" {
  for_each = {
    for dvo in aws_acm_certificate.cdn.domain_validation_options : dvo.domain_name => {
      name  = dvo.resource_record_name
      type  = dvo.resource_record_type
      value = dvo.resource_record_value
    }
  }

  zone_id = var.cloudflare_zone_id
  name    = each.value.name
  type    = each.value.type
  content = each.value.value
  ttl     = 60
  proxied = false
}

# Wait for ACM to validate
resource "aws_acm_certificate_validation" "cdn" {
  provider                = aws.us_east_1
  certificate_arn         = aws_acm_certificate.cdn.arn
  validation_record_fqdns = [for record in cloudflare_dns_record.acm_validation : record.name]
}

# CDN module: S3 + CloudFront
module "cdn" {
  source = "./modules/cdn"

  project_name        = var.project_name
  frontend_domain     = var.frontend_domain
  api_origin_domain   = var.api_origin_domain
  acm_certificate_arn = aws_acm_certificate_validation.cdn.certificate_arn
}

# CNAME: smartcart.arielgabai.com -> CloudFront
resource "cloudflare_dns_record" "frontend" {
  zone_id = var.cloudflare_zone_id
  name    = var.frontend_domain
  type    = "CNAME"
  content = module.cdn.cloudfront_domain_name
  ttl     = 1 # auto
  proxied = false
}
