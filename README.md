# AWS VPC and EC2 Web Tier with Terraform

A custom AWS network and a hardened nginx web server, defined in 16 Terraform resources. It runs in Mumbai (`ap-south-1`) and is meant to be deployed, tested and destroyed in one sitting.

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

## Security choices

| Choice | Reason |
|---|---|
| Session Manager instead of SSH | Port 22 stays closed, and there are no keys to store or leak |
| IMDSv2 required | Makes it harder to steal the instance role's credentials through SSRF |
| Encrypted gp3 root volume | Protects data at rest |
| Instance role with only `AmazonSSMManagedInstanceCore` | The server gets the permissions Session Manager needs, with no access keys stored on it |
| Security group and network ACL | Two filtering layers: one stateful on the instance, one stateless on the subnet |

## Cost choices

- **No NAT gateway, load balancer or Elastic IP.** Each one is billed by the hour.
- **Instance type limited in code.** A validation rule in `variables.tf` rejects anything except `t2.micro` and `t3.micro`.
- **Every taggable resource is tagged** through the provider's `default_tags`, so leftovers are easy to find.
- **Same-day destroy.** Instance hours, the 8 GB disk and the public IPv4 address are the billable parts. Free Tier or credits may cover them, depending on the account.

## Files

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

## Deploy

You need Terraform 1.10 or newer and AWS CLI v2, signed in as an IAM user or role (not root).

```bash
cp terraform.tfvars.example terraform.tfvars   # then set your own owner name
terraform init
terraform plan -out=tfplan                     # expect 16 to add
terraform apply tfplan
```

Wait two to three minutes for nginx to install, then open the `website_url` output. Use `http://`, not `https://`. The page shows the instance ID, type, Availability Zone and private IP.

To open a shell, run the command printed by `terraform output -raw ssm_session_command`. It needs the Session Manager plugin. You can also use **Connect > Session Manager** in the EC2 console.

## Destroy

```bash
terraform destroy          # expect 16 to destroy
terraform state list       # should print nothing
```

## Documentation

- [Labs](docs/labs.md): eight small experiments that show how each layer behaves
- [Troubleshooting](docs/troubleshooting.md): common problems and fixes

## Limits

This is a learning project, not a production design. It serves plain HTTP from a single instance with no failover, and it keeps Terraform state on the local machine. A production version would add HTTPS, a load balancer, instances in private subnets across several Availability Zones, and remote state with locking.
