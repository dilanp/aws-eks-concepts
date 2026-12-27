# AWS EBS Storage Volumes for EKS workloads
AWS EBS Storage can be used to provide persistant storage volumes for EKS workloads. In this exercise, let's prepare an EKS cluster and use AWS EBS Storage to provide storage volumes for a MySQL StatefulSet using Pod Identity.

The first step is to install the EBS CSI Driver Add-on on our cluster. But, this is not straightforward task because, there are many prerequisites! We first need an AWS IAM role that gives EKS pods permissions to the `AmazonEBSCSIDriverPolicy`. We must also install the `EKS Pod Identity Agent Add-on` for our cluster if it's not installed yet. Then, we create the `Pod Identity Association` between our IAM role and the service account. Then only we could install the EBS CSI Driver Add-on on the cluster.

If there are no EKS clusters available for you to follow this guide then, you must first deploy one to get started. Please follow the instructions in the `README.md` file at the root directory of this repository to get one deployed onto your AWS account.
## Architecture diagram

<img src="../images/003/aws-ebs-storage-volumes-for-eks-architecture.png" alt="AWS EBS Storage Volumes for EKS Architecture" style="width:1000px;"/></br></br>

## Step 1: Install Amazon EBS CSI Driver
We will use AWS CLI to get this done.
### Setup environment variables
First of all, Let's get a few environment variables setup for this session. it will make our life easier. Please change the values for `AWS_REGION` and `EKS_CLUSTER_NAME` if your environment is different.
```bash
# Windows
cd .\003-EKS-AWS-EBS-Storage\
$env:AWS_REGION = 'us-east-1'
$env:EKS_CLUSTER_NAME = 'retail-dev-eksdemo1'
$env:AWS_ACCOUNT_ID = $(aws sts get-caller-identity --query Account --output text)

# Linux/MacOS
cd ./003-EKS-AWS-EBS-Storage/
export AWS_REGION="us-east-1"
export EKS_CLUSTER_NAME="retail-dev-eksdemo1"
export AWS_ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)
```
Next, confirm whether the environment variables are properly set.
```bash
# Windows
$env:AWS_REGION
$env:EKS_CLUSTER_NAME
$env:AWS_ACCOUNT_ID

# Linux/MacOS
echo $AWS_REGION
echo $EKS_CLUSTER_NAME
echo $AWS_ACCOUNT_ID
```
### Create trust policy file
This trust policy allows EKS pods to assume the IAM role we are going to create next.

**003-EKS-AWS-EBS-Storage/policy-files/ebs-csi-driver-trust-policy.json**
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
### Create an IAM Role and attach the policy
Next, we create the IAM role using the policy file.
```bash
# Windows
aws iam create-role `
  --role-name "AmazonEKS_EBS_CSI_DriverRole_${env:EKS_CLUSTER_NAME}" `
  --assume-role-policy-document file://policy-files/ebs-csi-driver-trust-policy.json

# Linux/MacOS
aws iam create-role \
  --role-name AmazonEKS_EBS_CSI_DriverRole_${EKS_CLUSTER_NAME} \
  --assume-role-policy-document file://policy-files/ebs-csi-driver-trust-policy.json
```
Now, let's attach the `AmazonEBSCSIDriverPolicy` policy to the IAM role we just created.
```bash
# Windows
aws iam attach-role-policy `
  --role-name "AmazonEKS_EBS_CSI_DriverRole_${env:EKS_CLUSTER_NAME}" `
  --policy-arn arn:aws:iam::aws:policy/service-role/AmazonEBSCSIDriverPolicy

# Linux/MacOS
aws iam attach-role-policy \
  --role-name AmazonEKS_EBS_CSI_DriverRole_${EKS_CLUSTER_NAME} \
  --policy-arn arn:aws:iam::aws:policy/service-role/AmazonEBSCSIDriverPolicy
```
Verify the attachment.
```bash
# Windows
aws iam list-attached-role-policies `
  --role-name "AmazonEKS_EBS_CSI_DriverRole_${env:EKS_CLUSTER_NAME}"

# Linux/MacOS
aws iam list-attached-role-policies \
  --role-name AmazonEKS_EBS_CSI_DriverRole_${EKS_CLUSTER_NAME}
```
It should come back with:
```json
{                                                                                                                                                    
    "AttachedPolicies": [
        {
            "PolicyName": "AmazonEBSCSIDriverPolicy",
            "PolicyArn": "arn:aws:iam::aws:policy/service-role/AmazonEBSCSIDriverPolicy"
        }
    ]
}
```
You should be able to view the IAM Role trust policy on the AWS Console.

<img src="../images/003/aws-iam-role-trust-relationship.png" alt="IAM Role Trust Relationship" style="width:700px;"/></br></br>

You may view the IAM Role permission too.

<img src="../images/003/aws-iam-role-permission-policy.png" alt="IAM Role Permission Policy" style="width:700px;"/></br></br>

### Install EKS Pod Identity Agent Add-on for the cluster
If the EKS Pod Identity Agent Add-on is already install for your cluster you may skip this part. You can verify whether it's installed for your cluster by simply running the following command.
```bash
# Windows
aws eks list-addons --cluster-name ${env:EKS_CLUSTER_NAME}

