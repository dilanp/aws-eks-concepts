# AWS Secrets Manager for EKS workloads
In this exercise, let's prepare an EKS cluster to securely fetch secrets from AWS Secrets Manager using Pod Identity.

First, we’ll install 
1. The **Secrets Store CSI Driver** and 
2. The **AWS Secrets Manager and Configuration Provider (ASCP)** 

on our EKS cluster. This setup enables Kubernetes Pods to securely retrieve secrets from AWS Secrets Manager and AWS Systems Manager Parameter Store, using EKS Pod Identity for authentication without storing any credentials inside the cluster.

Secondly, we will enable **EKS Pod Identity Agent** on our cluster. After that we will go ahead and create the IAM Role, Policy and EKS Pod Identity Association. A similar setup that we already performed in the `001-Pod-Identity-Agent` exercise.

Thirdly, we will integrate **AWS Secrets Manager** with Catalog Microservice using **EKS Pod Identity**. In this step, we’ll securely connect AWS Secrets Manager with our Kubernetes workload pods to provide MySQL credentials without ever storing them as K8s Secrets.

Finally, we will test the Catalog microservice using the secrets fetched from AWS Secrets Manager.

This is the production-grade, zero-trust setup. Credentials live only in AWS, and are fetched dynamically into the container via the AWS Secrets and Configuration Provider (ASCP).

If there are no EKS clusters available for you to follow this guide then, you must first deploy one to get started. Please follow the instructions in the `README.md` file at the root directory of this repository to get one deployed onto your AWS account.
## Architecture diagram

<img src="../images/002/aws-secrets-manager-for-eks-architecture.png" alt="AWS Secrets Manager for EKS workloads Architecture" style="width:900px;"/></br>

## Prerequisites
Before starting we must ensure the following prerequisites are met.
- ✅ EKS Cluster version 1.24 or later (required for Pod Identity).
- ✅ You are using EC2 node groups (Fargate not supported).
- ✅ Helm v3+ and kubectl are installed locally.
- ✅ You are connected to the cluster using kubectl.

Verify that you're connected to the cluster first by running the following command.
```bash
kubectl get nodes
```
### Install Helm CLI
If you don't have Helm package manager installed locally then please follow instructions on the [Official Helm Website](https://helm.sh/docs/intro/install/) and get it installed on your local computer.
```bash
# Windows (PowerShell)
choco install kubernetes-helm

# MacOS
brew install helm
```
Check whether Helm CLI is available.
```bash
helm version
```
You can search for popular Helm charts at `Official Helm Artifact Hub` at: https://artifacthub.io/packages/search.
## Step 1: Install Kubernetes Secrets Store CSI driver and AWS Secrets Manager and Config Provider (ASCP)
### Add Helm repositories
The project and documentation related to `Kubernetes Secrets Store CSI Driver` is available at: https://secrets-store-csi-driver.sigs.k8s.io/. Following the `AWS Provider` will take you to the GitHub project repository where Secret Store CSI provider for AWS is maintained: https://github.com/aws/secrets-store-csi-driver-provider-aws. The documentation there gives away the installation details.

Let's first add the Helm repositories.
```bash
# Kubernetes Secrets Store CSI driver
helm repo add secrets-store-csi-driver https://kubernetes-sigs.github.io/secrets-store-csi-driver/charts
# AWS Secrets Manager and Config Provider (ASCP)
helm repo add aws-secrets-manager https://aws.github.io/secrets-store-csi-driver-provider-aws
```
Let's verify the presence of the 2 Helm repos added.
```bash
helm repo list
```
It should confirm the 2 repos being added.
```
NAME                            URL                                                              
secrets-store-csi-driver        https://kubernetes-sigs.github.io/secrets-store-csi-driver/charts
aws-secrets-manager             https://aws.github.io/secrets-store-csi-driver-provider-aws 
```
### Install the Secrets Store CSI Driver
Let's start with this core driver first that enables Kubernetes to mount external secrets.

**Important Note:** The `--set tokenRequests[0].audience="pods.eks.amazonaws.com"` flag is required when installing the CSI driver separately (as we do here). It tells the CSI driver to request service account tokens with the EKS Pod Identity audience so pods can authenticate to AWS. Without this flag, pods using Pod Identity will fail with the error serviceAccount.tokens not provided. We only configure the pods.eks.amazonaws.com audience because we use EKS Pod Identity but **NOT IRSA**.
```bash
# Windows (PowerShell)
helm install csi-secrets-store `
  secrets-store-csi-driver/secrets-store-csi-driver `
  -n kube-system `
  --set tokenRequests[0].audience="pods.eks.amazonaws.com"

