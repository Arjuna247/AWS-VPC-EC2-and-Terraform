# AWS VPC and EC2 Web Tier with Terraform

A custom AWS network and a hardened nginx web server, built twice: first by hand in the AWS console, then as 16 Terraform resources. It runs in Mumbai (`ap-south-1`) and is meant to be deployed, tested and destroyed in one sitting.

There is no SSH access and no key pair. Administration goes through AWS Systems Manager Session Manager.

## Architecture

```mermaid
flowchart LR
    user(["Internet user"])
    admin(["Admin"])
    igw["Internet gateway"]
    ssm["Session Manager"]

    subgraph vpc["VPC 10.0.0.0/16"]
        subgraph pub["Public subnet 10.0.1.0/24"]
            ec2["EC2 web server<br/>nginx on t3.micro"]
        end
        subgraph priv["Private subnet 10.0.2.0/24"]
            empty["No internet route"]
        end
    end

    user -->|"HTTP"| igw --> ec2
    admin -->|"IAM"| ssm --> ec2

    classDef person fill:#eef2ff,stroke:#6366f1,color:#1e1b4b
    classDef aws fill:#e8f0fe,stroke:#4a78c2,color:#1a2b4a
    classDef server fill:#fff1e0,stroke:#d9822b,color:#4a2c0a
    classDef quiet fill:#f3f4f6,stroke:#9ca3af,color:#4b5563,stroke-dasharray:4 3
    class user,admin person
    class igw,ssm aws
    class ec2 server
    class empty quiet
    style vpc fill:none,stroke:#8b949e
    style pub fill:none,stroke:#2da44e
    style priv fill:none,stroke:#8b949e,stroke-dasharray:4 3
```

| | Public subnet | Private subnet |
|---|---|---|
| Availability Zone | `ap-south-1a` | `ap-south-1b` |
| Internet route | `0.0.0.0/0` to the internet gateway | None |
| Contains | The web server | Nothing, on purpose |
| Security group | Port 80 in, all traffic out | Not used |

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

### Step 1: Initialise

You need Terraform 1.10 or newer and AWS CLI v2, signed in as an IAM user or role (not root).

```bash
cp terraform.tfvars.example terraform.tfvars   # then set your own owner name
terraform init
```

![Terraform init output, showing AWS provider 6.75.0 installed and Terraform initialised](screenshots/terraform/01-init.png)

**Checkpoint:** the AWS provider is installed. Its exact version is recorded in `.terraform.lock.hcl`, so later runs use the same one.

### Step 2: Format and validate

```bash
terraform fmt
terraform validate
```

![Terraform validate reporting that the configuration is valid](screenshots/terraform/02-validate.png)

**Checkpoint:** the syntax and references are correct. Nothing has been created yet.

### Step 3: Plan

```bash
terraform plan -out=tfplan   # expect 16 to add
```

![Start of the plan, with Terraform reading the Availability Zones, the Amazon Linux AMI and the IAM policy document](screenshots/terraform/03-plan.png)

**Checkpoint:** Terraform has looked up the Availability Zones and the latest Amazon Linux 2023 image, so neither is hard-coded. The saved plan is exactly what the next step applies.

### Step 4: Apply

```bash
terraform apply tfplan
```

![Terraform apply output ending with 16 added, 0 changed, 0 destroyed](screenshots/terraform/04-apply.png)

**Checkpoint:** all 16 resources exist. Terraform chose the order itself: the VPC and IAM role came first, the subnets and gateway followed, and the instance finished last. Resources that don't depend on each other were created at the same time.

### Step 5: Verify

**The outputs** give the website address, the resource IDs and the Session Manager command.

![Terraform output listing the zone, instance ID, subnet IDs, public IP, session command and website URL](screenshots/terraform/05-outputs.png)

**The instance is healthy.** The terminated `manual-web` instance from Part 1 is still listed above it.

![EC2 instance list showing the Terraform instance running with 3 of 3 checks passed, and manual-web terminated](screenshots/terraform/06-instance-running.png)

**The website loads** at the `website_url` output. Use `http://`, and allow two to three minutes after apply for nginx to install.

![Web page served by the Terraform instance, showing type t3.micro, zone ap-south-1a and private IP 10.0.1.30](screenshots/terraform/07-website.png)

**Session Manager works.** Use **Connect > Session Manager** in the EC2 console, or run the `ssm_session_command` output if you have the Session Manager plugin.

![Session Manager shell showing the first-boot log, with nginx enabled](screenshots/terraform/08-session-manager.png)

**Checkpoint:** the code produced the same working server as the manual build, with no console clicks.

### Step 6: Break it on purpose

This is [Lab 1](docs/labs.md#lab-1-what-makes-a-subnet-public). I removed the `0.0.0.0/0` route from the public route table in `network.tf` and applied the change.

![Terraform asking for approval of a plan with 0 to add, 1 to change, 0 to destroy](screenshots/terraform/09-lab1-plan.png)

With the route gone, a new Session Manager session opened a window but never reached a shell prompt.

![Session Manager window for the Terraform instance, blank with no shell prompt](screenshots/terraform/10-lab1-session-stuck.png)

I then put the route back in the code.

**Checkpoint:** one route decides whether the subnet can reach the internet. Session Manager needs it too, because the agent on the instance has to connect out to AWS.

### Step 7: Destroy

```bash
terraform destroy
```

![Terraform destroy output ending with 16 destroyed](screenshots/terraform/11-destroy.png)

**Checkpoint:** all 16 resources are gone. Terraform waited for the instance to terminate before it deleted the public subnet, security group and VPC. In Part 1, I had to manage that order by hand.

### Step 8: Confirm nothing is left

These checks ask AWS directly instead of relying on Terraform's own record. They look for instances, unattached disks, Elastic IPs, VPCs and the IAM role.

![PowerShell checks returning no instances, volumes, addresses or VPCs, and reporting that the IAM role is gone](screenshots/terraform/12-nothing-left.png)

**Checkpoint:** the first four checks return nothing and the last one prints `IAM role gone`. Nothing from this project is still running.

## Documentation

- [Labs](docs/labs.md): eight small exercises that show how each layer behaves. Lab 1 is shown in Part 2, Step 6
- [Troubleshooting](docs/troubleshooting.md): common problems and fixes

## Limits

This is a learning project, not a production design. It serves plain HTTP from a single instance with no failover, and it keeps Terraform state on the local machine. A production version would add HTTPS, a load balancer, instances in private subnets across several Availability Zones, and remote state with locking.
