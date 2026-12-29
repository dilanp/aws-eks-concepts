
# Concepts you must know for Kubernetes Ingress with EKS
Before we discuss how Ingress works, and particularly before we discuss IP Mode versus Instance Mode in Ingress, let's first understand one of the most important Kubernetes Service types that makes Ingress possible. That is the `NodePort Service`.
## Concept 1: Kubernetes NodePort Services
In Kubernetes, every pod gets its own IP address. However, remember that these pods are short-lived. They can restart or be rescheduled onto different nodes, meaning they may receive completely new IP addresses over time.

That is where Kubernetes Services come into play. Services provide a stable endpoint through which traffic can be load-balanced across a set of pods. The IP addresses assigned to these Services remain stable throughout the lifetime of the Service. There are several types of Services available in Kubernetes:
1. ClusterIP Service
2. **NodePort Service**
3. LoadBalancer Service
4. Headless Service
5. ExternalName Service

A NodePort Service opens a static port on every worker node in the Kubernetes cluster. Let's look at this diagram.

<img src="../images/005/k8s-node-port-service.png" alt="Kubernetes Node Port Service" style="width:1000px;"/></br>

We have two worker nodes here: Worker Node 1 and Worker Node 2. Each worker node has its own IP address. You can see those IP addresses on the right-hand side of the diagram. When we create a Service of type NodePort, Kubernetes immediately assigns a port number. The port number is typically selected from the following range:
```
30000–32767
```
The nodePort field is an optional parameter in your Kubernetes Service definition. If you do not explicitly define the NodePort, Kubernetes automatically and dynamically assigns an available port from this range. Let's assume that the assigned port number is 30006. When this NodePort Service is deployed, the same port is made available on every Kubernetes worker node. This means that regardless of which worker node receives the request, traffic is routed to the underlying backend pod. Therefore, you can access your application through any of the worker nodes using that specified port.
```
<Worker-Node-1-IP>:30006
<Worker-Node-2-IP>:30006
```
One important thing we need to understand is how these different ports are mapped. We need to understand all three of them.

First, the port our UI NodePort Service listens on port 80. That is the `Service Port`.

Then, we have the `Node Port`, which is what we have been discussing. You can explicitly define the NodePort, but it is not mandatory. If you do not define it, Kubernetes automatically assigns an available port from the NodePort range to our UI NodePort Service.

Finally, we have the port on which the container is listening. That is the `Target Port`. Here, you could specify port 8080. However, in our configuration, we have specified `http`. This value is simply the name of the container port defined in your Deployment manifest.

What we need to understand is that NodePort is suitable for testing purposes or small clusters where, for example, worker nodes are located in public subnets and have public IP addresses. However, in our EKS cluster architecture, our Kubernetes worker nodes are located in private subnets. This means that the worker nodes have private IP addresses. Therefore, even though a NodePort is exposed on each worker node, you cannot access it directly over the public internet using the worker node's private IP address.

**Directly exposing applications through NodePort is not a recommended production-grade solution for external access.** That is something to keep in mind because you always have to manually specify the worker node's IP address and port number, which is not recommended.

Furthermore, if your worker nodes are located in public subnets and have public IP addresses, you would need to open these ports in your security groups or firewalls. That could introduce a significant security risk. Additionally, each NodePort number can only be assigned to one Service within the Kubernetes cluster at a time. That introduces another limitation.

If directly exposing applications through NodePort is not recommended in production environments, why do we still need to learn about NodePort Services? Because Ingress Instance Mode depends on the NodePort Service. We will understand this in more detail when we explore how Ingress works. That is precisely why we are learning about this concept. Now that you have a good understanding of how NodePort works within a Kubernetes cluster, we can move forward and explore how Ingress takes this concept one step further.

Ingress, together with the AWS Load Balancer Controller, automatically creates AWS Load Balancers and intelligently routes external traffic into our cluster using IP Mode or Instance Mode.
## Concept 2: How Ingress works in AWS EKS with the AWS Load Balancer Controller
Let's look at exactly how Ingress works within Amazon EKS when we use the AWS Load Balancer Controller.

The **Load Balancer Controller** continuously monitors the Kubernetes API server for new Ingress resources. Whenever a new Ingress object is created, the controller immediately starts provisioning the AWS resources required to support that object. It continuously monitors these resources. If we later delete or modify the Ingress resource, the controller automatically updates or deletes the corresponding AWS components. Once the Ingress resource is detected, the controller creates an ALB, which stands for Application Load Balancer in AWS.

We have the option of configuring either an internet-facing or an internal load balancer. All these configurations are defined using **`annotations`**. Through annotations, you can specify whether your Application Load Balancer should be internet-facing or internal. For example, it can be configured to use public IP addresses so that it is accessible over the internet, or it can be configured for internal access only. We can even specify the subnets in which the load balancer should be provisioned. By using the appropriate annotations, we can instruct the controller to create the load balancer in those specific subnets.