# Linux/MacOS
helm install csi-secrets-store \
  secrets-store-csi-driver/secrets-store-csi-driver \
  -n kube-system \
  --set tokenRequests[0].audience="pods.eks.amazonaws.com"
```
You should get a confirmation that the Secrets Store CSI Driver is getting deployed to your cluster. You can verify the installation by running one of the following commands.
```bash
# List all Helm releases across namespaces:
helm list --all-namespaces

# List releases only in the kube-system namespace:
helm list -n kube-system
```
You should see a result like the following.
```
NAME                    NAMESPACE       REVISION        UPDATED                                 STATUS          CHART                          APP VERSION
csi-secrets-store       kube-system     1               2026-12-25 18:26:40.1151698 +0000 UTC   deployed        secrets-store-csi-driver-1.6.2 1.6.2 
```
K8s must schedule pods on each node in your cluster. Running the following command should confirm that.
```bash
 kubectl get pods -n kube-system -o wide
```
The results confirms that we have a pod per each node.
```
NAME                                               READY   STATUS    RESTARTS   AGE     IP            NODE                          NOMINATED NODE   READINESS GATES
aws-node-867d4                                     2/2     Running   0          57m     10.0.11.113   ip-10-0-11-113.ec2.internal   <none>           <none>
aws-node-gr7dj                                     2/2     Running   0          57m     10.0.12.180   ip-10-0-12-180.ec2.internal   <none>           <none>
aws-node-vn4vv                                     2/2     Running   0          57m     10.0.10.151   ip-10-0-10-151.ec2.internal   <none>           <none>
coredns-8774575db-4kq26                            1/1     Running   0          59m     10.0.10.118   ip-10-0-10-151.ec2.internal   <none>           <none>
coredns-8774575db-cw8tx                            1/1     Running   0          59m     10.0.10.247   ip-10-0-10-151.ec2.internal   <none>           <none>
csi-secrets-store-secrets-store-csi-driver-48vsg   3/3     Running   0          7m48s   10.0.10.98    ip-10-0-10-151.ec2.internal   <none>           <none>
csi-secrets-store-secrets-store-csi-driver-8hnmb   3/3     Running   0          7m48s   10.0.12.132   ip-10-0-12-180.ec2.internal   <none>           <none>
csi-secrets-store-secrets-store-csi-driver-9qxrd   3/3     Running   0          7m48s   10.0.11.112   ip-10-0-11-113.ec2.internal   <none>           <none>
kube-proxy-f9nbv                                   1/1     Running   0          57m     10.0.11.113   ip-10-0-11-113.ec2.internal   <none>           <none>
kube-proxy-xhlm8                                   1/1     Running   0          57m     10.0.10.151   ip-10-0-10-151.ec2.internal   <none>           <none>
kube-proxy-zwgbj                                   1/1     Running   0          57m     10.0.12.180   ip-10-0-12-180.ec2.internal   <none>           <none>
```
At this point, the CSI driver is installed and working.
### Install the AWS Secrets and Configuration Provider (ASCP)
Next, we should install the AWS-specific provider that connects the CSI driver to AWS Secrets Manager and parameter store. This component is called **AWS Secrets and Configuration Provider (ASCP)**.

**Important Note:** The `--set secrets-store-csi-driver.install=false` flag is important because, the AWS Provider Helm chart for ASCP includes the CSI driver as a dependency by default. Since we have already installed it in the previous step we must disable that dependency to prevent Helm ownership conflicts.
```bash
# Windows (PowerShell)
helm install secrets-provider-aws `
  aws-secrets-manager/secrets-store-csi-driver-provider-aws `
  -n kube-system `
  --set secrets-store-csi-driver.install=false

# Linux/MacOS
helm install secrets-provider-aws \
  aws-secrets-manager/secrets-store-csi-driver-provider-aws \
  --namespace kube-system \
  --set secrets-store-csi-driver.install=false
```
You should get a confirmation of installlation complete. Now, list installed Helm releases.
```bash
helm list -n kube-system
```
You should now see both CSI driver and ASCP Helm deployments availanle in your cluster.
```
NAME                    NAMESPACE       REVISION        UPDATED                                 STATUS          CHART                                           APP VERSION
csi-secrets-store       kube-system     1               2026-12-25 18:26:40.1151698 +0000 UTC   deployed        secrets-store-csi-driver-1.6.2                  1.6.2      
secrets-provider-aws    kube-system     1               2026-12-25 18:56:59.2444133 +0000 UTC   deployed        secrets-store-csi-driver-provider-aws-4.0.0        
```
Inspect the AWS provider Helm release.
```bash
helm status secrets-provider-aws -n kube-system
```
One obvious thing is that both CSI driver and ASCP are deamonsets. You can verify this fact by running:
```bash
kubectl get ds -n kube-system 
```
You see both of them in the results!
```
NAME                                                         DESIRED   CURRENT   READY   UP-TO-DATE   AVAILABLE   NODE SELECTOR            AGE
aws-node                                                     3         3         3       3            3           <none>                   93m
csi-secrets-store-secrets-store-csi-driver                   3         3         3       3            3           kubernetes.io/os=linux   42m
kube-proxy                                                   3         3         3       3            3           <none>                   93m
secrets-provider-aws-secrets-store-csi-driver-provider-aws   3         3         3       3            3           kubernetes.io/os=linux   12m
```
Let's also verify that all pods related to the deamonsets are running.
```bash
 kubectl get pods -n kube-system
```
We see 3 pods each for `csi-secrets-store-secrets-store-csi-driver` and `secrets-provider-aws-secrets-store-csi-driver-provider`. So, all is well!
```
NAME                                                              READY   STATUS    RESTARTS   AGE
aws-node-867d4                                                    2/2     Running   0          97m
aws-node-gr7dj                                                    2/2     Running   0          97m
aws-node-vn4vv                                                    2/2     Running   0          97m
coredns-8774575db-4kq26                                           1/1     Running   0          98m
coredns-8774575db-cw8tx                                           1/1     Running   0          98m
csi-secrets-store-secrets-store-csi-driver-48vsg                  3/3     Running   0          47m
csi-secrets-store-secrets-store-csi-driver-8hnmb                  3/3     Running   0          47m
csi-secrets-store-secrets-store-csi-driver-9qxrd                  3/3     Running   0          47m
kube-proxy-f9nbv                                                  1/1     Running   0          97m
kube-proxy-xhlm8                                                  1/1     Running   0          97m
kube-proxy-zwgbj                                                  1/1     Running   0          97m
secrets-provider-aws-secrets-store-csi-driver-provider-aws86pxp   1/1     Running   0          17m
secrets-provider-aws-secrets-store-csi-driver-provider-awsfmcbl   1/1     Running   0          17m
secrets-provider-aws-secrets-store-csi-driver-provider-awsjbgjf   1/1     Running   0          17m
```
You can inspect all the resources managed by the Helm release.
```bash
kubectl get all,sa,cm,ds,deploy,pod -n kube-system -l "app.kubernetes.io/instance=secrets-provider-aws"
```
You should see details of pods, deamonset and service account.
```
NAME                                                                  READY   STATUS    RESTARTS   AGE
pod/secrets-provider-aws-secrets-store-csi-driver-provider-aws86pxp   1/1     Running   0          23m
pod/secrets-provider-aws-secrets-store-csi-driver-provider-awsfmcbl   1/1     Running   0          23m
pod/secrets-provider-aws-secrets-store-csi-driver-provider-awsjbgjf   1/1     Running   0          23m

NAME                                                                        DESIRED   CURRENT   READY   UP-TO-DATE   AVAILABLE   NODE SELECTOR            AGE
daemonset.apps/secrets-provider-aws-secrets-store-csi-driver-provider-aws   3         3         3       3            3           kubernetes.io/os=linux   23m

NAME                                                                        AGE
serviceaccount/secrets-provider-aws-secrets-store-csi-driver-provider-aws   23m
```
## Step 2: Create IAM Role, Policy and EKS Pod Identity Association
### Setup environment variables
First of all, Let's get a few environment variables setup for this session. it will make our life easier. Please change the values for `AWS_REGION` and `EKS_CLUSTER_NAME` if your environment is different.
```bash
# Windows (PowerShell)
cd .\004-EKS-AWS-RDS-MySQL\
$env:AWS_REGION = 'us-east-1'
$env:EKS_CLUSTER_NAME = 'retail-dev-eksdemo1'
$env:AWS_ACCOUNT_ID = $(aws sts get-caller-identity --query Account --output text)

# Linux/MacOS
cd ./004-EKS-AWS-RDS-MySQL/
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
In order to create Pod Identity Associations we must first enable the Pod Identity Agent on our EKS cluster. You can use the following command to check whether it has been enabled already on your cluster.
### Enable Pod Identity Agent on our EKS cluster
```bash
# Windows (PowerShell)
aws eks list-addons --cluster-name ${env:EKS_CLUSTER_NAME}

