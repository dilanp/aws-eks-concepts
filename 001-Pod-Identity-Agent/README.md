# AWS EKS Pod Identity Agent (PIA)
Amazon EKS Pod Identity enables pods in your cluster to securely assume IAM roles without managing static credentials or using IRSA annotations.

If there are no EKS clusters available for you to follow this guide then, you must first deploy one to get started. Please follow the instructions in the `README.md` file at the root directory of this repository to get one deployed onto your AWS account.

Let's understand the scenario of an EKS pod accessing AWS S3 Buckets.

<img src="../images/001/aws-eks-pod-identity-agent-workflow-1.png" alt="AWS EKS Pod Identity Agent Workflow 1" style="width:900px;"/></br></br>
<img src="../images/001/aws-eks-pod-identity-agent-workflow-2.jpg" alt="AWS EKS Pod Identity Agent Workflow 2" style="width:900px;"/></br>

### As you can see in the above 2 diagrams, there are 5 steps that we must understand.

- **Step 1**: Creation of IAM Role with S3 Read Only permission. We are only going to list S3 buckets to test the PIA workflow.
- **Step 2**: Install EKS Pod Identity Agent in the cluster. This creates the `DaemonSet` in the cluster that facilitates the Pod Identity Association between the IAM Role and the Service Account.
- **Step 3**: Create the Service Account and assign it to the workload pod. We will use a simple AWS CLI pod as the workload. We will use this pod to list S3 buckets and confirm the PIA workflow.
- **Step 4**: Create the Pod Identity Association between the `Service Account` and the `IAM Role`.
- **Step 5**: Test to see whether the pod has required permission to the AWS resource (S3 Bucket).

Now, it is time to practically implement these 5 steps in our EKS cluster.
## Step 1: Create the IAM Role for Pod Identity
Go to IAM Console → Roles → Create Role

<img src="../images/001/aws-iam-role-create.png" alt="Create IAM Role" style="width:900px;"/></br>

Select `AWS service` as the **Trust Entity Type**.

<img src="../images/001/aws-iam-role-select-trust-entity-type.png" alt="Select Trust Entity Type" style="width:900px;"/></br>

Select `EKS` as the **Service or use case** and `EKS - Pod Identity` as the **Use case**. Press next.

<img src="../images/001/aws-iam-role-select-use-case.png" alt="Select Use Case" style="width:900px;"/></br>

Give `EKS-PodIdentity-S3-ReadOnly-Role-101` as the role name. Press Create role.

<img src="../images/001/aws-iam-role-name.png" alt="Role Name" style="width:900px;"/></br>

## Step 2: Install EKS Pod Identity Agent in the cluster
Open EKS Console → Clusters → select your cluster. Then go to Add-ons → Get more add-ons.

<img src="../images/001/aws-eks-add-ons.png" alt="EKS Add-ons" style="width:900px;"/></br>

Select `Amazon EKS Pod Identity Agent` and press Next.

<img src="../images/001/aws-eks-add-on-pia.png" alt="Amazon EKS Pod Identity Agent" style="width:900px;"/></br>

Do not change anything in the `Configure selected add-ons settings` page. Just press Next. Press Create on the `Review and add` page. Now you should have Amazon EKS Pod Identity Agent add-on available on your EKS cluster.

<img src="../images/001/aws-eks-add-on-installed.png" alt="Amazon EKS Pod Identity Agent Installed" style="width:900px;"/></br>

