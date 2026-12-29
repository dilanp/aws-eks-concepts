# AWS Application Load balancer (ALB) for EKS
AWS provides 2 types of load balancers.
1. **Application Load Balancer (ALB):** This operates at the `Layer 7` using HTTP protocol. It maps to Kubernetes `Ingress`.
2. **Network Load Balancer (NLB):** This operates at the `Layer 4` using TCP protocol. It maps to Kubernetes `Service` of `Load Balancer` type.

In this exercise we explore the `Application Load Balancer (ALB)` implementation for our Retail Store application. We will define the load balancer logic in the K8s Ingress and use the `AWS Load Balancer Controller` to manage the AWS Elastic Load Balancer.

If there are no EKS clusters available for you to follow this guide then, you must first deploy one to get started. Please follow the instructions in the `README.md` file at the root directory of this repository to get one deployed onto your AWS account.
## Architecture diagram

<img src="../images/005/aws-alb-eks-architecture.png" alt="AWS Application Load balancer for EKS Architecture" style="width:1000px;"/></br>

## Part 1: Install the AWS Load Balancer Controller on EKS cluster
We will use AWS CLI to get this done.
### Setup environment variables
First of all, Let's get a few environment variables setup for this session. it will make our life easier. Please change the values for `AWS_REGION` and `EKS_CLUSTER_NAME` if your environment is different.
```bash
# Windows (PowerShell)
cd .\005-EKS-AWS-ALB\
$env:AWS_REGION = 'us-east-1'
$env:EKS_CLUSTER_NAME = 'retail-dev-eksdemo1'
$env:AWS_ACCOUNT_ID = $(aws sts get-caller-identity --query Account --output text)

# Linux/MacOS
cd ./005-EKS-AWS-ALB/
export AWS_REGION="us-east-1"
export EKS_CLUSTER_NAME="retail-dev-eksdemo1"
export AWS_ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)
```
Next, confirm whether the environment variables are properly set.
```bash
# Windows (PowerShell)
$env:AWS_REGION
$env:EKS_CLUSTER_NAME
$env:AWS_ACCOUNT_ID

# Linux/MacOS
echo $AWS_REGION
echo $EKS_CLUSTER_NAME
echo $AWS_ACCOUNT_ID
```
Now we can follow the instructions on AWS Official documentation to [Install AWS Load Balancer Controller](https://docs.aws.amazon.com/eks/latest/userguide/lbc-manifest.html).
### Create the Custom IAM policy
This policy allows the Load Balancer Controller to manage AWS resources such as Elastic Load Balancers, Target Groups, and Security Groups. Let's download the official IAM Policy file.
```bash
# Windows (PowerShell)
mkdir policy-files
cd .\policy-files\
Invoke-WebRequest 'https://raw.githubusercontent.com/kubernetes-sigs/aws-load-balancer-controller/main/docs/install/iam_policy.json' `
-OutFile aws-load-balancer-controller-policy.json
cd ..

#Linux/MacOS
mkdir -p policy-files
cd ./policy-files/
curl -o aws-load-balancer-controller-policy.json \
https://raw.githubusercontent.com/kubernetes-sigs/aws-load-balancer-controller/main/docs/install/iam_policy.json
cd ..
```
Create the Custom IAM policy using the downloaded file.
```bash
# Windows (PowerShell)
aws iam create-policy `
  --policy-name AWSLoadBalancerControllerIAMPolicy_${env:EKS_CLUSTER_NAME} `
  --policy-document file://policy-files/aws-load-balancer-controller-policy.json

#Linux/MacOS
aws iam create-policy \
  --policy-name AWSLoadBalancerControllerIAMPolicy_${EKS_CLUSTER_NAME} \
  --policy-document file://policy-files/aws-load-balancer-controller-policy.json
```
### Create the Trust Policy file
This trust policy allows the EKS Pod Identity Agent to assume this role on behalf of the Load Balancer Controller pods. Save it as `005-EKS-AWS-ALB/policy-files/aws-load-balancer-controller-trust-policy.json`.
```json
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Effect": "Allow",
      "Principal": {
        "Service": "pods.eks.amazonaws.com"
      },
      "Action": [
        "sts:AssumeRole",
        "sts:TagSession"
      ]
    }
  ]
}
```
### Create the IAM Role and attach the Custom IAM Policy
First create the IAM Role attaching the Trust Policy.
```bash
# Windows (PowerShell)
aws iam create-role `
  --role-name AmazonEKS_LBC_Role_${env:EKS_CLUSTER_NAME} `
  --assume-role-policy-document file://policy-files/aws-load-balancer-controller-trust-policy.json