#Linux/MacOS
aws eks list-addons --cluster-name ${EKS_CLUSTER_NAME}
```
If the result comes back with it's not installed then you can run the following command to install it.
```bash
# Windows (PowerShell)
aws eks create-addon --addon-name eks-pod-identity-agent --cluster-name ${env:EKS_CLUSTER_NAME}

#Linux/MacOS
aws eks create-addon --addon-name eks-pod-identity-agent --cluster-name ${EKS_CLUSTER_NAME}
```
After installation run the `aws eks list-addons` command again and you should be able to see it available now. The result for **aws eks list-addonss** command.
```json
{                                                                                                                                                                           
    "addons": [
        "eks-pod-identity-agent"
    ]
}
```
Again this should create a deamonset in the `kube-system` namespace of our cluster where each node getting a pod identity agent pod. Let's verify the deamonsets too.
```bash
kubectl get ds -n kube-system
```
We can clearly see the `eks-pod-identity-agent` available.
```
NAME                                                         DESIRED   CURRENT   READY   UP-TO-DATE   AVAILABLE   NODE SELECTOR            AGE
aws-node                                                     3         3         3       3            3           <none>                   168m
csi-secrets-store-secrets-store-csi-driver                   3         3         3       3            3           kubernetes.io/os=linux   116m
eks-pod-identity-agent                                       3         3         3       3            3           <none>                   3m25s
kube-proxy                                                   3         3         3       3            3           <none>                   168m
secrets-provider-aws-secrets-store-csi-driver-provider-aws   3         3         3       3            3           kubernetes.io/os=linux   86m
```
Let's also inspect pods running in the `kube-system` namespace.
```bash
# Windows (PowerShell)
kubectl get pods -n kube-system -o wide | Select-String "pod-identity-agent"

