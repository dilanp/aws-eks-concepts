# AWS RDS MySQL Databases for EKS workloads
AWS RDS MySQL is a fully managed Relational Database Service provided by AWS. In this exercise let's try to integrate our Catalog microservice with an Amazon RDS MySQL database.

If there are no EKS clusters available for you to follow this guide then, you must first deploy one to get started. Please follow the instructions in the `README.md` file at the root directory of this repository to get one deployed onto your AWS account.
## Architecture diagram

<img src="../images/004/aws-rds-mysql-for-eks-architecture.png" alt="AWS RDS MySQL for EKS Architecture" style="width:1000px;"/></br>

## Step 1: Configure the AWS Secrets Manager for MySQL database credential secrets
The first step is the configuration of AWS Secrets Manager to store MySQL database credential secrets. We have already done this in a fresh EKS for the Catalog microservice in the `002-EKS-AWS-Secrets-Manager` exercise. If your EKS cluster has not been enabled to use AWS Secrets Manager already please follow this exercise. Please complete the following sections marked with in Prerequisites, Steps 1, 2 and 3 in the `002-EKS-AWS-Secrets-Manager` exercise. Please avoid Section 4 as we will paerform those checks and tests in this exercise.

- Prerequisites
  - ✅ Install Helm CLI
- Step 1: Install Kubernetes Secrets Store CSI driver and AWS Secrets Manager and Config Provider (ASCP)
  - ✅ Add Helm repositories
  - ✅ Install the Secrets Store CSI Driver
  - ✅ Install the AWS Secrets and Configuration Provider (ASCP)
- Step 2: Create IAM Role, Policy and EKS Pod Identity Association
  - ✅ Setup environment variables
  - ✅ Enable Pod Identity Agent on our EKS cluster
  - ✅ Create the IAM Policy
  - ✅ Create IAM Role for Pod Identity
  - ✅ Associate the IAM policy with the IAM Role
  - ✅ Create the Pod Identity Association
- Step 3: Integrate AWS Secrets Manager with Catalog Microservice using EKS Pod Identity
  - ✅ Create AWS Secret in AWS Secrets Manager
  - ✅ Create the SecretProviderClass
  - ✅ Create the ServiceAccount
  - ❌ Update the MySQL StatefulSet (Not needed! We use AWS RDS MySQL - NOT MySQL pods on our cluster)
  - ✅ Update the Catalog Microservice Deployment

Once you complete the above sections then, please come back and follow this guide from here onwards.
## Step 2: Create the AWS RDS MySQL database
We need a Security Group that allows the RDS database to accept traffic only from our EKS cluster. Prior to the creation of a new Security Group we must find out the Security Group of our EKS Cluster.
### Get the EKS Cluster Security Group
We run the following command to find the `Security Group ID` of our EKS Cluster.
```bash
# Windows (PowerShell)
aws eks describe-cluster `
  --name retail-dev-eksdemo1 `
  --query "cluster.resourcesVpcConfig.clusterSecurityGroupId" `
  --output text

#Linux/MacOS
aws eks describe-cluster \
  --name retail-dev-eksdemo1 \
  --query "cluster.resourcesVpcConfig.clusterSecurityGroupId" \
  --output text
