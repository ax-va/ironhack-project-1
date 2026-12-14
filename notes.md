### Phase 0

#### "chore: prepare project development environment"

```console
$ aws sts get-caller-identity
{
    "UserId": "AIDAZ7YT7AEFCMR5PHS2F",
    "Account": "686699774218",
    "Arn": "arn:aws:iam::686699774218:user/dev-delorian"
}
```

```console
$ .lab/handle.sh
dev-delorian
```

```console
$ export AWS_DEFAULT_REGION=us-east-1
```

My Public IPv4 Address
```console
$ curl -s https://checkip.amazonaws.com
176.2.15.31
```

```console
$ terraform version
Terraform v1.17.3
on linux_amd64
```

Add to `.gitignore`
```
# Generated SSH configuration
/ssh_config

# Local Terraform backend configuration
*.tfbackend

# Terraform saved execution plans
*.tfplan
tfplan

# Terraform crash logs
crash.*.log
```