This installs a DaemonSet (eks-pod-identity-agent) that enables Pod Identity associations. It gets created in the `kube-system` namespace not in your app namespace: default. Let's test that now.
```bash
kubectl get daemonset -n kube-system
```
As expected we have the `eks-pod-identity-agent` deamonset.
```
NAME                     DESIRED   CURRENT   READY   UP-TO-DATE   AVAILABLE   NODE SELECTOR   AGE
aws-node                 3         3         3       3            3           <none>          5h19m
eks-pod-identity-agent   3         3         3       3            3           <none>          5m10s
kube-proxy               3         3         3       3            3           <none>          5h19m
```
Let's also inspect pods running in the `kube-system` namespace.
```bash
kubectl get pods -n kube-system
```
There are 3 pod identity agents running on each cluster node so, all is well.
```
NAME                           READY   STATUS    RESTARTS   AGE     IP            NODE                          NOMINATED NODE   READINESS GATES
aws-node-4znml                 2/2     Running   0          5h18m   10.0.12.242   ip-10-0-12-242.ec2.internal   <none>           <none>
aws-node-wmxzs                 2/2     Running   0          5h18m   10.0.10.98    ip-10-0-10-98.ec2.internal    <none>           <none>
aws-node-wzzns                 2/2     Running   0          5h18m   10.0.11.246   ip-10-0-11-246.ec2.internal   <none>           <none>
coredns-8774575db-5xwb5        1/1     Running   0          5h22m   10.0.10.70    ip-10-0-10-98.ec2.internal    <none>           <none>
coredns-8774575db-qfpj6        1/1     Running   0          5h22m   10.0.10.161   ip-10-0-10-98.ec2.internal    <none>           <none>
eks-pod-identity-agent-6zt2x   1/1     Running   0          8m30s   10.0.12.242   ip-10-0-12-242.ec2.internal   <none>           <none>
eks-pod-identity-agent-w4xw4   1/1     Running   0          8m30s   10.0.11.246   ip-10-0-11-246.ec2.internal   <none>           <none>
eks-pod-identity-agent-zldth   1/1     Running   0          8m30s   10.0.10.98    ip-10-0-10-98.ec2.internal    <none>           <none>
kube-proxy-4r7ww               1/1     Running   0          5h18m   10.0.10.98    ip-10-0-10-98.ec2.internal    <none>           <none>
kube-proxy-ghg5x               1/1     Running   0          5h18m   10.0.12.242   ip-10-0-12-242.ec2.internal   <none>           <none>
kube-proxy-szmhn               1/1     Running   0          5h18m   10.0.11.246   ip-10-0-11-246.ec2.internal   <none>           <none>
```
## Step 3: Create the Service Account and assign it to the workload pod
The service account configuration is very simple.
```yaml
apiVersion: v1
kind: ServiceAccount
metadata:
  name: aws-cli-sa
  namespace: default
```
The AWS CLI worker pod definition has the service account association. Also, the `sleep infinity` command makes sure it runs continuously.
```yaml
apiVersion: v1
kind: Pod
metadata:
  name: aws-cli
  namespace: default
spec:
  serviceAccountName: aws-cli-sa
  containers:
  - name: aws-cli
    image: amazon/aws-cli
    command: ["sleep", "infinity"]
```
Now, we can deploy the pod and the service account.
```bash
cd ./001-Pod-Identity-Agent/
kubectl apply -f . 
```
Both should get created.
```
pod/aws-cli created
serviceaccount/aws-cli-sa created
```
Make sure the service account is created.
```bash
kubectl get sa
```
The service account `aws-cli-sa` is there.
```
NAME         AGE
aws-cli-sa   4m49s
default      5h57m
```
Verify that the AWS CLI workload pod is running.
```bash
kubectl get pods
```
It's running too.
```
NAME      READY   STATUS    RESTARTS   AGE
aws-cli   1/1     Running   0          4m49s
```
It's time for the failure test. If we try to list AWS S3 buckets interactively inside the pod, it should fail because the service account is not yet associated with the IAM role.
```bash
kubectl exec -it aws-cli -- aws s3 ls
```
A failure it is!
```
aws: [ERROR]: An error occurred (NoCredentials): Unable to locate credentials. You can configure credentials by running "aws login".
command terminated with exit code 253
```
## Step 4: Create the Pod Identity Association between the Service Account and the IAM Role.
Go to EKS Console → Your Cluster → Access → Pod Identity Associations tab. Then click on `Create Pod Identity association`.

<img src="../images/001/aws-eks-pod-identity-association-create.png" alt="Create Pod Identity Association" style="width:900px;"/></br>

In the `Pod Identity configuration` page, select the IAM role you created during **Step 1**, select the **default** namespace and the `aws-cli-sa` service account. Then press Create.

<img src="../images/001/aws-eks-pod-identity-association-configure.png" alt="Configure Pod Identity Association" style="width:900px;"/></br>

Your pod identity association should be created now.

<img src="../images/001/aws-eks-pod-identity-association-created.png" alt="Pod Identity Association" style="width:900px;"/></br>

## Step 5
Time to carry out the same test that failed last time to see whether the pod identity association has worked. Before doing that we must restart the pod to effect the changes we have done in the Step 4. Delete the pod first.
```bash
kubectl delete pod aws-cli -n default
```
The pod is deleted.
```
pod "aws-cli" deleted from default namespace
```
Let's create the pod again.
```bash
kubectl apply -f aws_cli_pod.yaml
```
The pod has been created again.
```
pod/aws-cli created
```
Double check that the pod is up and running.
```bash
kubectl get pods
```
It is running
```
NAME      READY   STATUS    RESTARTS   AGE
aws-cli   1/1     Running   0          65s
```
Let's try again to list AWS S3 buckets interactively inside the pod. The very test that failed last time.
```
kubectl exec -it aws-cli -- aws s3 ls
```
This time I get the only S3 Bucket available on my AWS account as the result.
```
2026-12-19 13:30:09 tfstate-dev-us-east-1-537bj9
```
So, the Pod Identity Agent workflow is working as expected!
## Clean up resources.
First remove the Pod Identity Association via EKS Console → Your Cluster → Access → Pod Identity Associations tab. Then, select the Pod Identity Associations you created and press the Delete button. You'll have to type `confirm` on the confirmation popup.

<img src="../images/001/aws-eks-pod-identity-association-delete.png" alt="Delete Pod Identity Association" style="width:900px;"/></br>

Then, delete the IAM role we created. You can do it via Console → IAM → Roles. Select the `EKS-PodIdentity-S3-ReadOnly-Role-101` we created during the Step 1 and press Delete button. You'll have to type the role name again on the confirmation popup.

<img src="../images/001/aws-iam-role-delete.png" alt="Delete IAM Role" style="width:900px;"/></br>

Finally, we delete the K8s objects we deployed using kubectl.
```bash
kubectl delete -f .
```
The confirmation should come back with the object deletion.
```
pod "aws-cli" deleted from default namespace
serviceaccount "aws-cli-sa" deleted from default namespace
```
You may now destroy your EKS cluster to save could costs. Please use scripts and instructions in the `README.md` file at the root directory of this repository to destroy your EKS cluster.
