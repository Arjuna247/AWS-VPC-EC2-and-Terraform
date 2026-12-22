# Troubleshooting

## Website

| Symptom | Likely cause | Fix |
|---|---|---|
| Connection refused | The browser is using `https://`, or nginx is still installing | Use `http://` and wait two to three minutes after apply |
| Request times out | A missing public route, network ACL rule or security group rule | Check the public route table, ACL rule 100, and port 80 in the security group |
| Works in `curl` but not in the browser | The browser is forcing HTTPS | Type the full `http://` address or use a private window |
| Default nginx page appears | The first-boot script failed partway | In a session, run `sudo cat /var/log/cloud-init-output.log` |

## Session Manager

| Symptom | Likely cause | Fix |
|---|---|---|
| Instance shows as not connected | The agent is still registering, the role is missing, or the ACL is blocking replies | Wait five minutes, then check the instance profile and ACL rule 120 |
| Plugin not found | The Session Manager plugin is not installed locally | Install it, or connect from the EC2 console |

## Terraform

| Symptom | Likely cause | Fix |
|---|---|---|
| Instance type not eligible for Free Tier | `t2.micro` on a newer AWS account | Use `t3.micro` |
| `VcpuLimitExceeded` | A low vCPU quota on a new account | Request an increase in Service Quotas |
| `UnauthorizedOperation` | The CLI identity lacks permissions | Run `aws sts get-caller-identity` to see which identity is in use |
| Plan wants to replace the instance | `user_data.sh` or the subnet changed | Expected: both changes need a new instance |
| Destroy hangs on the subnet or internet gateway | Something created outside Terraform is still in the VPC | Delete it in the console, then run destroy again |
