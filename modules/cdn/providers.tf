terraform {
  required_providers {
    aws = {
      source                = "hashicorp/aws"
      # alias required because ACM for CloudFront must be provisioned in us-east-1
      configuration_aliases = [aws.us_east_1]
    }
    cloudflare = {
      source = "cloudflare/cloudflare"
    }
  }
}
