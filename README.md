# AWS VPC and EC2 Web Tier with Terraform

A custom AWS network and a hardened nginx web server, built twice: first by hand in the AWS console, then as 16 Terraform resources. It runs in Mumbai (`ap-south-1`) and is meant to be deployed, tested and destroyed in one sitting.

There is no SSH access and no key pair. Administration goes through AWS Systems Manager Session Manager.

## Architecture

```mermaid
flowchart TB
    user["Internet user"] -->|HTTP :80| igw["Internet gateway"]
    subgraph vpc["VPC 10.0.0.0/16"]
        igw --> rtpub["Public route table<br/>0.0.0.0/0 to internet gateway"]
        subgraph pub["Public subnet 10.0.1.0/24 (first AZ), filtered by a network ACL"]
            ec2["EC2 t3.micro<br/>Amazon Linux 2023 + nginx<br/>Security group: port 80 in, all out"]
        end
        subgraph priv["Private subnet 10.0.2.0/24 (second AZ)"]
            empty["Empty: no route to the internet"]
        end
        rtpub --- pub
        rtpriv["Private route table<br/>local traffic only"] --- priv
    end
    admin["Admin"] -->|SSM Session Manager| ec2
```

A subnet is public only because its route table sends `0.0.0.0/0` to an internet gateway. That one route is the main difference between the two subnets here.

## Part 1: Manual build in the AWS console

I built the network and server by hand first, to see what each piece does and the order AWS needs it in. Part 2 defines the same design in Terraform.

Everything here is in `ap-south-1` (Mumbai), and every resource name starts with `manual-`. I deleted it all the same evening. Account details are masked in the screenshots.

### Step 1: Create the VPC

1. Create a **VPC only** named `manual-vpc` with the IPv4 CIDR `10.0.0.0/16`.
2. Under **Edit VPC settings**, turn on **DNS hostnames**.

![Details page for manual-vpc, showing it available with DNS hostnames enabled and the CIDR 10.0.0.0/16](screenshots/manual/01-vpc.png)

**Checkpoint:** the VPC exists, but nothing can reach it yet. AWS has also created a main route table, a default network ACL and a default security group for it.

### Step 2: Create two subnets

| Subnet | Availability Zone | CIDR |
|---|---|---|
| `manual-public-a` | `ap-south-1a` | `10.0.1.0/24` |
| `manual-private-b` | `ap-south-1b` | `10.0.2.0/24` |

Then turn on **auto-assign public IPv4 address** for `manual-public-a`.

![Subnet list showing manual-public-a and manual-private-b, both available, with auto-assign public IPv4 enabled](screenshots/manual/02-subnets.png)

**Checkpoint:** both subnets exist, but `manual-public-a` is public in name only. Neither subnet has a route to the internet.

### Step 3: Attach an internet gateway

Create `manual-igw` and attach it to `manual-vpc`.

![Details page for manual-igw, showing it attached to manual-vpc](screenshots/manual/03-internet-gateway.png)

**Checkpoint:** there is still no public subnet. A gateway does nothing until a route points to it.

### Step 4: Create the route tables

| Route table | Internet route | Subnet |
|---|---|---|
| `manual-public-rt` | `0.0.0.0/0` to `manual-igw` | `manual-public-a` |
| `manual-private-rt` | None | `manual-private-b` |

![Route table list showing manual-public-rt associated with a subnet, and manual-private-rt with no association yet](screenshots/manual/04-route-tables.png)

*Taken before `manual-private-rt` was associated with its subnet.*

**Checkpoint:** `manual-public-a` is now a public subnet, and the route to the internet gateway is what made it one.

### Step 5: Create the security group

Create `manual-web-sg` in `manual-vpc` with one inbound rule: HTTP (port 80) from `0.0.0.0/0`. Keep the default outbound rule, which allows all traffic.

![Details page for manual-web-sg, showing a single inbound HTTP rule](screenshots/manual/05-security-group.png)

**Checkpoint:** only web traffic can get in. Replies need no rule of their own because security groups are stateful.

### Step 6: Create the IAM role

Create `manual-ec2-ssm-role` for the EC2 service and attach the `AmazonSSMManagedInstanceCore` policy.

![IAM role list with manual-ec2-ssm-role created and trusted by the EC2 service](screenshots/manual/06-iam-role.png)

**Checkpoint:** the server can now register with Session Manager without any access keys stored on it.

### Step 7: Launch the instance

| Setting | Value |
|---|---|
| Name and type | `manual-web`, `t3.micro` |
| AMI | Amazon Linux 2023, 64-bit x86 |
| Key pair | None |
| Network | `manual-vpc`, `manual-public-a`, public IP enabled |
| Security group | `manual-web-sg` |
| Storage | 8 GiB gp3, encrypted |
| IAM instance profile | `manual-ec2-ssm-role` |
| Metadata version | V2 only |
| User data | Contents of [`user_data.sh`](user_data.sh) |

![EC2 launch log showing that the instance launch succeeded](screenshots/manual/07-instance-launched.png)

