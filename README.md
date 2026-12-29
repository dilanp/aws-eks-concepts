# Explore and learn AWS EKS concepts
In order to follow the EKS excercises in this repository, we need an EKS cluster deployed on AWS. Use the code in `000-Deploy-EKS-Cluster` directory to get one deployed on your AWS account.

## Configure the Terraform setup
Both VPC and EKS configurations must be setup.

### Configure the VPC setup
Verify the **`000-Deploy-EKS-Cluster/vpc/versions.tf`** config to make sure that you're using the latest Terraform version and **hashicorp/aws** provider versions. Also, check the **remote backend** configuration to ensure that correct S3 bucket details are entered.
```
terraform {
  required_version = ">= 1.12.0"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.0"
    }
  }
# Remote Backend
  backend "s3" {
    bucket       = "tfstate-dev-us-east-1-537bj9"
    key          = "dev/vpc.tfstate"
    region       = "us-east-1"
    encrypt      = true
    use_lockfile = true
  }   
}
```

Next, verify the **`000-Deploy-EKS-Cluster/vpc/terraform.tfvars`** parameter values are correctly configured. Specially, the **environment_name**, **aws_region** and **vpc_cidr** values.
```
# Environment & Region 
environment_name = "dev"
aws_region       = "us-east-1"

# CIDR for VPC
vpc_cidr = "10.0.0.0/16"

# Subnet mask (/24 subnets)
subnet_newbits = 8

# Tags 
tags = {
  Terraform   = "true"
  Project     = "retail-store"
  Owner       = "Dilan Perera"
}
```

### Configure the EKS setup
Verify the **`000-Deploy-EKS-Cluster/eks/remote_vpc_state.tf`** config to make sure that you're pointing to the correct VPC Terraform infrastructure state. This must match with your VPC backend configuration that you defined in **`000-Deploy-EKS-Cluster/vpc/versions.tf`** file.
```
# --------------------------------------------------------------------
# Reference the Remote State from VPC Project
# --------------------------------------------------------------------
data "terraform_remote_state" "vpc" {
  backend = "s3"

  config = {
    bucket = "tfstate-dev-us-east-1-537bj9"
    key    = "dev/vpc.tfstate"
    region = var.aws_region
  }
}
```
Next, Verify the **`000-Deploy-EKS-Cluster/eks/versions.tf`** config to make sure that you're using the latest Terraform version and **hashicorp/aws** provider versions. Also, check the **remote backend** configuration to ensure that correct S3 bucket details are entered.
```
terraform {
  # Minimum Terraform CLI version required
  required_version = ">= 1.12.0"

  # Required providers and version constraints
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.0"
    }
  }

  # Remote backend configuration using S3 
  backend "s3" {
    bucket         = "tfstate-dev-us-east-1-537bj9"         
    key            = "dev/eks.tfstate"            
    region         = "us-east-1"                            
    encrypt        = true                                   
    use_lockfile   = true     
  }
}

provider "aws" {
  # AWS region to use for all resources (from variables)
  region = var.aws_region
}
```

Finally, verify the **`000-Deploy-EKS-Cluster/eks/terraform.tfvars`** parameter values are correctly configured. Refer to [EKS Kubernetes version guide](https://docs.aws.amazon.com/eks/latest/userguide/kubernetes-versions.html) to ensure the **cluster_version** value is set to the latest supported Kubernetes version on EKS. The **environment_name** and **aws_region** parameter values should ideally be consistent with your VPC depployment parameters.
```
# AWS Region and Environment
aws_region = "us-east-1"
environment_name = "dev"
business_division = "retail"

# EKS Cluster 
cluster_name = "eksdemo1"
cluster_service_ipv4_cidr = "172.20.0.0/16"
cluster_version = "1.37" # Or supported latest K8s version for EKS: https://docs.aws.amazon.com/eks/latest/userguide/kubernetes-versions.html

# EKS Cluster Access Control
cluster_endpoint_private_access = false
cluster_endpoint_public_access = true
cluster_endpoint_public_access_cidrs = ["0.0.0.0/0"]

# EKS Node Group Configuration
node_instance_types = ["t3.small"] # Replace with desired types
node_capacity_type = "ON_DEMAND"   # or "SPOT"
node_disk_size = 20
node_ami_type = "AL2023_x86_64_STANDARD" # Use Amazon Linux 2023 AMI for EKS nodes
```

## Managing EKS infrastructure
PowerShell and Shell scripts are included in the **`000-Deploy-EKS-Cluster/scripts/`** folder to deploy and destroy the EKS cluster.

## Deploy EKS cluster
### Windows (PowerShell)
```
# Change the directory
cd .\000-Deploy-EKS-Cluster\scripts\

# Change the execution policy for this script
Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass

# Run the script
.\deploy_eks_cluster.ps1
```
### Linux/Mac OS
```
# Change the directory
cd ./000-Deploy-EKS-Cluster/scripts/

# Run the script
deploy_eks_cluster.sh
```

Please note down the **`to_configure_kubectl`** output parameter at the end of the deployment. This must run to enable kubectl command on your EKS cluster via your terminal.

**Example:**
```bash
aws eks --region <cluster-region> update-kubeconfig --name <cluster-name>
```

## Destroy EKS cluster
### Windows (PowerShell)
```
# Change the directory
cd .\000-Deploy-EKS-Cluster\scripts\

# Change the execution policy for this script
Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass

# Run the script
.\destroy_eks_cluster.ps1
```
### Linux/Mac OS
```
# Change the directory
cd ./000-Deploy-EKS-Cluster/scripts/

# Run the script
destroy_eks_cluster.sh
```