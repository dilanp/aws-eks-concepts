# AWS EBS Storage Volumes for EKS workloads
AWS EBS Storage can be used to provide persistant storage volumes for EKS workloads. In this exercise, let's prepare an EKS cluster and use AWS EBS Storage to provide storage volumes for a MySQL StatefulSet using Pod Identity.

The first step is to install the EBS CSI Driver Add-on on our cluster. But, this is not straightforward task because, there are many prerequisites! We first need an AWS IAM role that gives EKS pods permissions to the `AmazonEBSCSIDriverPolicy`. We must also install the `EKS Pod Identity Agent Add-on` for our cluster if it's not installed yet. Then, we create the `Pod Identity Association` between our IAM role and the service account. Then only we could install the EBS CSI Driver Add-on on the cluster.

If there are no EKS clusters available for you to follow this guide then, you must first deploy one to get started. Please follow the instructions in the `README.md` file at the root directory of this repository to get one deployed onto your AWS account.
## Architecture diagram

<img src="../images/003/aws-ebs-storage-volumes-for-eks-architecture.png" alt="AWS EBS Storage Volumes for EKS Architecture" style="width:1000px;"/></br>

## Step 1: Install Amazon EBS CSI Driver
We will use AWS CLI to get this done.
### Setup environment variables
First of all, Let's get a few environment variables setup for this session. it will make our life easier. Please change the values for `AWS_REGION` and `EKS_CLUSTER_NAME` if your environment is different.
```bash
# Windows (PowerShell)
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
# Windows (PowerShell)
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
# Windows (PowerShell)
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
# Windows (PowerShell)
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
# Windows (PowerShell)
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

<img src="../images/003/aws-iam-role-trust-relationship.png" alt="IAM Role Trust Relationship" style="width:700px;"/></br>

You may view the IAM Role permission too.

<img src="../images/003/aws-iam-role-permission-policy.png" alt="IAM Role Permission Policy" style="width:700px;"/></br>

### Install EKS Pod Identity Agent Add-on for the cluster
If the EKS Pod Identity Agent Add-on is already install for your cluster you may skip this part. You can verify whether it's installed for your cluster by simply running the following command.
```bash
# Windows (PowerShell)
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
### Create Pod Identity Association
Now, the EKS Pod Identity Agent is enabled on our cluster so, we can create the Pod Identity Association between the `ebs-csi-controller-sa` Service Account and the IAM Role that we created earlier. **This must be done prior to the installation of the EBS CSI Driver add-on to enable the EBS CSI Driver obtain credentials through the Pod Identity Agent**.
```bash
# Windows (PowerShell)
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
Please note that the Service Account `ebs-csi-controller-sa` is still not come to life yet! It will only be available when we install the EBS CSI Driver add-on. The installation creates the `ebs-csi-controller` Deployment and the `ebs-csi-node` DeamonSet. Both ebs-csi-controller and ebs-csi-node will get service accounts of their own. here we use the service account of the ebs-csi-controller: **ebs-csi-controller-sa**.
### Install the EBS CSI Driver add-on
Now we are ready to install the EBS CSI Driver add-on in our cluster. But, it's better to make sure it has been enabled before.
```bash
# Windows (PowerShell)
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
# Windows (PowerShell)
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
# Windows (PowerShell)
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
# Windows (PowerShell)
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
# Windows (PowerShell)
kubectl get pods -n kube-system | Select-String 'ebs-csi'

#Linux/MacOS
kubectl get pods -n kube-system | grep ebs-csi
```
We see 2 controller pods and node pods per each node. You can get further information about them by querying DeamonSets and Deployments in the `kube-system` namespace.
```bash
# Windows (PowerShell)
kubectl get ds   -n kube-system | Select-String 'ebs-csi'
kubectl get deploy -n kube-system | Select-String 'ebs-csi'

