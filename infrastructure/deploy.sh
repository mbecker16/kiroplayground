#!/bin/bash
# Deploy static website to AWS S3 + CloudFront
# Prerequisites: AWS CLI configured with appropriate credentials
#
# Usage:
#   ./infrastructure/deploy.sh                  # Deploy files only
#   ./infrastructure/deploy.sh --setup          # Create infrastructure + deploy files
#   ./infrastructure/deploy.sh --invalidate     # Deploy files + invalidate CloudFront cache

set -euo pipefail

STACK_NAME="personal-website"
REGION="us-east-1"
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PROJECT_DIR="$(dirname "$SCRIPT_DIR")"

# Colors for output
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

echo -e "${GREEN}Personal Website Deployment${NC}"
echo "================================"

# Create/update CloudFormation stack if --setup flag is passed
if [[ "${1:-}" == "--setup" ]]; then
  echo -e "${YELLOW}Creating/updating infrastructure...${NC}"
  aws cloudformation deploy \
    --template-file "$SCRIPT_DIR/cloudformation.yml" \
    --stack-name "$STACK_NAME" \
    --region "$REGION" \
    --no-fail-on-empty-changeset
  echo -e "${GREEN}Infrastructure ready!${NC}"
fi

# Get the bucket name from CloudFormation outputs
BUCKET_NAME=$(aws cloudformation describe-stacks \
  --stack-name "$STACK_NAME" \
  --region "$REGION" \
  --query "Stacks[0].Outputs[?OutputKey=='BucketName'].OutputValue" \
  --output text)

if [[ -z "$BUCKET_NAME" || "$BUCKET_NAME" == "None" ]]; then
  echo "Error: Could not find S3 bucket. Run with --setup first."
  exit 1
fi

echo "Deploying to bucket: $BUCKET_NAME"

# Sync website files to S3
aws s3 sync "$PROJECT_DIR" "s3://$BUCKET_NAME" \
  --exclude "infrastructure/*" \
  --exclude ".git/*" \
  --exclude ".gitignore" \
  --exclude "*.md" \
  --delete

echo -e "${GREEN}Files uploaded successfully!${NC}"

# Invalidate CloudFront cache if --invalidate flag is passed
if [[ "${1:-}" == "--invalidate" ]]; then
  DISTRIBUTION_ID=$(aws cloudformation describe-stacks \
    --stack-name "$STACK_NAME" \
    --region "$REGION" \
    --query "Stacks[0].Outputs[?OutputKey=='DistributionId'].OutputValue" \
    --output text)

  echo -e "${YELLOW}Invalidating CloudFront cache...${NC}"
  aws cloudfront create-invalidation \
    --distribution-id "$DISTRIBUTION_ID" \
    --paths "/*" > /dev/null

  echo -e "${GREEN}Cache invalidation started.${NC}"
fi

# Print the website URL
WEBSITE_URL=$(aws cloudformation describe-stacks \
  --stack-name "$STACK_NAME" \
  --region "$REGION" \
  --query "Stacks[0].Outputs[?OutputKey=='WebsiteURL'].OutputValue" \
  --output text)

echo ""
echo -e "${GREEN}Website live at: $WEBSITE_URL${NC}"