#Linux/MacOS
kubectl get pods -n kube-system -o wide | grep "pod-identity-agent"
```
We clearly have a pods running on each node.
```
eks-pod-identity-agent-4mdrp                                      1/1     Running   0          10m    10.0.10.151   ip-10-0-10-151.ec2.internal   <none>           <none>
eks-pod-identity-agent-hqqsg                                      1/1     Running   0          10m    10.0.12.180   ip-10-0-12-180.ec2.internal   <none>           <none>
eks-pod-identity-agent-vh45j                                      1/1     Running   0          10m    10.0.11.113   ip-10-0-11-113.ec2.internal   <none>           <none>
```
You can also verify it on your AWS Console by going to EKS Console → Clusters → select your cluster. Then go to Add-ons.

<img src="../images/002/aws-eks-add-on-installed.png" alt="EKS OIA Add-on Installed" style="width:900px;"/></br>

### Create the IAM Policy
Next we must create the IAM policy that grants permission to read secret name starts with `catalog-db-secret`. It is a good practice to scoping access to only for the required secrets (principle of least privilege).

**002-EKS-AWS-Secrets-Manager/policy-files/catalog-db-secret-policy.json**
```json
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Effect": "Allow",
      "Action": [
        "secretsmanager:GetSecretValue",
        "secretsmanager:DescribeSecret"
      ],
      "Resource": "arn:aws:secretsmanager:<aws-region>:<aws-account-id>:secret:catalog-db-secret*"
    }
  ]
}
```
Make sure to update the `<aws-region>` and `<aws-account-id>` tokens with the region of your EKS cluster and your own AWS account ID. You can easily find your account id using the following command.
```bash
aws sts get-caller-identity --query Account --output text
```
Now we can create the policy.
```bash
cd ./002-EKS-AWS-Secrets-Manager/

# Windows (PowerShell)
aws iam create-policy `
  --policy-name catalog-db-secret-policy `
  --policy-document file://policy-files/catalog-db-secret-policy.json