**Checkpoint:** the instance is starting. This is the first step that costs money, so the clock is running from here.

### Step 8: Verify

**The website loads** over `http://`. The page reads its details from the instance metadata service.

![Web page served by the instance, showing type t3.micro, zone ap-south-1a and private IP 10.0.1.130](screenshots/manual/08-website.png)

*The line "Provisioned with Terraform" is fixed text in `user_data.sh`, which both builds share. This instance was launched by hand.*

**The instance is healthy**, with 3 of 3 status checks passed.

![Connect page for manual-web, showing it running with 3 of 3 status checks passed](screenshots/manual/09-status-checks.png)

**SSH does not work, by design.** The security group has no rule for port 22, so an SSH-based connection fails.

![Error message: failed to connect to your instance, error establishing SSH connection](screenshots/manual/10-ssh-refused.png)

**Session Manager does work**, with no key pair and no open SSH port. The first-boot log shows nginx being installed and started.

![Session Manager shell showing the end of the cloud-init log, with nginx installed and enabled](screenshots/manual/11-session-manager.png)

**Checkpoint:** the site is reachable from the internet, and admin access goes through IAM instead of SSH.

### Step 9: Tear it down

The order matters, because a VPC cannot be deleted while an instance is still using it.

**1. Terminate the instance** and wait for the state to change to **Terminated**.

![Instance list showing manual-web terminated](screenshots/manual/12-instance-terminated.png)

**2. Delete the VPC.** The console lists what will be deleted with it, including the subnets, route tables, internet gateway and security group.

![Delete VPC dialog listing the resources that will be deleted along with manual-vpc](screenshots/manual/13-delete-vpc.png)

![Confirmation that manual-vpc and 6 other resources were deleted](screenshots/manual/14-vpc-deleted.png)

**3. Delete the IAM role.** It is not part of the VPC, so it has to be removed separately.

![Dialog asking to confirm deletion of manual-ec2-ssm-role](screenshots/manual/15-delete-role.png)

**Checkpoint:** the manual build is gone. Terraform works out this create and delete order by itself, which is the main reason to move to code in Part 2.

## Part 2: Terraform build

The Terraform version adds a custom network ACL on the public subnet. The manual build used the VPC's default one.

### Security choices

| Choice | Reason |
|---|---|
| Session Manager instead of SSH | Port 22 stays closed, and there are no keys to store or leak |
| IMDSv2 required | Makes it harder to steal the instance role's credentials through SSRF |
| Encrypted gp3 root volume | Protects data at rest |
| Instance role with only `AmazonSSMManagedInstanceCore` | The server gets the permissions Session Manager needs, with no access keys stored on it |
| Security group and network ACL | Two filtering layers: one stateful on the instance, one stateless on the subnet |

### Cost choices

- **No NAT gateway, load balancer or Elastic IP.** Each one is billed by the hour.
- **Instance type limited in code.** A validation rule in `variables.tf` rejects anything except `t2.micro` and `t3.micro`.
- **Every taggable resource is tagged** through the provider's `default_tags`, so leftovers are easy to find.
- **Same-day destroy.** Instance hours, the 8 GB disk and the public IPv4 address are the billable parts. Free Tier or credits may cover them, depending on the account.

### Files

| File | Contents |
|---|---|
| `versions.tf` | Terraform and provider versions, default tags |
| `variables.tf` | Inputs, including the instance type guardrail |
| `network.tf` | VPC, subnets, internet gateway, route tables, network ACL |
| `security.tf` | Security group, IAM role, instance profile |
| `compute.tf` | Amazon Linux 2023 AMI lookup and the EC2 instance |
| `user_data.sh` | First-boot script that installs nginx and writes the page |
| `outputs.tf` | Website URL, resource IDs, Session Manager command |
| `terraform.tfvars.example` | Sample input values |

### Deploy

You need Terraform 1.10 or newer and AWS CLI v2, signed in as an IAM user or role (not root).

```bash
cp terraform.tfvars.example terraform.tfvars   # then set your own owner name
terraform init
terraform plan -out=tfplan                     # expect 16 to add
terraform apply tfplan
```

Wait two to three minutes for nginx to install, then open the `website_url` output. Use `http://`, not `https://`. The page shows the instance ID, type, Availability Zone and private IP.

To open a shell, run the command printed by `terraform output -raw ssm_session_command`. It needs the Session Manager plugin. You can also use **Connect > Session Manager** in the EC2 console.

### Destroy

```bash
terraform destroy          # expect 16 to destroy
terraform state list       # should print nothing
```

## Documentation

- [Labs](docs/labs.md): eight small experiments that show how each layer behaves
- [Troubleshooting](docs/troubleshooting.md): common problems and fixes

## Limits

This is a learning project, not a production design. It serves plain HTTP from a single instance with no failover, and it keeps Terraform state on the local machine. A production version would add HTTPS, a load balancer, instances in private subnets across several Availability Zones, and remote state with locking.
