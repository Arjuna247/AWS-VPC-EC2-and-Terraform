# Labs

Each lab changes one thing, shows what should happen, and then puts it back. Run them while the stack is deployed. Lab 5 is the exception: it needs nothing running.

Read the `terraform plan` output before every apply, and run `terraform destroy` when you finish.

## Lab 1: What makes a subnet public

- **Change:** in `network.tf`, comment out the `route { ... }` block in `aws_route_table.public` and add `route = []`. Apply.
- **Expected:** the website times out and new Session Manager sessions fail. The instance still has its public IP, and the internet gateway is still attached.
- **Undo:** remove `route = []`, restore the block, and apply.

**Why:** the route to the internet gateway is what makes a subnet public. The empty list matters because deleting the block alone makes Terraform stop managing the routes and leave the existing one in place.

## Lab 2: Security group and network ACL

**Part A, rule order**

- **Change:** add an ingress rule to `aws_network_acl.public` with `rule_no = 90`, `action = "deny"`, port 80, and your own IP as a `/32`. Apply.
- **Expected:** the site is blocked for you, although the security group still allows port 80.
- **Undo:** remove the rule and apply.

**Part B, return traffic**

- **Change:** comment out ingress rule 120 (ports 1024 to 65535). Apply.
- **Expected:** the website still loads, but new Session Manager sessions fail.
- **Undo:** restore the rule and apply. The SSM agent may need a minute or two to reconnect.

**Why:** ACL rules are checked in number order and the first match wins, so 90 beats 100. ACLs are also stateless: replies to connections the instance opened arrive on high ports and need their own rule. A security group is stateful and lets those replies in automatically.

## Lab 3: Public IPs are not permanent

- **Change:** note the public IP, stop the instance in the EC2 console, and start it again. Then run `terraform apply -refresh-only`.
- **Expected:** the public IP is different and the instance ID is the same.
- **Undo:** nothing to undo.

**Why:** an auto-assigned public IP is released when the instance stops. An Elastic IP would stay fixed, but it is billed by the hour.

## Lab 4: Drift detection

- **Change:** add the tag `ManualChange = yes` to the instance in the EC2 console. Run `terraform plan`.
- **Expected:** the plan proposes removing the tag.
- **Undo:** run `terraform apply`.

**Why:** Terraform compares the real resource with the code and proposes changing it back to match.

## Lab 5: Cost guardrail

- **Change:** run `terraform plan -var="instance_type=t3.small"`.
- **Expected:** the plan fails with the message from the validation rule in `variables.tf`.
- **Undo:** nothing to undo.

**Why:** a cost limit in code stops an expensive choice before it is deployed. A budget alert only reports it afterwards.

## Lab 6: A private subnet is private

- **Change:** in `compute.tf`, set `subnet_id = aws_subnet.private.id`. Apply. Terraform replaces the instance.
- **Expected:** there is no public IP and no website, and Session Manager cannot connect. The instance's system log shows that nginx failed to install.
- **Undo:** set `subnet_id` back to `aws_subnet.public.id` and apply.

**Why:** the private subnet has no path to the package repositories or to AWS APIs. Giving it one takes a NAT gateway or VPC endpoints, and most of those options are billed by the hour.

## Lab 7: Shared responsibility

- **Change:** in a Session Manager session, run `sudo dnf check-update`, then `sudo dnf upgrade -y`.
- **Expected:** `dnf` lists any pending updates and installs them.
- **Undo:** nothing to undo.

**Why:** AWS maintains the physical hosts and the hypervisor. Patching the guest operating system is the customer's job.

## Lab 8: Basic monitoring

- **Change:** in a Session Manager session, run `for i in $(seq 1 200); do curl -s localhost > /dev/null; done`. Then open the instance's **Monitoring** tab.
- **Expected:** CPU, network and status check graphs are there with no setup, at five-minute intervals.
- **Undo:** nothing to undo.

**Why:** basic EC2 monitoring is free. One-minute detailed monitoring is a paid option.