# Linux/MacOS
aws eks list-addons --cluster-name ${EKS_CLUSTER_NAME}
```
If the result comes back empty like the following then you must enable it first.
```json
{                 
    "addons": []
}
```
In that case, you can run the following command to install it.
```bash
aws eks create-addon --addon-name eks-pod-identity-agent --cluster-name ${env:EKS_CLUSTER_NAME}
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
### Create Pod Identity Association
Now, the EKS Pod Identity Agent is enabled on our cluster so, we can create the Pod Identity Association between the `ebs-csi-controller-sa` Service Account and the IAM Role that we created earlier. **This must be done prior to the installation of the EBS CSI Driver add-on to enable the EBS CSI Driver obtain credentials through the Pod Identity Agent**.
```bash
# Windows
aws eks create-pod-identity-association `
  --cluster-name ${env:EKS_CLUSTER_NAME} `
  --namespace kube-system `
  --service-account ebs-csi-controller-sa `
  --role-arn "arn:aws:iam::${env:AWS_ACCOUNT_ID}:role/AmazonEKS_EBS_CSI_DriverRole_${env:EKS_CLUSTER_NAME}"

#Linux/MacOS
aws eks create-pod-identity-association \
  --cluster-name ${EKS_CLUSTER_NAME} \
  --namespace kube-system \
  --service-account ebs-csi-controller-sa \
  --role-arn arn:aws:iam::${AWS_ACCOUNT_ID}:role/AmazonEKS_EBS_CSI_DriverRole_${EKS_CLUSTER_NAME}
```
### Install the EBS CSI Driver add-on
Now we are ready to install the EBS CSI Driver add-on in our cluster. But, it's better to make sure it has been enabled before.
```bash
# Windows
aws eks list-addons --cluster-name ${env:EKS_CLUSTER_NAME}

# Linux/MacOS
aws eks list-addons --cluster-name ${EKS_CLUSTER_NAME}
```
You can install the EBS CSI Driver add-on using the following command. This command does the following things:
- Installs the Amazon EBS CSI Driver add-on on your EKS cluster.
- Associates it with the IAM Role you created earlier.
- Deploys the following components automatically:
  - **ebs-csi-controller (Deployment)**
  - **ebs-csi-node (DaemonSet)**
```bash
# Windows
aws eks create-addon `
  --cluster-name ${env:EKS_CLUSTER_NAME} `
  --addon-name aws-ebs-csi-driver `
  --service-account-role-arn "arn:aws:iam::${env:AWS_ACCOUNT_ID}:role/AmazonEKS_EBS_CSI_DriverRole_${env:EKS_CLUSTER_NAME}"

#Linux/MacOS
aws eks create-addon \
  --cluster-name ${EKS_CLUSTER_NAME} \
  --addon-name aws-ebs-csi-driver \
  --service-account-role-arn arn:aws:iam::${AWS_ACCOUNT_ID}:role/AmazonEKS_EBS_CSI_DriverRole_${EKS_CLUSTER_NAME}
```
### Verify the installation
Let's first double check the installed add-ons in our cluster.
```bash
# Windows
aws eks list-addons --cluster-name ${env:EKS_CLUSTER_NAME}

# Linux/MacOS
aws eks list-addons --cluster-name ${EKS_CLUSTER_NAME}
```
We see both `AWS EBS CSI Driver` and `EKS Pod Identity Agent`. So, we are good!
```json
{                                                                                                                                                                          
    "addons": [
        "aws-ebs-csi-driver",
        "eks-pod-identity-agent"
    ]
}
```
We can verify the status of the addon by running the following command.
```bash
# Windows
aws eks describe-addon `
  --cluster-name ${env:EKS_CLUSTER_NAME} `
  --addon-name aws-ebs-csi-driver `
  --query "addon.status" --output text

#Linux/MacOS
aws eks describe-addon \
  --cluster-name ${EKS_CLUSTER_NAME} \
  --addon-name aws-ebs-csi-driver \
  --query "addon.status" --output text
```
You should see `ACTIVE` status as the response.

See the EBS CSI Driver specific pods.
```bash
# Windows
kubectl get pods -n kube-system | Select-String 'ebs-csi'

#Linux/MacOS
kubectl get pods -n kube-system | grep ebs-csi
```
We see 2 controller pods and node pods per each node. You can get further information about them by querying DeamonSets and Deployments in the `kube-system` namespace.
```bash
# Windows
kubectl get ds   -n kube-system | Select-String 'ebs-csi'
kubectl get deploy -n kube-system | Select-String 'ebs-csi'

#Linux/MacOS
kubectl get ds   -n kube-system | grep ebs-csi
kubectl get deploy -n kube-system | grep ebs-csi
```