#Linux/MacOS
aws iam create-role \
  --role-name AmazonEKS_LBC_Role_${EKS_CLUSTER_NAME} \
  --assume-role-policy-document file://policy-files/aws-load-balancer-controller-trust-policy.json
```
Attach the Load balancer Controller Custom IAM Policy that we created in the previous step to the IAM Role we created in this step.
```bash
# Windows (PowerShell)
aws iam attach-role-policy `
  --role-name AmazonEKS_LBC_Role_${env:EKS_CLUSTER_NAME} `
  --policy-arn arn:aws:iam::${env:AWS_ACCOUNT_ID}:policy/AWSLoadBalancerControllerIAMPolicy_${env:EKS_CLUSTER_NAME}

#Linux/MacOS
aws iam attach-role-policy \
  --role-name AmazonEKS_LBC_Role_${EKS_CLUSTER_NAME} \
  --policy-arn arn:aws:iam::${AWS_ACCOUNT_ID}:policy/AWSLoadBalancerControllerIAMPolicy_${EKS_CLUSTER_NAME}
```
Time to test the attachment.
```bash
# Windows (PowerShell)
aws iam list-attached-role-policies --role-name AmazonEKS_LBC_Role_${env:EKS_CLUSTER_NAME}

#Linux/MacOS
aws iam list-attached-role-policies --role-name AmazonEKS_LBC_Role_${EKS_CLUSTER_NAME}
```
You should see something similar to the following.
```json
{                                                                                                                                         
    "AttachedPolicies": [
        {
            "PolicyName": "AWSLoadBalancerControllerIAMPolicy_retail-dev-eksdemo1",
            "PolicyArn": "arn:aws:iam::847323757944:policy/AWSLoadBalancerControllerIAMPolicy_retail-dev-eksdemo1"
        }
    ]
}
```
Now we can perform the EKS Pod Identity Association for our IAM Role.
### Install EKS Pod Identity Agent Add-on for the cluster
However, the EKS Pod Identity Agent must present on our cluster before we setup the EKS Pod Identity Association for our IAM Role. You can check whether it's installed for your cluster by simply running the following command.
```bash
# Windows (PowerShell)
aws eks list-addons --cluster-name ${env:EKS_CLUSTER_NAME}

# Linux/MacOS
aws eks list-addons --cluster-name ${EKS_CLUSTER_NAME}
```
If it's available you'll see it among the list of addons in the results. If that's the case, you can skip the rest of the steps in this section and jump directly to the [Create EKS Pod Identity Association](#create-eks-pod-identity-association) section.
```json
{                                                                                                                                                    
    "addons": [
        "eks-pod-identity-agent"
    ]
}
```
If the result comes back empty like the following then or, `eks-pod-identity-agent` is missing in the results then, you must enable it first.
```json
{                 
    "addons": []
}
```
In that case, you can run the following command to install it.
```bash
# Windows (PowerShell)
aws eks create-addon --addon-name eks-pod-identity-agent --cluster-name ${env:EKS_CLUSTER_NAME}

#Linux/MacOS
aws eks create-addon --addon-name eks-pod-identity-agent --cluster-name ${EKS_CLUSTER_NAME}
```
If you verify the `aws eks list-addons` command again you should see that it's available now.
```json
{                                                                                                                                                    
    "addons": [
        "eks-pod-identity-agent"
    ]
}
```
This should create a deamonset in the `kube-system` namespace of our cluster where each node getting a pod identity agent pod. Let's verify the deamonsets too.
```bash
kubectl get ds -n kube-system -o wide
```
You should be able to see the `eks-pod-identity-agent` deamonset available on all nodes.
### Create EKS Pod Identity Association
Here, we securely link the `aws-load-balancer-controller` **ServiceAccount** to our IAM Role using EKS Pod Identity. Please note that the **aws-load-balancer-controller** service account has not been created yet. It will only get created when AWS Load Balancer Controller is installed. So, this association will be fulfilled when we install it in the next step.
```bash
# Windows (PowerShell)
aws eks create-pod-identity-association `
  --cluster-name ${env:EKS_CLUSTER_NAME} `
  --namespace kube-system `
  --service-account aws-load-balancer-controller `
  --role-arn arn:aws:iam::${env:AWS_ACCOUNT_ID}:role/AmazonEKS_LBC_Role_${env:EKS_CLUSTER_NAME}