#Linux/MacOS
kubectl get ds   -n kube-system | grep ebs-csi
kubectl get deploy -n kube-system | grep ebs-csi
```
## Step 2: AWS EBS CSI Integration for Catalog Microservice
Here, we start by defining a StorageClass for dynamic provisioning of AWS EBS backed volumes.
### Create StorageClass for AWS EBS
**003-EKS-AWS-EBS-Storage/storage_class_ebs.yaml**
```yaml
apiVersion: storage.k8s.io/v1
kind: StorageClass
metadata: 
  name: ebs-sc
provisioner: ebs.csi.aws.com
volumeBindingMode: WaitForFirstConsumer 
```
A couple of things to understand in the above configuration.
- Provisioner `ebs.csi.aws.com` means we use the Amazon EBS CSI Driver
- VolumeBindingMode `WaitForFirstConsumer` means the volume gets created only when the Pod is scheduled.
- The default delete policy ensures cleanup of EBS volume when PVC is deleted.
### Change the MySQL StatefulSet configuration
We must specify a `Volume Claim Template` for the MySQL StatefulSet so that the running MySQL pods can claim volume and mount it. The following change claims 10GiB volume using the storage calss (AWS EBS) we defined earlier.
```yaml
  volumeClaimTemplates:
    - metadata:
        name: data-ebs
      spec:
        accessModes: ["ReadWriteOnce"]
        resources:
          requests:
            storage: 10Gi
        storageClassName: ebs-sc
```
The following config change mounts the above `data-ebs` volume claim for the pod at the mount path: `/var/lib/mysql`.
```yaml
          volumeMounts:
            - name: data-ebs
              mountPath: /var/lib/mysql
```
### Deploy the configuration
Now it's time to deploy our configuration.
```bash
kubectl apply -f . 
```
Everything should get created.
```
service/catalog-service created
configmap/catalog created
deployment.apps/catalog created
service/catalog-mysql created
secret/catalog-db created
serviceaccount/catalog-mysql-sa created
statefulset.apps/catalog-mysql created
storageclass.storage.k8s.io/ebs-sc created
```
Ensure the `ebs-sc` Storage Class has been created.
```bash
kubectl get sc
```
It should be there.
```
NAME     PROVISIONER             RECLAIMPOLICY   VOLUMEBINDINGMODE      ALLOWVOLUMEEXPANSION   AGE
ebs-sc   ebs.csi.aws.com         Delete          WaitForFirstConsumer   false                  79s
gp2      kubernetes.io/aws-ebs   Delete          WaitForFirstConsumer   false                  4h23m
```
Check for PVC (Persistence Volume Claim).
```
kubectl get pvc
```
You should see something like:
```
NAME                       STATUS   VOLUME                                     CAPACITY   ACCESS MODES   STORAGECLASS   VOLUMEATTRIBUTESCLASS   AGE
data-ebs-catalog-mysql-0   Bound    pvc-c4134720-383c-4571-b02d-cfaa9c262d6d   10Gi       RWO            ebs-sc         <unset>                 3m46s
```
Then check for the PV (Persistence Volume).
```
kubectl get pv
```
You should see comething like:
```
NAME                                       CAPACITY   ACCESS MODES   RECLAIM POLICY   STATUS   CLAIM                              STORAGECLASS   VOLUMEATTRIBUTESCLASS   REASON   AGE
pvc-c4134720-383c-4571-b02d-cfaa9c262d6d   10Gi       RWO            Delete           Bound    default/data-ebs-catalog-mysql-0   ebs-sc         <unset>
```
Finally, see the pods running.
```bash
kubectl get po
```
Both MySQL and microservice pods should be running.
```
NAME                      READY   STATUS    RESTARTS        AGE
catalog-c99975778-w24nl   1/1     Running   4 (5m22s ago)   6m1s
catalog-mysql-0           1/1     Running   0               6m1s
```
### Test the microservice
To test the microservice we must port forward to local port 7080.
```bash
kubectl port-forward svc/catalog-service 7080:8080
```
Test the following microservice endpoints on your local browser to prove the microservice is working.
```
http://localhost:7080/topology
http://localhost:7080/health
http://localhost:7080/catalog/products
http://localhost:7080/catalog/size
http://localhost:7080/catalog/tags
```
You should now be able to see the EBS volume created on the AWS Console too by going to EKS Console → EC2 → Elastic Block Store → Volumes.

<img src="../images/003/aws-ec2-ebs-volume-created.png" alt="EBS Volume Created" style="width:700px;"/></br>

### Verify database persistence
Run a MySql Client pod in the cluster.
```bash
# Windows (PowerShell)
kubectl run mysql-client --rm -it `
  --image=mysql:8.0 `
  --restart=Never `
  -- mysql -h catalog-mysql -u catalog -p

#Linux/MacOS
kubectl run mysql-client --rm -it \
  --image=mysql:8.0 \
  --restart=Never \
  -- mysql -h catalog-mysql -u catalog -p
```
Use password at empty prompt: `dilandb101`. Inside MySQL promt run these commands to test the existance of the database and data:
```sql
SHOW DATABASES;
USE catalogdb;
SHOW TABLES;
SELECT COUNT(*) FROM products;
EXIT
```
### Delete MySql pod and verify data persistence
Let's delete the MySQL pod.
```bash
kubectl delete pod catalog-mysql-0
```
Let's check if the MySQL pod has returned.
```bash
kubectl get pods
```
Yes, it's only a few seconds old which means it has bee recreated by K8s.
```
NAME                      READY   STATUS    RESTARTS      AGE
catalog-c99975778-w24nl   1/1     Running   4 (28m ago)   29m
catalog-mysql-0           1/1     Running   0             26s
```
Now let's run a MySql Client pod in the cluster again.
```bash
# Windows (PowerShell)
kubectl run mysql-client --rm -it `
  --image=mysql:8.0 `
  --restart=Never `
  -- mysql -h catalog-mysql -u catalog -p

