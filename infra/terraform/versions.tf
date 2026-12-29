terraform {
  required_version = ">= 1.9.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.80"
    }
  }

  # Uncomment and configure via `terraform init -backend-config=backend.hcl`.
  # See backend.hcl.example and docs/operations/aws-deployment.md.
  # backend "s3" {}
}
