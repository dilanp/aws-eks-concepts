
WRITE-HOST "===========================" -ForegroundColor Green
WRITE-HOST "STEP-1: Destroy EKS Cluster" -ForegroundColor Green
WRITE-HOST "===========================" -ForegroundColor Green
cd ..\eks\
terraform destroy -auto-approve

WRITE-HOST
WRITE-HOST "🧹 Cleaning up local Terraform cache..." -ForegroundColor Green
rm .terraform  -r -fo
rm .terraform.lock.hcl
rm *.plan

WRITE-HOST
WRITE-HOST "===================" -ForegroundColor Green
WRITE-HOST "STEP-2: Destroy VPC" -ForegroundColor Green
WRITE-HOST "===================" -ForegroundColor Green
cd ..\vpc\
terraform destroy -auto-approve

WRITE-HOST
WRITE-HOST "🧹 Cleaning up local Terraform cache..." -ForegroundColor Green
rm .terraform  -r -fo
rm .terraform.lock.hcl
rm *.plan
cd ..\..\

WRITE-HOST
WRITE-HOST "✅ EKS Cluster and VPC destroyed and cleaned up successfully!" -ForegroundColor Green