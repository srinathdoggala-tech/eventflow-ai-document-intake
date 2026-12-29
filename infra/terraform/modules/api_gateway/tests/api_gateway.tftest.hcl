mock_provider "aws" {}

variables {
  name_prefix             = "eventflow-ai-test"
  api_function_name       = "eventflow-ai-test-api"
  api_function_invoke_arn = "arn:aws:apigateway:ap-southeast-2:lambda:path/2015-03-31/functions/arn:aws:lambda:ap-southeast-2:123456789012:function:eventflow-ai-test-api/invocations"
  access_log_group_arn    = "arn:aws:logs:ap-southeast-2:123456789012:log-group:/aws/apigateway/eventflow-ai-test"
}

run "explicit_routes_exclude_readiness" {
  command = plan

  assert {
    condition     = !contains(keys(aws_apigatewayv2_route.this), "GET /health/ready")
    error_message = "Unauthenticated GET /health/ready must not be exposed publicly."
  }

  assert {
    condition     = contains(keys(aws_apigatewayv2_route.this), "POST /v1/jobs")
    error_message = "POST /v1/jobs route must exist."
  }

  assert {
    condition     = contains(keys(aws_apigatewayv2_route.this), "GET /health/live")
    error_message = "GET /health/live route must exist."
  }
}