#Linux/MacOS
aws eks create-pod-identity-association \
  --cluster-name ${EKS_CLUSTER_NAME} \
  --namespace kube-system \
  --service-account aws-load-balancer-controller \
  --role-arn arn:aws:iam::${AWS_ACCOUNT_ID}:role/AmazonEKS_LBC_Role_${EKS_CLUSTER_NAME}
```
### Install AWS Load Balancer Controller
We will use the Helm package manager to install the AWS Load Balancer Controller. First add the AWS Github repository to Helm.
```bash
helm repo add eks https://aws.github.io/eks-charts
helm repo update
```
Get the ID of the VPC associated with the EKS clustrer.
```bash
# Windows (PowerShell)
$VPC_ID=$(aws eks describe-cluster `
  --name ${env:EKS_CLUSTER_NAME} `
  --query "cluster.resourcesVpcConfig.vpcId" `
  --output text)

#Linux/MacOS
VPC_ID=$(aws eks describe-cluster \
  --name ${EKS_CLUSTER_NAME} \
  --query "cluster.resourcesVpcConfig.vpcId" \
  --output text)
```
Verify the VPC ID value.
```bash
# Windows (PowerShell)
$VPC_ID

#Linux/MacOS
echo $VPC_ID
```
Next, install the AWS Load Balancer Controller.
```bash
# Windows (PowerShell)
helm install aws-load-balancer-controller eks/aws-load-balancer-controller `
  -n kube-system `
  --set clusterName=${env:EKS_CLUSTER_NAME} `
  --set region=${env:AWS_REGION} `
  --set vpcId=${VPC_ID} `
  --set serviceAccount.create=true `
  --set serviceAccount.name=aws-load-balancer-controller

#Linux/MacOS
helm install aws-load-balancer-controller eks/aws-load-balancer-controller \
  -n kube-system \
  --set clusterName=${EKS_CLUSTER_NAME} \
  --set region=${AWS_REGION} \
  --set vpcId=${VPC_ID} \
  --set serviceAccount.create=true \
  --set serviceAccount.name=aws-load-balancer-controller
```
The above command has a lot to unpack! So, here's the explanation.
- `serviceAccount.create=true` → Creates the ServiceAccount automatically during the installation.
- `serviceAccount.name` → Uses the same ServiceAccount name that we used during the Pod Identity association.
- `clusterName` → Specifies the name of our EKS cluster.
- `vpcId` → Our EKS cluster’s VPC ID that we queried (required when IMDS auto-detection is restricted).
- `region` → Explicitly sets the AWS Region to help the controller locate cluster and network resources when IMDS access is limited. Here, we use the same region of our VPC/ EKS cluster.

List Helm releases.
```bash
helm list -n kube-system
```
Clearly shows the `aws-load-balancer-controller` has been deployed to the `kube-system` namespace.
```
NAME                            NAMESPACE       REVISION        UPDATED                                 STATUS          CHART                               APP VERSION
aws-load-balancer-controller    kube-system     1               2026-12-29 13:30:04.9243266 +0000 UTC   deployed        aws-load-balancer-controller-3.8.0  v3.8.0 
```
Check Helm status of `aws-load-balancer-controller`.
```bash
helm status aws-load-balancer-controller -n kube-system
```
It should mention `STATUS: deployed`.
### Verify the AWS Load Balancer Controller Deployment
List pods.
```bash
# List Pods
kubectl get pods -n kube-system -l app.kubernetes.io/name=aws-load-balancer-controller -o wide
```
There are 2 pods running on 2 different nodes in the cluster.
```
NAME                                            READY   STATUS    RESTARTS   AGE   IP            NODE                          NOMINATED NODE   READINESS GATES
aws-load-balancer-controller-56745fb6b4-5nmmg   1/1     Running   0          15m   10.0.11.176   ip-10-0-11-4.ec2.internal     <none>           <none>
aws-load-balancer-controller-56745fb6b4-cr8t4   1/1     Running   0          15m   10.0.10.49    ip-10-0-10-204.ec2.internal   <none>           <none>
```
Get the deployment name.
```bash
kubectl get deployment -n kube-system
```
Use the deployment name to check the logs of the deployment.
```bash
kubectl logs -n kube-system -l app.kubernetes.io/name=aws-load-balancer-controller
```
You shouldn't see any errors in the logs.

Now we can go ahead and deploy the HTTP Ingress. However, there are important [Concepts you must know for Kubernetes Ingress with EKS](./Background-Concepts.md#concepts-you-must-know-for-kubernetes-ingress-with-eks) before starting the **Part 2**. Please click on the link and read it first.
## Part 2: Deploy Ingress HTTP in Instance Mode and IP Mode
