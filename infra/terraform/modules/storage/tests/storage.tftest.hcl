mock_provider "aws" {
  mock_data "aws_iam_policy_document" {
    defaults = {
      json = "{\"Version\":\"2012-10-17\",\"Statement\":[]}"
    }
  }
}

variables {
  documents_bucket_name = "eventflow-ai-test-documents"
  results_bucket_name   = "eventflow-ai-test-results"
}

run "buckets_are_private_versioned_and_encrypted" {
  command = plan

  assert {
    condition = alltrue([
      for p in aws_s3_bucket_public_access_block.this :
      p.block_public_acls && p.block_public_policy && p.ignore_public_acls && p.restrict_public_buckets
    ])
    error_message = "All S3 buckets must block public access."
  }

  assert {
    condition = alltrue([
      for v in aws_s3_bucket_versioning.this :
      v.versioning_configuration[0].status == "Enabled"
    ])
    error_message = "Both S3 buckets must enable versioning."
  }

  assert {
    condition = alltrue([
      for c in aws_s3_bucket_ownership_controls.this :
      c.rule[0].object_ownership == "BucketOwnerEnforced"
    ])
    error_message = "Both S3 buckets must enforce BucketOwnerEnforced."
  }

  assert {
    condition = alltrue([
      for e in aws_s3_bucket_server_side_encryption_configuration.this :
      length(e.rule) > 0
    ])
    error_message = "Both S3 buckets must enable server-side encryption."
  }
}