# Linux/MacOS
aws iam create-policy \
  --policy-name catalog-db-secret-policy \
  --policy-document file://policy-files/catalog-db-secret-policy.json
```
The successful creation should return a JSON output. You can also view it on your AWS Console by going to EKS Console → IAM → Policies and filtering by the `Customer managed` type.

<img src="../images/002/aws-iam-custom-managed-policy.png" alt="IAM Custom Managed Policy" style="width:750px;"/></br>

### Create IAM Role for Pod Identity
Create the trust policy that allows EKS Pods to assume role through the Pod Identity Agent.

**002-EKS-AWS-Secrets-Manager/policy-files/trust-policy.json**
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
Let's use the above file to create the IAM role. The given role name is: `catalog-db-secrets-role`
```bash
# Windows (PowerShell)
aws iam create-role `
  --role-name catalog-db-secrets-role `
  --assume-role-policy-document file://policy-files/trust-policy.json

# Linux/MacOS
aws iam create-role \
  --role-name catalog-db-secrets-role \
  --assume-role-policy-document file://policy-files/trust-policy.json
```
Again, the successful creation should return a JSON output. You can also view it on your AWS Console by going to EKS Console → IAM → Roles and filtering by the name of the role we specified.

<img src="../images/002/aws-iam-role.png" alt="IAM Role" style="width:750px;"/></br>

### Associate the IAM policy with the IAM Role
Since, we have both IAM policy and IAM Role. So, we can associate them now. Remember to replace the `<AWS_ACCOUNT_ID>` placeholder with your AWS account id before you run the command.
```bash
# Windows (PowerShell)
aws iam attach-role-policy `
  --role-name catalog-db-secrets-role `
  --policy-arn "arn:aws:iam::${env:AWS_ACCOUNT_ID}:policy/catalog-db-secret-policy"

# Linux/MacOS
aws iam attach-role-policy \
  --role-name catalog-db-secrets-role \
  --policy-arn arn:aws:iam::${AWS_ACCOUNT_ID}:policy/catalog-db-secret-policy
```
You can run the following command to veryfy the association.
```bash
aws iam list-attached-role-policies --role-name catalog-db-secrets-role
```
It should give you the attchment details like the following.
```json
{                                                                                                                                         
    "AttachedPolicies": [
        {
            "PolicyName": "catalog-db-secret-policy",
            "PolicyArn": "arn:aws:iam::<AWS_ACCOUNT_ID>:policy/catalog-db-secret-policy"
        }
    ]
}
```
Again, you should be able to view this on your AWS Console by going to EKS Console → IAM → Roles and selecting the `catalog-db-secrets-role` role and looking under the `Permissions` tab.

<img src="../images/002/aws-iam-role-policy-association.png" alt="IAM Role-Policy Association" style="width:750px;"/></br>

### Create the Pod Identity Association
The next step is to associate this IAM role with the Kubernetes ServiceAccount `catalog-mysql-sa` so our MySQL StatefulSet can access the secret. Please note that the ServiceAccount doesn't exist yet. It’s not an issue because it will be created later when we deploy the MySQL StatefulSet with the same name. Please make sure you replace `<EKS_CLUSTER_NAME>` and `<AWS_ACCOUNT_ID>` before running the script below.
```bash
# Windows (PowerShell)
aws eks create-pod-identity-association `
  --cluster-name ${env:EKS_CLUSTER_NAME} `
  --namespace default `
  --service-account catalog-mysql-sa `
  --role-arn "arn:aws:iam::${env:AWS_ACCOUNT_ID}:role/catalog-db-secrets-role"

# Linux/MacOS
aws eks create-pod-identity-association \
  --cluster-name ${EKS_CLUSTER_NAME} \
  --namespace default \
  --service-account catalog-mysql-sa \
  --role-arn arn:aws:iam::${AWS_ACCOUNT_ID}:role/catalog-db-secrets-role
```
Run the following command to verify the Pod Identity Association.
```bash
# Windows (PowerShell)
aws eks list-pod-identity-associations --cluster-name ${env:EKS_CLUSTER_NAME}

