Set-ExecutionPolicy -Scope Process -ExecutionPolicy Unrestricted

WRITE-HOST "==================================" -ForegroundColor Green
WRITE-HOST "STEP-1: Create VPC using Terraform" -ForegroundColor Green
WRITE-HOST "==================================" -ForegroundColor Green
cd ..\vpc\
terraform init
terraform validate
terraform plan -out tfplan.plan
terraform apply -auto-approve tfplan.plan

WRITE-HOST "==========================================" -ForegroundColor Green
WRITE-HOST "STEP-2: Create EKS Cluster using Terraform" -ForegroundColor Green
WRITE-HOST "==========================================" -ForegroundColor Green
cd ..\eks\
terraform init
terraform validate
terraform plan -out tfplan.plan
terraform apply -auto-approve tfplan.plan
cd ..\..\

WRITE-HOST "" -ForegroundColor Green
WRITE-HOST "✅ EKS Cluster and VPC creation completed successfully!" -ForegroundColor Green