```
This security group will be the source of traffic for our AWS RDS MySQL database. Keep this information safe. Let's create the RDS MySQL Security Group next.
### Create the RDS MySQL Security Group
We will create this using the AWS Console. Follow: AWS Console → EC2 → Network & Security → Security Groups → **Create security group**.
- **Security group name:** `rds-mysql-sg`
- **Description:** RDS MySQL database Security group for catalog microservice.
- **VPC:** Select the VPC of your EKS cluster **(dev-vpc)**
- **Inbound rules (choose one):**
  - **Recommended:**
    - **Type:** MySQL/Aurora (TCP/3306)
    - **Source type:** Custom
    - **Source:** *EKS Cluster Security Group ID* **(the one we queried above)**
  - **Alternative (lab-only, not recommended):**
    - **Type:** MySQL/Aurora (3306)
    - **Source type:** Custom
    - **Source:** `10.0.0.0/16`
- **Outbound rules:** All traffic (default)

Once all above information has been fed in, click on the **Create security group** button.
### Create a DB Subnet Group
In our EKS cluster VPC, we have 3 private subnets designated for the dataplane. We are going to create a subnet group using those 3 subnets so, that we can use it for the RDS MySql database creation. Again, we will create this using the AWS Console. Follow: AWS Console → Aurora and RDS → Subnet groups → **Create DB subnet group**.
- **Name:** rds-mysql-private-subnets
- **Description:** RDS MySQL subnet group for catalog microservice.
- **VPC:** Select the EKS VPC **(dev-vpc)**
- **Availability Zones:** Select all available in the list
- **Subnets:** Add all 3 private subnets (Ensure you don't select any public subnets)

Once all the above information is given click on the **Create** button.
### Create the RDS MySQL Instance
Now we can go ahead and create the databse instance. Let's create this using the AWS Console. Follow: AWS Console → Aurora and RDS → Databases → **Create database** dropdown → **Full configuration**.
- **Engine type:** **MySQL**
- **Choose a database creation method:** Full configuration
- **Templates:** Dev/Test
- **Availability and durability:** Single-AZ DB instance deployment (1 instance)
- Settings:
  - **Edition:** MySQL Community
  - **Engine version:** Select the latest available (version 8.*)
- **DB instance identifier:** `mydb101`
- **Master username:** `mydbadmin` (Must come from `catalog-db-secret-1` secret in AWS Secrets Manager)
- **Credentials management:** Self managed
- **Master password:** `dilandb101` (Must come from `catalog-db-secret-1` secret in AWS Secrets Manager)
- **Additional credential settings:** Password authentication
- **Instance configuration**
  - **DB instance class:** Burstable classes (includes t classes)
  - **Instance class:** `db.t3.micro`
- **Storage:** default (General Purpose SSD (gp3), 200GiB)
- **Connectivity:**
  - **Compute resource:** Don’t connect to an EC2 compute resource
  - **VPC:** *The EKS VPC* **(dev-vpc)**
  - **DB Subnet group:** `rds-mysql-private-subnets`
  - **Public access:** **No**
  - **VPC security group (firewall):** **Choose existing** → `rds-mysql-sg`
  - **Availability Zone:** No preference
- **Additional configuration:**
  - **Enable automated backup:** Disable
  - **Enable deletion protection:** Disable (for easy cleanup)

Once all the above configuration has been entered, click on the **Create database** button. The creation process usually takes a few minutes (5-10 minutes).
## Step 3: Connect to RDS MySQL database and create schema
Once the database becomes available we can deploy a MySQL client pod on the cluster and connect to the batabase instance. You must replace the `<db-endpoint-url>` placeholder in the following command with your database endpoint URL. You can find it on your AWS Console.
```bash
# Windows (PowerShell)
cd .\004-EKS-AWS-RDS-MySQL\
kubectl run mysql-client --rm -it `
  --image=mysql:8.0 `
  --restart=Never `
  -- mysql -h <db-endpoint-url> -u mydbadmin -p

#Linux/MacOS
cd ./004-EKS-AWS-RDS-MySQL/
kubectl run mysql-client --rm -it \
  --image=mysql:8.0 \
  --restart=Never \
  -- mysql -h <db-endpoint-url> -u mydbadmin -p
```
When prompted, enter the password: `dilandb101`

Inside the MySQL shell, create the catalogdb schema and exit the MySQL shell.
```sql
CREATE DATABASE catalogdb;
SHOW DATABASES;
EXIT;
```
## Step 4: Update Kubernetes manifests
In Step 1 you followed the `002-EKS-AWS-Secrets-Manager` exercise to configure AWS Secrets Manager for MySQL database credential secrets. In that exercise we already covered about updating the following K8s manifests. So, we won't do it again here.
- SecretProviderClass
- ServiceAccount
- Catalog Microservice Deployment

You skipped the MySQL StatefulSet manifest because, we don't need it for this exercise. But, we still need to introduce the `ExternalName` manifest so that we can connect the Catalog microservice with the RDS MySQL database.
### Update the MySQL ExternalName Service manifest.
Update this manifest with the real RDS MySQL database endpoint URL.

**004-EKS-AWS-RDS-MySQL/catalog_mysql_externalname_service.yaml**
```yaml
apiVersion: v1
kind: Service
metadata:
  name: catalog-mysql
spec:
  type: ExternalName
  externalName: mydb101.cwrsik44u9b6.us-east-1.rds.amazonaws.com
  ports:
    - port: 3306
```
### Update the ConfigMap to point to the MySQL ExternalName service
With the introduction of the MySQL ExternalName service, the RDS MySQL enpoint is defined there. So, the ConfigMap must be updated to refer to that enpoint and port. Hence, the `RETAIL_CATALOG_PERSISTENCE_ENDPOINT` must be updated accordingly.

