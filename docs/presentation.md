## 1. The Architecture (2 minutes)

Today, I am going to present my automated deployment of the Example Voting Application on AWS.

The application consists of five services distributed across three EC2 instances. 

All servers run Ubuntu 24.04, and all application services run natively under systemd, without containers.

The infrastructure is provisioned using Terraform, while application installation and configuration are automated using Bash.

As you can see in the diagram, the infrastructure is deployed inside a dedicated VPC with three subnets: one public subnet and two private subnets.

The web server is a t3.small instance with two gigabytes of RAM. 

It hosts the Python-based Vote application and the Node.js-based Result application. It also acts as an SSH jump host.

These two applications share a machine because both provide public-facing web interfaces.

The worker server is a t3.medium instance with four gigabytes of RAM. 

I allocated more memory to this server because the deployment includes restoring dependencies and compiling the .NET application.

The data server is a t3.micro instance hosting Redis and PostgreSQL. 

Both services share a machine to reduce infrastructure costs.

Only the web server has a public IP address. 

The worker and data servers are located in private subnets.

The public subnet uses an Internet Gateway, while the private subnets use a NAT Gateway for outbound internet access.

Internal application communication uses private IP addresses.

Access between the servers is controlled by three dedicated Security Groups.

All five services run under non-root accounts and are configured to restart automatically on failure.

## 2. A Vote's Journey (3 minutes)

Now, let us follow the journey of a single vote through the application.

### [Browser → Vote]

First, a user opens the Vote application in a browser and selects either Cats or Dogs.

The browser communicates with the web server using HTTP over TCP port 80.

The Web Security Group allows inbound traffic on port 80 from any IPv4 address.

### [Vote → Redis]

The Python application receives the vote, creates a JSON message and adds it to the Redis queue using the RPUSH command.

This connection uses Redis over TCP port 6379.

The Data Security Group allows inbound traffic on port 6379 from the Web Security Group.

The Vote application does not write directly to PostgreSQL. 

Redis acts as a message buffer and separates vote submission from vote processing.

### [Worker → Redis]

The .NET Worker continuously checks the Redis queue and retrieves messages using the LPOP command.

The Worker initiates this connection over TCP port 6379.

The Data Security Group allows this connection from the Worker Security Group.

This asynchronous architecture allows the Vote application to continue accepting votes even when the Worker is temporarily unavailable.

### [Worker → PostgreSQL]

After retrieving a vote, the Worker processes it and stores it in PostgreSQL.

This connection uses the PostgreSQL protocol over TCP port 5432.

The Data Security Group allows inbound traffic on this port from the Worker Security Group.

The Worker uses a dedicated database account with write permissions.

### [Result → PostgreSQL]

The Node.js Result application queries PostgreSQL approximately once per second to retrieve the aggregated voting results.

It also uses TCP port 5432, but the connection originates from the Web Security Group.

The Result application uses a separate database account with read-only access to the voting table.

### [Result ↔ Browser]

Finally, the Result application sends updated voting results to the browser using Socket.IO.

The browser connects to the web server on TCP port 8080.

The Web Security Group allows public access to this port.

All internal connections remain inside the VPC and do not traverse the NAT Gateway.

Because AWS Security Groups are stateful, response traffic is automatically permitted without additional inbound rules for temporary client ports.

## 3. Live Demo (4 minutes)

#### 3.1. Cast a vote (30 seconds)

Now I will demonstrate the running application.

On the left, we have the Vote application, and on the right, the Result application.

When I submit a vote, it is added to Redis, processed by the Worker, stored in PostgreSQL and displayed on the Result page.

#### 3.2. Demonstrate network isolation (60 seconds)

```console
aws ec2 describe-instances \
    --filters \
        "Name=tag:Project,Values=votingapp" \
        "Name=tag:student,Values=dev-delorian" \
        "Name=instance-state-name,Values=running" \
    --query 'Reservations[].Instances[].{Name:Tags[?Key==`Name`]|[0].Value,PrivateIP:PrivateIpAddress,PublicIP:PublicIpAddress}' \
    --output table \
    --no-cli-pager
```

```console
PROJECT_DIR="$HOME/Projects/ironhack-project-1"

WORKER_IP="$(terraform -chdir="${PROJECT_DIR}/terraform" \
    output -raw worker_private_ip)"

DATA_IP="$(terraform -chdir="${PROJECT_DIR}/terraform" \
    output -raw data_private_ip)"
```

I am using Netcat to test TCP connectivity to the private servers.

```console
nc -vz -w 2 "${WORKER_IP}" 22
nc -vz -w 2 "${DATA_IP}" 6379
nc -vz -w 2 "${DATA_IP}" 5432
```

As expected, SSH, Redis and PostgreSQL are not directly reachable from my local machine.

Here we can see all three EC2 instances.

Only the web server has a public IP address.

The Worker, Redis and PostgreSQL are not directly accessible from the internet.

I will now attempt to connect to their private addresses from my local machine.

As expected, direct connections fail.

### 3.3. SSH through the Jump Host (45 seconds)

```console
ssh -F ~/Projects/ironhack-project-1/ssh_config \
    votingapp-worker
```

On the Worker Server:

```console
hostname
```

```console
sudo journalctl -u worker -n 15 --no-pager
```

Although the Worker is not publicly accessible, I can connect to it through the web server using SSH ProxyJump.

The web server acts as a jump host.

The Worker Security Group allows SSH connections only from the Web Security Group.

Here we can see the Worker service logs in the systemd journal.

### 3.4. Stop the Worker, vote, restart (1 minute 45 seconds)

On the Worker Server:

```console
sudo systemctl stop worker
```

Now I will stop the Worker service to simulate a temporary service failure.

The Vote application and Redis are still running.

As you can see, the Vote application continues accepting votes, but the Result page does not update.

The votes are waiting in the Redis queue.

```console
redis-cli -h "${DATA_IP}" LLEN votes
```

We can verify that the messages are waiting in Redis.

Now I will restart the Worker.

```console
sudo systemctl start worker
```

```console
sudo journalctl -u worker -n 10 --no-pager
```

The Worker retrieves the queued messages, processes them and stores the votes in PostgreSQL.

The Result page now displays the updated results.

This demonstrates the benefit of asynchronous processing and the separation between vote submission and vote processing.

## 4. What I Would Do Differently (1 minute)

For three servers, Bash and systemd provide a relatively simple and effective deployment solution.

However, maintaining this deployment script for fifty servers would become increasingly difficult.

The most challenging part would be managing package installation, configuration files, error handling and service dependencies across multiple machines.

During development, for example, I encountered inconsistent package availability across Ubuntu repository backends and implemented an automated fallback mechanism.

For a larger infrastructure, I would introduce Ansible for configuration management and a CI/CD pipeline to build and distribute application artifacts.

I would also introduce Route 53 private DNS for centralized service discovery instead of distributing private IP addresses through environment files.

Finally, I would improve database availability, message delivery reliability and monitoring.

Thank you for your attention.