<img src="../images/005/aws-ingress-functionality.png" alt="AWS Ingress Functionality" style="width:1000px;"/></br>

For each unique Kubernetes Service referenced in our Ingress resource, the controller creates a dedicated **`Target Group`**. How are these target groups created? For each unique Kubernetes Service referenced in our Ingress resource, the controller creates a dedicated target group. If you look at this Ingress specification, you can see that we have specified a `defaultBackend`. Under that, we have defined a Service whose name is `ui`. As you have just seen, we previously discussed the NodePort Service for the UI. Here, we are referencing the UI Service using `port 80`. Whenever the controller sees this Service referenced in our Ingress resource, it creates a dedicated target group for it. That represents one Service. If you have multiple Services, each of those Services will have its own target group. Each Service represents an application. The Kubernetes Service can be either a `ClusterIP` Service or a `NodePort` Service, depending on the target mode.

The AWS Load Balancer Controller also adds listeners to the Application Load Balancer. Typically, these listeners use:
- HTTP on port 80
- HTTPS on port 443

By default, an HTTP listener on port 80 is created in our current configuration. If you want to make changes or configure an HTTPS listener, you can define all these settings in your Ingress configuration.

We can also associate SSL certificates with our Application Load Balancer using annotations.
```yaml
alb.ingress.kubernetes.io/certificate-arn: <ACM-certificate-ARN>
```
Finally, another important component of our Application Load Balancer is routing rules. The controller configures routing rules for each path we specify in the Ingress resource. As we discussed earlier, we can configure different types of routing:
- Path-based routing
- Host-based routing
- HTTP header-based routing

We can define these routing configurations using the Ingress specification and appropriate annotations.

## Concept 3: AWS Load Balancer Controller – Instance Mode vs IP Mode
Let's now look at the two modes supported by the AWS Load Balancer Controller. Why is it important to understand these two modes? Because we need to understand how traffic actually reaches our Kubernetes pods. Let's start with the first mode, which is Instance Mode.

<img src="../images/005/aws-ingress-functionality.png" alt="AWS Ingress Functionality" style="width:1000px;"/></br>

### Instance Mode
Instance Mode is the default mode. In Instance Mode, the Application Load Balancer (ALB) routes traffic to the `NodePort` of our Kubernetes Service. This means that the ALB first reaches the IP address of the worker node. The node then forwards the traffic through the NodePort. This is the flow depicted in applications A and B represented by green and purple in thee above diagram. **That is why our Service type must be NodePort, allowing the ALB to access it through the worker node.** You can also see the target type configuration for Instance Mode in our YAML file:
```yaml
alb.ingress.kubernetes.io/target-type: instance
```
### IP Mode
In IP Mode, the ALB targets the pod's IP address directly. There is no intermediate NodePort hop. In the above diagram, application C is where IP Mode is being used. Here, you can see how a user request arrives at the Application Load Balancer and is forwarded directly to your pod. There is no concept of a NodePort in this traffic flow. This means there are no additional intermediate hops for your request. Therefore, when you use IP Mode, your application's performance during peak traffic periods may be slightly better.

One important point is that you need to use the AWS VPC CNI plugin for this configuration. This is the default networking plugin in our EKS cluster. It should already be present in the cluster. However, if it is not there, we need to install it. It is also available as an EKS add-on if you want to install it. In our case, when we create the EKS cluster using Terraform, it is already present.

Let's look at how we can verify whether the VPC CNI plugin is running in our EKS cluster.
```bash
kubectl get pods -n kube-system
kubectl get ds -n kube-system -o wide
```
if you see Pods or a DeamonSet with name `aws-node` running that means the VPC CNI plugin is installed. If you want to perform an additional check, you can describe the aws-node DaemonSet and filter the output for the container images:
```bash
# Windows (PowerShell)
kubectl describe ds aws-node -n kube-system | Select-String 'image'

#Linux/MacOS
kubectl describe ds aws-node -n kube-system | grep -i image
```
You will see container images related to the CNI plugin like the following.
```
    Image:      602401143452.dkr.ecr.us-east-1.amazonaws.com/amazon-k8s-cni-init:v1.23.3-eksbuild.2
    Image:      602401143452.dkr.ecr.us-east-1.amazonaws.com/amazon-k8s-cni:v1.23.3-eksbuild.2
    Image:      602401143452.dkr.ecr.us-east-1.amazonaws.com/amazon/aws-network-policy-agent:v1.5.0-eksbuild.2
```
### Understanding the difference between Instance Mode and IP Mode

<img src="../images/005/aws-alb-traffic-mode-comparison.png" alt="AWS ALB Traffic Mode Comparison" style="width:600px;"/></br>

In our demonstration, we are going to create both modes. We will create one ALB in Instance Mode and another ALB in IP Mode. This will allow you to clearly see the difference in practice.

Now you know the background concepts to go back and continue following the - [Part 2: Deploy Ingress HTTP in Instance Mode and IP Mode](./README.md#part-2-deploy-ingress-http-in-instance-mode-and-ip-mode) section.