**004-EKS-AWS-RDS-MySQL/catalog_mysql_externalname_service.yaml**
```yaml
apiVersion: v1
kind: ConfigMap
metadata:
  name: catalog
data:
  RETAIL_CATALOG_PERSISTENCE_PROVIDER: "mysql"
  RETAIL_CATALOG_PERSISTENCE_ENDPOINT: "catalog-mysql:3306"  
  RETAIL_CATALOG_PERSISTENCE_DB_NAME: "catalogdb"
  RETAIL_CATALOG_PERSISTENCE_CONNECT_TIMEOUT: "5"
```
## Step 5: Deploy and verify setup
### Deploy all K8s resources
All K8s manifests are now ready so, we should deploy them now.
```bash
kubectl apply -f .
```
Make sure that all 6 of them were successfully deployed.
```
service/catalog-service created
configmap/catalog created
deployment.apps/catalog created
service/catalog-mysql created
serviceaccount/catalog-mysql-sa created
secretproviderclass.secrets-store.csi.x-k8s.io/catalog-db-secrets created
```
### Verify the microservice setup
Get the deployment details.
```bash
kubectl get deploy
```
You should see something similar to this:
```
NAME      READY   UP-TO-DATE   AVAILABLE   AGE
catalog   1/1     1            1           7m
```
Verify the Catalog microservice deployment logs for any issues,
```bash
kubectl logs -f deploy/catalog
```
It should look clean. We must port forward to test the microservice locally.
```bash
kubectl port-forward svc/catalog-service 7080:8080
```
Now, use the local browser to test the following microservice endpoints.
```
# Catalog Endpoints
http://localhost:7080/health
http://localhost:7080/catalog/topology
http://localhost:7080/catalog/products
http://localhost:7080/catalog/tags
http://localhost:7080/catalog/size
```
You should see successful responses indicating the connectivity to RDS MySQL. Use Ctrl+C to break free the port forwarding.
### Verify database entries in RDS MySQL
With Catalog microservice is functional and connected to RDS, we should be able to query the MySQL database to verify data persistence. Let's deploy a MySQL client pod on the cluster for this. Again, you must replace the `<db-endpoint-url>` placeholder in the following command with your database endpoint URL.
```bash
# Windows (PowerShell)
kubectl run mysql-client --rm -it `
  --image=mysql:8.0 `
  --restart=Never `
  -- mysql -h <db-endpoint-url> -u mydbadmin -p

#Linux/MacOS
kubectl run mysql-client --rm -it \
  --image=mysql:8.0 \
  --restart=Never \
  -- mysql -h <db-endpoint-url> -u mydbadmin -p
```
When prompted, enter the password: `dilandb101`

Inside the MySQL shell, run following MySQL commands.
```sql
SHOW DATABASES;
USE catalogdb;
SHOW TABLES;
SELECT * FROM products;
EXIT;
```
You should be able to see the tables and records coming back from the database.  This confirms that the Catalog microservice is successfully storing and reading data from the Amazon RDS MySQL database.
## Step 6: Cleanup resources
### Remove K8s resources
Delete catalog microservice K8s objects
```bash
kubectl delete -f .
```
All 6 resources must go away.
```
service "catalog-service" deleted from default namespace
configmap "catalog" deleted from default namespace
deployment.apps "catalog" deleted from default namespace
service "catalog-mysql" deleted from default namespace
serviceaccount "catalog-mysql-sa" deleted from default namespace
secretproviderclass.secrets-store.csi.x-k8s.io "catalog-db-secrets" deleted from default namespace
```
### Delete the RDS MySQL instance related resources
Use the AWS Console to delete the database.
- AWS Console → Aurora and RDS → Databases → mydb101 → `Actions` dropdown →Delete.
- AWS Console → Aurora and RDS → Subnet groups → Select `rds-mysql-private-subnets` → Delete.
- AWS Console → EC2 → Network & Security → Security Groups → Select `rds-mysql-sg` → `Actions` dropdown → Delete security groups.

Please note that you will have to wait until the MySQL database deletion completion before deleting the associated subnet group.

This exercise is now complete. You may now destroy your EKS cluster to save could costs. Please use scripts and instructions in the `README.md` file at the root directory of this repository to destroy your EKS cluster.