#Linux/MacOS
aws eks list-pod-identity-associations --cluster-name ${EKS_CLUSTER_NAME}
```
You can also verify it on your AWS Console by going to EKS Console → Clusters → select your cluster. Then go to Access and select Pod identity associations tab.

<img src="../images/002/aws-eks-pod-identity-association.png" alt="Pod Identity Association" style="width:900px;"/></br>

## Step 3: Integrate AWS Secrets Manager with Catalog Microservice using EKS Pod Identity
Now let's securely connect AWS Secrets Manager with our Kubernetes workload pods to access MySQL credentials. But, we haven't createed the secrets yet!
### Create AWS Secret in AWS Secrets Manager
We'll do this via CLI. Remember earlier we specified the IAM custom policy to fetch any secret with ARN matching `catalog-db-secret*`. So, this must be taken into when defining the secret names.
```bash
# Windows (PowerShell)
aws secretsmanager create-secret `
  --name catalog-db-secret-1 `
  --region ${env:AWS_REGION} `
  --description "MySQL credentials for Catalog microservice" `
  --secret-string '{
      "MYSQL_USER": "mydbadmin",
      "MYSQL_PASSWORD": "dilandb101"
  }'

# Linux/MacOS
aws secretsmanager create-secret \
  --name catalog-db-secret-1 \
  --region ${AWS_REGION} \
  --description "MySQL credentials for Catalog microservice" \
  --secret-string '{
      "MYSQL_USER": "mydbadmin",
      "MYSQL_PASSWORD": "dilandb101"
  }'
```
List all secrets in your account filtered by name.
```bash
# Windows (PowerShell)
aws secretsmanager list-secrets --region ${env:AWS_REGION} --query "SecretList[?contains(Name, 'catalog-db-secret-1')].[Name,ARN]" --output table

#Linux/MacOS
aws secretsmanager list-secrets --region ${AWS_REGION} --query "SecretList[?contains(Name, 'catalog-db-secret-1')].[Name,ARN]" --output table
```
Describe the Secret for details.
```bash
# Windows (PowerShell)
aws secretsmanager describe-secret --secret-id catalog-db-secret-1 --region ${env:AWS_REGION}

#Linux/MacOS
aws secretsmanager describe-secret --secret-id catalog-db-secret-1 --region ${AWS_REGION}
```
Retrieve secret value for testing.
```bash
# Windows (PowerShell)
aws secretsmanager get-secret-value --secret-id catalog-db-secret-1 --region ${env:AWS_REGION} --query SecretString --output text

#Linux/MacOS
aws secretsmanager get-secret-value --secret-id catalog-db-secret-1 --region ${AWS_REGION} --query SecretString --output text
```
And you can see it via your AWS Console too by goint to AWS Console → AWS Secrets Manager → Secrets.

<img src="../images/002/aws-secrets-manager-secret.png" alt="Pod Identity Association" style="width:500px;"/></br>

### Create the SecretProviderClass
The SecretProviderClass tells ASCP which AWS secret to fetch and how to make it available to the container. Remember, this gets deployed into our application namespace (default) not into the kube-system namespace (refer to the archtecture diagram above).

**002-EKS-AWS-Secrets-Manager/catalog_secretproviderclass.yaml**
```yaml
apiVersion: secrets-store.csi.x-k8s.io/v1
kind: SecretProviderClass
metadata:
  name: catalog-db-secrets
spec:
  provider: aws
  parameters:
    objects: |
      - objectName: "catalog-db-secret-1"
        objectType: "secretsmanager"
        jmesPath:
          - path: "MYSQL_USER"
            objectAlias: "MYSQL_USER"
          - path: "MYSQL_PASSWORD"
            objectAlias: "MYSQL_PASSWORD"
    usePodIdentity: "true"
```
The above configuration does the following:
- Fetches `catalog-db-secret-1` from AWS Secrets Manager.
- Extracts `MYSQL_USER` and `MYSQL_PASSWORD` into two files under `/mnt/secrets-store` in the `catalog_statefulset.yaml`.
- Uses Pod Identity for authentication (no IRSA or node IAM role required).
- Does not create any native Kubernetes Secret (a better security model).
### Create the ServiceAccount
Remember that earlier we created the `Pod Identity Association` between a K8s ServiceAccount `catalog-mysql-sa` and the IAM role `catalog-db-secrets-role` we created with the custom policy to fetch secrets from AWS Secrets Manager. But, we never created that service account. Time to do that now and close the loop.

**002-EKS-AWS-Secrets-Manager/catalog_mysql_service_accout.yaml**
```yaml
apiVersion: v1
kind: ServiceAccount
metadata:
  name: catalog-mysql-sa
  labels:
    app.kubernetes.io/name: catalog
    app.kubernetes.io/instance: catalog
    app.kubernetes.io/component: service
    app.kubernetes.io/owner: retail-store-sample
