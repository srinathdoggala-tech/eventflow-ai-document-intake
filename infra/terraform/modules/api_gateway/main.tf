variable "name_prefix" {
  description = "Prefix for API Gateway resources."
  type        = string
}

variable "api_function_name" {
  description = "Name of the API Lambda function."
  type        = string
}

variable "api_function_invoke_arn" {
  description = "Invoke ARN of the API Lambda function."
  type        = string
}

variable "access_log_group_arn" {
  description = "CloudWatch log group ARN for structured API Gateway access logs."
  type        = string
}

variable "throttle_burst_limit" {
  description = "API Gateway stage burst throttle limit."
  type        = number
  default     = 100
}

variable "throttle_rate_limit" {
  description = "API Gateway stage steady-state rate limit (req/sec)."
  type        = number
  default     = 50
}

locals {
  # Explicit route allowlist. GET /health/ready is intentionally omitted because it is
  # unauthenticated and probes DynamoDB, S3, and SQS (see SECURITY.md).
  routes = toset([
    "POST /v1/jobs",
    "GET /v1/jobs",
    "GET /v1/jobs/{job_id}",
    "POST /v1/jobs/{job_id}/upload-url",
    "GET /v1/jobs/{job_id}/result",
    "POST /v1/jobs/{job_id}/retry",
    "DELETE /v1/jobs/{job_id}",
    "GET /health/live",
  ])
}

resource "aws_apigatewayv2_api" "http" {
  name          = "${var.name_prefix}-http-api"
  protocol_type = "HTTP"
}

resource "aws_apigatewayv2_integration" "api" {
  api_id                 = aws_apigatewayv2_api.http.id
  integration_type       = "AWS_PROXY"
  integration_uri        = var.api_function_invoke_arn
  payload_format_version = "2.0"
  timeout_milliseconds   = 30000
}

resource "aws_apigatewayv2_route" "this" {
  for_each  = local.routes
  api_id    = aws_apigatewayv2_api.http.id
  route_key = each.value
  target    = "integrations/${aws_apigatewayv2_integration.api.id}"
}

resource "aws_apigatewayv2_stage" "default" {
  api_id      = aws_apigatewayv2_api.http.id
  name        = "$default"
  auto_deploy = true

  default_route_settings {
    throttling_burst_limit = var.throttle_burst_limit
    throttling_rate_limit  = var.throttle_rate_limit
  }

  access_log_settings {
    destination_arn = var.access_log_group_arn
    format = jsonencode({
      requestId               = "$context.requestId"
      ip                      = "$context.identity.sourceIp"
      requestTime             = "$context.requestTime"
      httpMethod              = "$context.httpMethod"
      routeKey                = "$context.routeKey"
      status                  = "$context.status"
      responseLength          = "$context.responseLength"
      integrationStatus       = "$context.integrationStatus"
      integrationLatency      = "$context.integrationLatency"
      integrationErrorMessage = "$context.integrationErrorMessage"
    })
  }
}

resource "aws_lambda_permission" "apigw" {
  statement_id  = "AllowHttpApiInvoke"
  action        = "lambda:InvokeFunction"
  function_name = var.api_function_name
  principal     = "apigateway.amazonaws.com"
  source_arn    = "${aws_apigatewayv2_api.http.execution_arn}/*/*"
}

output "api_id" {
  value = aws_apigatewayv2_api.http.id
}

output "api_endpoint" {
  value = aws_apigatewayv2_api.http.api_endpoint
}

output "stage_name" {
  value = aws_apigatewayv2_stage.default.name
}
