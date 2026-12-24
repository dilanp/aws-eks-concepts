#!/bin/bash
set -e

echo "==============================="
echo "STEP-1: Create VPC using Terraform"
echo "==============================="
cd ../vpc/
terraform init
terraform validate
terraform plan -out tfplan.plan
terraform apply -auto-approve tfplan.plan

echo
echo "==============================="
echo "STEP-2: Create EKS Cluster using Terraform"
echo "==============================="
cd ../02_EKS_terraform-manifests
terraform init
terraform validate
terraform plan -out tfplan.plan
terraform apply -auto-approve tfplan.plan
cd ../../

echo
echo "✅ EKS Cluster and VPC creation completed successfully!"