```
Now, this Service Account must be used by both the Catalog Service Deployment and the MySQL StatefulSet because both these entities needs to know database credentials stored in the AWS Secrets Manager through this Service Account.

Let's first update the MySQL StatefulSet definition. 
### Update the MySQL StatefulSet
**002-EKS-AWS-Secrets-Manager/catalog_statefulset.yaml**

First, the `catalog-db-secrets` **SecretProviderClass** gets defined as a volume for the MySQL StatefulSet. The `name` and `driver` matches the **catalog_secretproviderclass.yaml** definition above.
```yaml
      volumes:
        - name: data
          emptyDir: {}
        - name: aws-secrets
          csi:
            driver: secrets-store.csi.k8s.io
            readOnly: true
            volumeAttributes:
              secretProviderClass: "catalog-db-secrets"
```
Next, the volume `aws-secrets` defined above gets mounted onto the MySQL StatefulSet. The mount path is `/mnt/secrets-store`. According to the **SecretProviderClass** definition, the two secret values will get written into two text file inside the volume mount path.
```yaml
          volumeMounts:
            - name: data
              mountPath: /var/lib/mysql
            - name: aws-secrets
              mountPath: /mnt/secrets-store
              readOnly: true
```
Finally, we have a script to read the secret values from the files at mount path and export them into environment variables. This will happen at the pod startup.
```yaml
          env:
            - name: MYSQL_ROOT_PASSWORD
              value: my-secret-pw
            - name: MYSQL_DATABASE
              value: catalogdb
          command: ["/bin/bash", "-c"]
          args:
            - |
              export MYSQL_USER=$(cat /mnt/secrets-store/MYSQL_USER);
              export MYSQL_PASSWORD=$(cat /mnt/secrets-store/MYSQL_PASSWORD);
              echo "Loaded secrets from AWS Secrets Manager. Starting MySQL with user=$MYSQL_USER";
              exec docker-entrypoint.sh mysqld 
```
Now, MySQL StatefulSet has access to the Secrets in AWS Secrets Manager.

### Update the Catalog Microservice Deployment
**002-EKS-AWS-Secrets-Manager/catalog_deployment.yaml**

Again, the `catalog-db-secrets` **SecretProviderClass** gets defined as a volume for the MySQL StatefulSet. The `name` and `driver` matches the **catalog_secretproviderclass.yaml** definition above.
```yaml
      volumes:
        - name: aws-secrets
          csi:
            driver: secrets-store.csi.k8s.io
            readOnly: true
            volumeAttributes:
              secretProviderClass: "catalog-db-secrets"
```
Then, the volume `aws-secrets` defined above gets mounted onto the Catalog Deployment. The mount path is `/mnt/secrets-store`. According to the **SecretProviderClass** definition, the two secret values will get written into two text file inside the volume mount path.
```yaml
          volumeMounts:
            - name: aws-secrets
              mountPath: /mnt/secrets-store
              readOnly: true
```
And we have a script to read the secret values from the files at mount path and export them into environment variables. This will happen before the microservice startup.
```yaml
          command: ["/bin/bash", "-c"]
          args:
            - |
              export RETAIL_CATALOG_PERSISTENCE_USER=$(cat /mnt/secrets-store/MYSQL_USER);
              export RETAIL_CATALOG_PERSISTENCE_PASSWORD=$(cat /mnt/secrets-store/MYSQL_PASSWORD);
              echo "Starting Catalog service with secure DB credentials";
              exec /app/main