#Linux/MacOS
kubectl run mysql-client --rm -it \
  --image=mysql:8.0 \
  --restart=Never \
  -- mysql -h catalog-mysql -u catalog -p
```
Use password at empty prompt `dilandb101` and rerun MySQL commands to test the existance of the database and data.
```sql
SHOW DATABASES;
USE catalogdb;
SHOW TABLES;
SELECT COUNT(*) FROM products;
EXIT
```
Data is still there! This confirms true persistent storage behavior.
### Validate EBS Volume lifecycle
Let's delete all K8s resources that we deployed.
```bash
kubectl delete -f .
```
Everything is deleted.
```
service "catalog-service" deleted from default namespace
configmap "catalog" deleted from default namespace
deployment.apps "catalog" deleted from default namespace
service "catalog-mysql" deleted from default namespace
secret "catalog-db" deleted from default namespace
serviceaccount "catalog-mysql-sa" deleted from default namespace
statefulset.apps "catalog-mysql" deleted from default namespace
storageclass.storage.k8s.io "ebs-sc" deleted
```
If you run the following commands you'll find the PV and PVC are still around!
```bash
kubectl get pvc
kubectl get pv
```
**EBS volume remains until PVC is deleted.** Let's delete the PVC manually now.
```bash
kubectl delete pvc data-ebs-catalog-mysql-0
```
If you run the above commands to get the PV and PVC again you should see a `No resources found` message. Or you can run the following command alternatively. It should return nothing.
```bash
# Windows (PowerShell)
aws ec2 describe-volumes `
  --filters "Name=size,Values=10" `
  --query "Volumes[*].{ID:VolumeId,State:State,Size:Size}" `
  --output table

#Linux/MacOS
aws ec2 describe-volumes \
  --filters "Name=size,Values=10" \
  --query "Volumes[*].{ID:VolumeId,State:State,Size:Size}" \
  --output table
```
You can confirm that on the AWS Console too. The EBS volume you saw earlier is now gone!

<img src="../images/003/aws-ec2-ebs-volume-deleted.png" alt="EBS Volume Deleted" style="width:700px;"/></br>

This exercise is now complete. You may now destroy your EKS cluster to save could costs. Please use scripts and instructions in the `README.md` file at the root directory of this repository to destroy your EKS cluster.