```
Obviously, the environment variable names are different to the MySQL StatefulSet because the Catalog JAVA microservice uses different environment variables. Anyhow, the Catalod Deployment now has access to the Secrets in AWS Secrets Manager.

Now, all the configurations are completed. So, we can go ahead and deploy the microservice and test how it works with AWS Secrets Manager fetched secrets.
## Step 4: Deploy and test Catalog microservice
Deploy all Catalog k8s manifests
```bash
kubectl apply -f .
```
They should all get deployed without issues.
```
service/catalog-service created
configmap/catalog created
deployment.apps/catalog created
service/catalog-mysql created
serviceaccount/catalog-mysql-sa created
secretproviderclass.secrets-store.csi.x-k8s.io/catalog-db-secrets created
statefulset.apps/catalog-mysql created
```
### Verify whether secrets did mount in pods
Let's first find out the pod names.
```bash
kubectl get pods
```
Note down the names of MySQL and Catalog microservice pods.
```
NAME                       READY   STATUS    RESTARTS        AGE
catalog-6b974bbfb5-ljqbw   1/1     Running   3 (5m46s ago)   6m6s
catalog-mysql-0            1/1     Running   0               6m6s
```
Use the MySQL pod name to check the secret mount contents.
```bash
kubectl exec -it <mysql-pod-name> -- ls -l /mnt/secrets-store
```
You should see the 2 files with the secret values there: `MYSQL_PASSWORD` and `MYSQL_USER`.
```
total 12
-rw-r--r--. 1 root root 10 Dec 26 20:10 MYSQL_PASSWORD
-rw-r--r--. 1 root root  9 Dec 26 20:10 MYSQL_USER
-rw-r--r--. 1 root root 75 Dec 26 20:10 catalog-db-secret-1
```
Check the contents of the files.
```bash
kubectl exec -it <mysql-pod-name> -- cat /mnt/secrets-store/MYSQL_USER
kubectl exec -it <mysql-pod-name> -- cat /mnt/secrets-store/MYSQL_PASSWORD
```
Run the same tests for the Catalog microservice pods too.
```bash
kubectl exec -it <catalog-pod-name> -- ls -l /mnt/secrets-store
kubectl exec -it <catalog-pod-name> -- cat /mnt/secrets-store/MYSQL_USER
kubectl exec -it <catalog-pod-name> -- cat /mnt/secrets-store/MYSQL_PASSWORD
```
### Verify whether the Catalog microservice is running
Let's start with finding the Catalog service name.
```bash
kubectl get svc
```
Of course its `catalog-service`.
```
NAME              TYPE        CLUSTER-IP       EXTERNAL-IP   PORT(S)    AGE
catalog-mysql     ClusterIP   None             <none>        3306/TCP   15m
catalog-service   ClusterIP   172.20.158.138   <none>        8080/TCP   15m
kubernetes        ClusterIP   172.20.0.1       <none>        443/TCP    26h
```
Time to run port-forwarding to access the microservice locally at port `7080`.
```bash
kubectl port-forward svc/catalog-service 7080:8080
```
Run all our known microservice endpoints to prove its working.
```
http://localhost:7080/topology
http://localhost:7080/health
http://localhost:7080/catalog/products
http://localhost:7080/catalog/size
http://localhost:7080/catalog/tags
```
Press Ctrl+C to break free from port-forwarding.
### Test MySQL Database data availability.
We can use a MySQL Client Pod to interactively connect to the MySQL Database pod.
```bash
# Windows (PowerShell)
kubectl run mysql-client --rm -it `
  --image=mysql:8.0 `
  --restart=Never `
  -- mysql -h catalog-mysql -u mydbadmin -p

# Linux/MacOS
kubectl run mysql-client --rm -it \
  --image=mysql:8.0 \
  --restart=Never \
  -- mysql -h catalog-mysql -u mydbadmin -p
```
When the terminal waits enter the password:
```
dilandb01
```
Once logged in, run the following MySQL commands to view databases, switch to catalogdb, see tables and data in them. The last command will get you out of the interactive client pod shell.
```sql
SHOW DATABASES;
USE catalogdb;
SHOW TABLES;
SELECT * FROM products;
SELECT * FROM tags;
SELECT * FROM product_tags;
EXIT;
```
All the tests are now successfully finished. So, let's cleanup all deployed K8s resources.
```bash
kubectl delete -f .
```
Confirm all K8s resources are gone.
```
service "catalog-service" deleted from default namespace
configmap "catalog" deleted from default namespace
deployment.apps "catalog" deleted from default namespace
service "catalog-mysql" deleted from default namespace
serviceaccount "catalog-mysql-sa" deleted from default namespace
secretproviderclass.secrets-store.csi.x-k8s.io "catalog-db-secrets" deleted from default namespace
statefulset.apps "catalog-mysql" deleted from default namespace
```
You may now destroy your EKS cluster to save could costs. Please use scripts and instructions in the `README.md` file at the root directory of this repository to destroy your EKS cluster.
